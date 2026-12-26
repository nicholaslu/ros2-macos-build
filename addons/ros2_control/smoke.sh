# shellcheck shell=bash
# The ros2_control add-on's checks. tools/smoke_test.sh sources this inside its sandbox, after the
# core's own checks, with the helpers defined there: check, limit, wait_for, wait_s, has_node,
# node_stays_up, $WORK, $PREFIX, $GUI. Every check runs something; waits are polls for a
# condition (the runner has 3 cores), never fixed sleeps. As in the core's checks,
# DYLD_* is gone here: a library only found through it is a broken rpath.

N=$WORK/ros2_control; mkdir -p "$N"

# --- the add-on is installed the way `ros2-macos-addon` says, and is this core's ---------
check "ros2-macos-addon: ros2_control listed, matches this core, manifest complete" bash -c \
  "ros2-macos-addon list | grep -E '^ros2_control .* ok\$' && ros2-macos-addon check"
check "add-on files are in the core's prefix" bash -c \
  "for p in controller_manager hardware_interface joint_trajectory_controller forward_command_controller position_controllers gripper_controllers \
            diff_drive_controller joint_state_broadcaster kinematics_interface_kdl control_toolbox realtime_tools joint_state_publisher ackermann_msgs; do \
     d=\$(ros2 pkg prefix \$p 2>/dev/null || true); [ \"\$d\" = '$PREFIX' ] || { echo \"\$p: \$d\"; exit 1; }; done"
check "every package of Ubuntu's ros-jazzy-ros2-controllers metapackage is there" bash -c "
  for p in \$(sed -n 's|.*<exec_depend>\\(.*\\)</exec_depend>.*|\\1|p' \"\$(ros2 pkg prefix ros2_controllers)/share/ros2_controllers/package.xml\"); do
    ros2 pkg prefix \$p > /dev/null 2>&1 || { echo missing \$p; exit 1; }
  done; echo ok"
check "third-party libraries came with the add-on (opt/): fmt, expected" bash -c \
  "ls '$PREFIX'/opt/fmt/lib/libfmt*.dylib '$PREFIX'/opt/expected/include/tl/expected.hpp > /dev/null"
check "every opt/<name> of the add-on ships its licence texts (share/licenses/<name>/)" bash -c "
  m='$PREFIX/share/ros2_macos_addons/ros2_control.files'
  names=\$(sed -n 's|^opt/\\([^/]*\\)/.*|\\1|p' \"\$m\" | sort -u)
  [ -n \"\$names\" ] || { echo \"no opt/ entries in \$m\"; exit 1; }
  for n in \$names; do
    grep -q \"^opt/\$n/share/licenses/\" \"\$m\" && [ -s \"$PREFIX/\$(grep -m1 \"^opt/\$n/share/licenses/\" \"\$m\")\" ] || { echo \"opt/\$n: no licence\"; exit 1; }
  done; echo ok"
check "THIRD_PARTY_LICENSES-ros2_control.md lists the add-on's libraries with version and licence" bash -c "
  f='$PREFIX/THIRD_PARTY_LICENSES-ros2_control.md'
  for n in fmt expected; do grep -q \"^| \$n | [^|]* | [^|]* | \" \"\$f\" || { echo \"\$n missing from \$f\"; exit 1; }; done; echo ok"
check "with the add-on, setup.bash still puts no opt/ directory on DYLD_LIBRARY_PATH" bash -c \
  "d=\$(/bin/bash -c 'source \"$PREFIX/setup.bash\"; printf %s \"\$DYLD_LIBRARY_PATH\"'); case \":\$d:\" in *\":$PREFIX/opt/\"*) echo \"\$d\" | tr : '\\n' | grep /opt/; false;; esac"
check "Python: control_msgs, controller_manager_msgs, ackermann_msgs, controller_manager" python3 -c "
import control_msgs.action, control_msgs.msg, controller_manager_msgs.srv, ackermann_msgs.msg, controller_manager
print('ok')"

# --- ros2_control (controller_manager, mock hardware, joint_state_broadcaster, diff_drive_controller) --------
# A URDF with one `mock_components/GenericSystem` and two wheel joints, published by robot_state_publisher
# (the controller manager takes its description from the topic). realtime_tools asks for SCHED_FIFO and
# the lock of memory, which macOS may refuse: the node must go on with a warning.
cat > "$N/diff.urdf" <<'XML'
<?xml version="1.0"?>
<robot name="mock_diff">
  <link name="base_link"/><link name="left_wheel"/><link name="right_wheel"/>
  <joint name="left_wheel_joint" type="continuous">
    <parent link="base_link"/><child link="left_wheel"/><origin xyz="0 0.1 0"/><axis xyz="0 1 0"/>
  </joint>
  <joint name="right_wheel_joint" type="continuous">
    <parent link="base_link"/><child link="right_wheel"/><origin xyz="0 -0.1 0"/><axis xyz="0 1 0"/>
  </joint>
  <ros2_control name="mock_base" type="system">
    <hardware><plugin>mock_components/GenericSystem</plugin><param name="calculate_dynamics">true</param></hardware>
    <joint name="left_wheel_joint"><command_interface name="velocity"/><state_interface name="position"/><state_interface name="velocity"/></joint>
    <joint name="right_wheel_joint"><command_interface name="velocity"/><state_interface name="position"/><state_interface name="velocity"/></joint>
  </ros2_control>
</robot>
XML
cat > "$N/controllers.yaml" <<'YAML'
controller_manager:
  ros__parameters:
    update_rate: 50
    joint_state_broadcaster: {type: joint_state_broadcaster/JointStateBroadcaster}
    diff_drive_controller: {type: diff_drive_controller/DiffDriveController}
diff_drive_controller:
  ros__parameters:
    left_wheel_names: ["left_wheel_joint"]
    right_wheel_names: ["right_wheel_joint"]
    wheel_separation: 0.2
    wheel_radius: 0.05
    cmd_vel_timeout: 5.0
YAML
cat > "$N/wheel_motion.py" <<'PY'
# /joint_states must change while diff_drive_controller is driven by a stamped cmd_vel (jazzy: TwistStamped).
import sys, time, rclpy
from rclpy.node import Node
from sensor_msgs.msg import JointState
from geometry_msgs.msg import TwistStamped
rclpy.init(); n = Node('wheel_motion')
pub = n.create_publisher(TwistStamped, '/diff_drive_controller/cmd_vel', 10)
pos = []
n.create_subscription(JointState, '/joint_states', lambda m: pos.append(list(m.position)) if len(m.position) == 2 else None, 10)
end = time.time() + 40
while time.time() < end and (len(pos) < 2 or abs(pos[-1][0] - pos[0][0]) < 0.5):
    m = TwistStamped(); m.header.stamp = n.get_clock().now().to_msg(); m.header.frame_id = 'base_link'; m.twist.linear.x = 0.2
    pub.publish(m); rclpy.spin_once(n, timeout_sec=0.1)
print('left wheel position', pos[0][0] if pos else None, '->', pos[-1][0] if pos else None)
sys.exit(0 if len(pos) >= 2 and pos[-1][0] - pos[0][0] >= 0.5 else 1)
PY
controller_active() { ros2 control list_controllers 2>/dev/null | grep -E "^$1 .* active" > /dev/null; }
ros2_control_mock() {
  ros2 run robot_state_publisher robot_state_publisher --ros-args -p "robot_description:=$(cat "$N/diff.urdf")" > "$N/rsp_ctl.log" 2>&1 & local rsp=$! ok=1
  ros2 run controller_manager ros2_control_node --ros-args --params-file "$N/controllers.yaml" > "$N/cm.log" 2>&1 & local cm=$!
  if wait_for 60 has_node /controller_manager \
     && limit 120 ros2 run controller_manager spawner joint_state_broadcaster diff_drive_controller --controller-manager /controller_manager > "$N/spawner.log" 2>&1 \
     && wait_for 30 controller_active joint_state_broadcaster && wait_for 30 controller_active diff_drive_controller \
     && limit 60 python3 "$N/wheel_motion.py" | tee "$N/wheel.out"; then ok=0; fi
  [ $ok -eq 0 ] || { tail -8 "$N/spawner.log"; tail -8 "$N/cm.log"; ros2 control list_controllers 2>&1 | tail -4; }
  grep -E "RT scheduling|real-time|FIFO|lock" "$N/cm.log" | head -3
  kill $rsp $cm 2>/dev/null; pkill -f "$PREFIX/.*(ros2_control_node|robot_state_publisher)"; wait $rsp $cm 2>/dev/null
  return $ok
}
check "ros2_control: controller_manager + mock hardware load and activate joint_state_broadcaster and diff_drive_controller; /joint_states follows a cmd_vel" ros2_control_mock
check "ros2_control: hardware_interface, controller_interface, controller_manager, joint_limits, control_toolbox, realtime_tools, rsl, pal_statistics libraries load" python3 -c "
import ctypes, os
from ament_index_python.packages import get_package_prefix
for pkg, lib in (('hardware_interface', 'libhardware_interface'), ('controller_interface', 'libcontroller_interface'),
                 ('controller_manager', 'libcontroller_manager'), ('joint_limits', 'libjoint_limits_helpers'),
                 ('realtime_tools', 'librealtime_tools'), ('control_toolbox', 'libcontrol_toolbox'),
                 ('rsl', 'librsl'), ('pal_statistics', 'libpal_statistics')):
    # rsl is a plain CMake package without an ament index entry: the prefix is the one of its neighbours
    prefix = get_package_prefix('hardware_interface' if pkg == 'rsl' else pkg)
    ctypes.CDLL(os.path.join(prefix, 'lib', lib + '.dylib'))
print('loaded')"
rqt_controller_manager_loads() {
  QT_QPA_PLATFORM=offscreen rqt --standalone rqt_controller_manager.controller_manager.ControllerManager > "$N/rqt_cm.log" 2>&1 & local pid=$! ok=1
  wait_for 60 grep -q '_load_plugin(.*) successful' "$N/rqt_cm.log" && sleep 3 && ok=0
  grep -q -E 'Traceback|failed to load|could not load' "$N/rqt_cm.log" && ok=1
  [ $ok -eq 0 ] || tail -15 "$N/rqt_cm.log"
  kill -KILL $pid 2>/dev/null; wait $pid 2>/dev/null
  return $ok
}
check "rqt_controller_manager loads under PySide2" rqt_controller_manager_loads
check "joint_state_publisher_gui starts under PySide2 and configures a robot" bash -c "
  ros2 run robot_state_publisher robot_state_publisher --ros-args -p \"robot_description:=\$(cat $N/diff.urdf)\" > $N/rsp_jsp.log 2>&1 &
  QT_QPA_PLATFORM=offscreen ros2 run joint_state_publisher_gui joint_state_publisher_gui > $N/jspg.log 2>&1 &
  for i in \$(seq 60); do grep -q 'Got description, configuring robot' $N/jspg.log && break; sleep 0.5; done
  r=1; grep -q 'Got description, configuring robot' $N/jspg.log && ! grep -q Traceback $N/jspg.log && r=0
  pkill -f '$PREFIX/.*(joint_state_publisher_gui|robot_state_publisher)'; [ \$r -eq 0 ] || tail -10 $N/jspg.log; exit \$r"


# --- an arm: joint_trajectory_controller on mock hardware, and every controller type of the metapackage is loadable ------
# Two revolute joints with position commands; the mock `GenericSystem` mirrors commands into its states. A FollowJointTrajectory
# goal must end with /joint_states at the goal, and the controller manager must know every controller class the packages register
# (pluginlib loads each one's library: a missing symbol or rpath fails here, not at the user's first use).
cat > "$N/arm.urdf" <<'XML'
<?xml version="1.0"?>
<robot name="mock_arm">
  <link name="base"/><link name="l1"/><link name="l2"/>
  <joint name="joint1" type="revolute">
    <parent link="base"/><child link="l1"/><axis xyz="0 0 1"/><limit lower="-3" upper="3" velocity="2" effort="10"/>
  </joint>
  <joint name="joint2" type="revolute">
    <parent link="l1"/><child link="l2"/><origin xyz="0 0 0.3"/><axis xyz="0 1 0"/><limit lower="-3" upper="3" velocity="2" effort="10"/>
  </joint>
  <ros2_control name="mock_arm" type="system">
    <hardware><plugin>mock_components/GenericSystem</plugin></hardware>
    <joint name="joint1"><command_interface name="position"/><state_interface name="position"/><state_interface name="velocity"/></joint>
    <joint name="joint2"><command_interface name="position"/><state_interface name="position"/><state_interface name="velocity"/></joint>
  </ros2_control>
</robot>
XML
cat > "$N/arm_controllers.yaml" <<'YAML'
controller_manager:
  ros__parameters:
    update_rate: 100
    joint_state_broadcaster: {type: joint_state_broadcaster/JointStateBroadcaster}
    joint_trajectory_controller: {type: joint_trajectory_controller/JointTrajectoryController}
joint_trajectory_controller:
  ros__parameters:
    joints: [joint1, joint2]
    command_interfaces: [position]
    state_interfaces: [position, velocity]
    allow_nonzero_velocity_at_trajectory_end: true
YAML
cat > "$N/trajectory.py" <<'PY'
# Send a FollowJointTrajectory goal to the controller, wait for its result, and compare /joint_states with the goal.
import sys, time, rclpy
from rclpy.action import ActionClient
from rclpy.node import Node
from builtin_interfaces.msg import Duration
from control_msgs.action import FollowJointTrajectory
from sensor_msgs.msg import JointState
from trajectory_msgs.msg import JointTrajectoryPoint
rclpy.init(); n = Node('trajectory_client')
last = {}
n.create_subscription(JointState, '/joint_states', lambda m: last.update(zip(m.name, m.position)), 10)
ac = ActionClient(n, FollowJointTrajectory, '/joint_trajectory_controller/follow_joint_trajectory')
assert ac.wait_for_server(timeout_sec=30), 'no action server'
goal = FollowJointTrajectory.Goal()
goal.trajectory.joint_names = ['joint1', 'joint2']
for t, q in ((1, [0.25, -0.15]), (2, [0.5, -0.3])):
    p = JointTrajectoryPoint(); p.positions = q; p.velocities = [0.0, 0.0]; p.time_from_start = Duration(sec=t); goal.trajectory.points.append(p)
f = ac.send_goal_async(goal); rclpy.spin_until_future_complete(n, f, timeout_sec=30)
h = f.result(); assert h and h.accepted, 'goal rejected'
r = h.get_result_async(); rclpy.spin_until_future_complete(n, r, timeout_sec=60)
code = r.result().result.error_code if r.result() else None
end = time.time() + 5
while time.time() < end: rclpy.spin_once(n, timeout_sec=0.1)
print('error_code', code, 'joint_states', last)
ok = code == 0 and abs(last.get('joint1', 9) - 0.5) < 0.02 and abs(last.get('joint2', 9) + 0.3) < 0.02
sys.exit(0 if ok else 1)
PY
arm_controller_types() {
  ros2 control list_controller_types 2>/dev/null > "$N/types.txt" || return 1
  # every `<class ... name="x/Y">` of the controller_interface plugin files of the prefix
  python3 - "$N/types.txt" <<'PY'
import sys, re
from ament_index_python.packages import get_resources, get_package_share_directory
from ament_index_python.resources import get_resource
types = open(sys.argv[1]).read()
missing = []
for pkg in sorted(get_resources('controller_interface__pluginlib__plugin')):
    rel, base = get_resource('controller_interface__pluginlib__plugin', pkg)
    for line in rel.split('\n'):
        if not line.strip(): continue
        xml = open(base + '/' + line).read() if not line.startswith('/') else open(line).read()
        for name in re.findall(r'<class\s+(?:[^>]*\s)?name="([^"]+)"', xml):
            if name not in types: missing.append(name)
print('controller classes not known to the controller manager:', missing)
sys.exit(1 if missing else 0)
PY
}
ros2_control_arm() {
  ros2 run robot_state_publisher robot_state_publisher --ros-args -p "robot_description:=$(cat "$N/arm.urdf")" > "$N/rsp_arm.log" 2>&1 & local rsp=$! ok=1
  ros2 run controller_manager ros2_control_node --ros-args --params-file "$N/arm_controllers.yaml" > "$N/cm_arm.log" 2>&1 & local cm=$!
  if wait_for 60 has_node /controller_manager \
     && limit 120 ros2 run controller_manager spawner joint_state_broadcaster joint_trajectory_controller --controller-manager /controller_manager > "$N/spawner_arm.log" 2>&1 \
     && wait_for 30 controller_active joint_trajectory_controller \
     && limit 120 python3 "$N/trajectory.py" | tee "$N/trajectory.out" \
     && arm_controller_types | tee "$N/types.out"; then ok=0; fi
  [ $ok -eq 0 ] || { tail -8 "$N/spawner_arm.log"; tail -8 "$N/cm_arm.log"; cat "$N/trajectory.out" "$N/types.out" 2>/dev/null; }
  kill $rsp $cm 2>/dev/null; pkill -f "$PREFIX/.*(ros2_control_node|robot_state_publisher)"; wait $rsp $cm 2>/dev/null
  return $ok
}
check "ros2_control: joint_trajectory_controller moves a mock arm to the goal of a FollowJointTrajectory action; every controller class loads" ros2_control_arm
