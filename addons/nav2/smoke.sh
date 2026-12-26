# shellcheck shell=bash
# The Nav2 add-on's checks. tools/smoke_test.sh sources this inside its sandbox, after the
# core's own checks, with the helpers defined there: check, limit, wait_for, has_node,
# node_stays_up, $WORK, $PREFIX, $GUI. Every check runs something; waits are polls for a
# condition (the runner has 3 cores), never fixed sleeps. As in the core's checks,
# DYLD_* is gone here: a library only found through it is a broken rpath.

N=$WORK/nav2; mkdir -p "$N"
BRINGUP="$(ros2 pkg prefix nav2_bringup)/share/nav2_bringup"

# --- the add-on is installed the way `ros2-macos-addon` says, and is this core's ---------
check "ros2-macos-addon: nav2 listed, matches this core, manifest complete" bash -c \
  "ros2-macos-addon list | grep -E '^nav2 .* ok\$' && ros2-macos-addon check"
check "add-on files are in the core's prefix" bash -c \
  "for p in nav2_bringup nav2_bt_navigator behaviortree_cpp slam_toolbox robot_localization bondcpp; do \
     d=\$(ros2 pkg prefix \$p 2>/dev/null || true); [ \"\$d\" = '$PREFIX' ] || { echo \"\$p: \$d\"; exit 1; }; done"
check "third-party libraries came with the add-on (opt/): ompl, ceres, zeromq, graphicsmagick, tbb" bash -c \
  "for d in ompl/lib/libompl ceres/lib/libceres zeromq/lib/libzmq graphicsmagick/lib/libGraphicsMagick++ tbb/lib/libtbb; do ls '$PREFIX'/opt/\$d*.dylib > /dev/null || { echo missing \$d; exit 1; }; done"
check "every opt/<name> of the add-on ships its licence texts (share/licenses/<name>/)" bash -c "
  m='$PREFIX/share/ros2_macos_addons/nav2.files'
  names=\$(sed -n 's|^opt/\([^/]*\)/.*|\1|p' \"\$m\" | sort -u)
  [ -n \"\$names\" ] || { echo \"no opt/ entries in \$m\"; exit 1; }
  for n in \$names; do
    grep -q \"^opt/\$n/share/licenses/\" \"\$m\" && [ -s \"$PREFIX/\$(grep -m1 \"^opt/\$n/share/licenses/\" \"\$m\")\" ] || { echo \"opt/\$n: no licence\"; exit 1; }
  done; echo ok"
check "with the add-on, setup.bash still puts no opt/ directory on DYLD_LIBRARY_PATH" bash -c \
  "d=\$(/bin/bash -c 'source \"$PREFIX/setup.bash\"; printf %s \"\$DYLD_LIBRARY_PATH\"'); case \":\$d:\" in *\":$PREFIX/opt/\"*) echo \"\$d\" | tr : '\\n' | grep /opt/; false;; esac"
check "THIRD_PARTY_LICENSES-nav2.md lists the add-on's libraries with version and licence" bash -c "
  f='$PREFIX/THIRD_PARTY_LICENSES-nav2.md'
  for n in ompl ceres zeromq graphicsmagick tbb png; do grep -q \"^| \$n | [^|]* | [^|]* | \" \"\$f\" || { echo \"\$n missing from \$f\"; exit 1; }; done; echo ok"
check "nothing in the add-on is, or links, SuiteSparse (CHOLMOD, SPQR, CXSparse...) or another GPL library" bash -c "
  m='$PREFIX/share/ros2_macos_addons/nav2.files'
  test -s \"\$m\" && ! grep -iE 'cholmod|suitesparse|spqr|cxsparse|umfpack|libamd|colamd|libcamd' \"\$m\" &&
  ! { grep -E '\\.(dylib|so)\$' \"\$m\" | sed 's|^|$PREFIX/|' | tr '\\n' '\\0' | xargs -0 otool -L 2>/dev/null | grep -iE 'cholmod|suitesparse|spqr|cxsparse|umfpack|libamd|colamd|libcamd|libgmp|libreadline'; }"
check "Python: nav2_simple_commander, nav2_msgs, geographic_msgs, tf_transformations, bond, slam_toolbox" python3 -c "
from nav2_simple_commander.robot_navigator import BasicNavigator
from nav2_msgs.action import NavigateToPose, ComputePathToPose
import geographic_msgs.msg, tf_transformations, bond.msg, slam_toolbox.srv
import numpy as np
q = tf_transformations.quaternion_from_euler(0, 0, 1.0)
print(np.round(q, 3))"

# --- map_server loads a PGM/YAML map and publishes /map ------------------------------
python3 - "$N" <<'PY'
import sys
w, h = 40, 30
d = bytearray([254] * (w * h))            # free
for x in range(w):                        # a wall around the map
    d[x] = d[(h - 1) * w + x] = 0
for y in range(h):
    d[y * w] = d[y * w + w - 1] = 0
for y in range(8, 22):                    # and a bar in the middle, with a gap at the top
    for x in range(18, 21):
        d[y * w + x] = 0
open(sys.argv[1] + "/map.pgm", "wb").write(b"P5\n%d %d\n255\n" % (w, h) + bytes(d))
open(sys.argv[1] + "/map.yaml", "w").write(
    "image: map.pgm\nmode: trinary\nresolution: 0.1\norigin: [0.0, 0.0, 0.0]\n"
    "negate: 0\noccupied_thresh: 0.65\nfree_thresh: 0.25\n")
PY
map_server_publishes() {  # map_server_publishes <yaml> <width> <height>
  ros2 run nav2_map_server map_server --ros-args -p yaml_filename:="$1" > "$N/map_server.log" 2>&1 & local pid=$! ok=1
  wait_for 60 has_node /map_server \
    && ros2 lifecycle set /map_server configure | grep -q 'Transitioning successful' \
    && ros2 lifecycle set /map_server activate | grep -q 'Transitioning successful' \
    && limit 30 ros2 topic echo --once --no-arr --qos-durability transient_local --qos-reliability reliable /map nav_msgs/msg/OccupancyGrid > "$N/map_echo.txt" \
    && grep -q "width: $2\$" "$N/map_echo.txt" && grep -q "height: $3\$" "$N/map_echo.txt" && grep -q 'resolution: 0.1' "$N/map_echo.txt" && ok=0
  [ $ok -eq 0 ] || { tail -8 "$N/map_server.log"; head -20 "$N/map_echo.txt" 2>/dev/null; }
  kill $pid 2>/dev/null; pkill -f "$PREFIX/.*map_server"; wait $pid 2>/dev/null
  return $ok
}
check "nav2_map_server loads a PGM/YAML map and publishes /map (GraphicsMagick)" map_server_publishes "$N/map.yaml" 40 30
# The same map as PNG: GraphicsMagick's PNG support (libpng, opt/png) is part of the add-on.
python3 - "$N" <<'PY'
import struct, sys, zlib
n = sys.argv[1]
w, h = 40, 30
pgm = open(n + "/map.pgm", "rb").read()
pix = pgm[len(pgm) - w * h:]
def chunk(t, d):
    return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
raw = b"".join(b"\x00" + pix[y * w:(y + 1) * w] for y in range(h))
open(n + "/map_png.png", "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0))
                                   + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
open(n + "/map_png.yaml", "w").write(open(n + "/map.yaml").read().replace("map.pgm", "map_png.png"))
PY
check "nav2_map_server loads a PNG map (libpng)" map_server_publishes "$N/map_png.yaml" 40 30

# --- the navigation stack, with the packages' own launch file and parameters --------------
# map_server (own lifecycle manager), static map -> odom -> base_link, a fake /odom; then
# nav2_bringup's navigation_launch.py brings up controller (MPPI), smoother, planner, route,
# behavior, bt_navigator, waypoint_follower, velocity_smoother, collision_monitor and docking
# servers under lifecycle_manager_navigation. is_active answers true only when every one of
# them (bt_navigator loading Nav2's BehaviorTree.CPP plugins included) is active.
python3 - "$BRINGUP/params/nav2_params.yaml" "$N" <<'PY'
import sys, yaml
params = yaml.safe_load(open(sys.argv[1]))
ps = params["planner_server"]["ros__parameters"]
ps["planner_plugins"] = ["GridBased", "SmacHybrid", "Smac2D"]
ps["SmacHybrid"] = {"plugin": "nav2_smac_planner::SmacPlannerHybrid", "downsample_costmap": False,
                    "allow_unknown": True, "tolerance": 0.25, "max_iterations": 100000, "minimum_turning_radius": 0.4,
                    "motion_model_for_search": "REEDS_SHEPP", "angle_quantization_bins": 72, "analytic_expansion_ratio": 3.5}
ps["Smac2D"] = {"plugin": "nav2_smac_planner::SmacPlanner2D", "allow_unknown": True, "tolerance": 0.25}
ss = params["smoother_server"]["ros__parameters"]
ss["smoother_plugins"] = ["simple_smoother", "constrained_smoother"]
ss["constrained_smoother"] = {"plugin": "nav2_constrained_smoother/ConstrainedSmoother", "reversing_enabled": True,
                              "path_downsampling_factor": 3, "path_upsampling_factor": 1, "keep_start_orientation": True,
                              "keep_goal_orientation": True}
yaml.safe_dump(params, open(sys.argv[2] + "/nav2_params.yaml", "w"))
PY
nav_stack() {  # starts everything in the background (stopped by the EXIT trap's pkill of $PREFIX/ and $WORK/)
  ros2 run nav2_map_server map_server --ros-args -p yaml_filename:="$N/map.yaml" > "$N/nav_map_server.log" 2>&1 &
  ros2 run nav2_lifecycle_manager lifecycle_manager --ros-args -r __node:=lifecycle_manager_localization \
    -p autostart:=true -p "node_names:=['map_server']" > "$N/nav_lm_loc.log" 2>&1 &
  ros2 run tf2_ros static_transform_publisher --frame-id map --child-frame-id odom > "$N/tf1.log" 2>&1 &
  ros2 run tf2_ros static_transform_publisher --frame-id odom --child-frame-id base_link > "$N/tf2.log" 2>&1 &
  ros2 topic pub -r 10 /odom nav_msgs/msg/Odometry \
    "{header: {frame_id: odom}, child_frame_id: base_link, pose: {pose: {position: {x: 0.0, y: 0.0}, orientation: {w: 1.0}}}}" \
    > "$N/odom.log" 2>&1 &
  ros2 launch nav2_bringup navigation_launch.py params_file:="$N/nav2_params.yaml" use_composition:=False autostart:=true \
    > "$N/navigation_launch.log" 2>&1 &
}
lifecycle_active() { limit 20 ros2 service call /lifecycle_manager_navigation/is_active std_srvs/srv/Trigger 2>&1 | grep -q 'success=True'; }
nav2_lifecycle_active() {
  nav_stack
  # In seconds (wait_s): one round takes up to 20 s, and a manager that lost a reply on an overloaded Mac never gets active.
  if wait_s 600 lifecycle_active; then return 0; fi
  echo "lifecycle_manager_navigation never reported active"; tail -25 "$N/navigation_launch.log"; return 1
}
check "nav2_bringup navigation_launch: lifecycle manager activates all servers (MPPI, route, docking, bt_navigator + BT plugins)" nav2_lifecycle_active
for n in controller_server smoother_server planner_server route_server behavior_server bt_navigator waypoint_follower velocity_smoother collision_monitor docking_server; do
  check "lifecycle: /$n is active" bash -c "ros2 lifecycle get /$n | grep -q 'active \[3\]'"
done

path_once() {  # path_once <planner_id>: one request to the planner server; the answer is kept in $N/path.out
  limit 120 ros2 action send_goal /compute_path_to_pose nav2_msgs/action/ComputePathToPose \
    "{start: {header: {frame_id: map}, pose: {position: {x: 0.5, y: 0.5}, orientation: {w: 1.0}}}, \
      goal: {header: {frame_id: map}, pose: {position: {x: 3.5, y: 2.5}, orientation: {w: 1.0}}}, planner_id: '$1', use_start: true}" > "$N/path.out" 2>&1
  grep -q 'Goal finished with status: SUCCEEDED' "$N/path.out" && [ "$(grep -c 'position:' "$N/path.out")" -gt 5 ]
}
# The lifecycle manager reports active as soon as the servers are; the global costmap may still be
# waiting for the map (the planner then answers START_OCCUPIED / NO_VALID_PATH): ask again until it answers.
path_from() { wait_for 90 path_once "$1" || { tail -25 "$N/path.out"; return 1; }; }
check "ros2 action send_goal /compute_path_to_pose returns a path (NavFn)" path_from GridBased
check "... with SmacPlannerHybrid (OMPL's Reeds-Shepp)" path_from SmacHybrid
check "... with SmacPlanner2D" path_from Smac2D
smooth_path() {
  local out
  out=$(limit 120 ros2 action send_goal /smooth_path nav2_msgs/action/SmoothPath \
    "{path: {header: {frame_id: map}, poses: [ \
       {header: {frame_id: map}, pose: {position: {x: 0.5, y: 0.5}, orientation: {w: 1.0}}}, \
       {header: {frame_id: map}, pose: {position: {x: 1.0, y: 0.6}, orientation: {w: 1.0}}}, \
       {header: {frame_id: map}, pose: {position: {x: 1.5, y: 1.0}, orientation: {w: 1.0}}}, \
       {header: {frame_id: map}, pose: {position: {x: 2.0, y: 1.0}, orientation: {w: 1.0}}}, \
       {header: {frame_id: map}, pose: {position: {x: 2.5, y: 1.4}, orientation: {w: 1.0}}}, \
       {header: {frame_id: map}, pose: {position: {x: 3.0, y: 1.5}, orientation: {w: 1.0}}}, \
       {header: {frame_id: map}, pose: {position: {x: 3.5, y: 2.0}, orientation: {w: 1.0}}}]}, \
      smoother_id: '$1', max_smoothing_duration: {sec: 5}, check_for_collisions: false}" 2>&1)
  echo "$out" | grep -q 'Goal finished with status: SUCCEEDED' || { echo "$out" | tail -25; return 1; }
}
check "ros2 action send_goal /smooth_path (Ceres, nav2_constrained_smoother)" smooth_path constrained_smoother
actions_served() { local l; l=$(ros2 action list 2>&1) && grep -qx /navigate_to_pose <<< "$l" && grep -qx /navigate_through_poses <<< "$l"; }
check "bt_navigator: navigate_to_pose and navigate_through_poses actions are served" wait_for 30 actions_served
pkill -f "$PREFIX/.*navigation_launch" ; pkill -f "$PREFIX/.*(controller_server|planner_server|smoother_server|route_server|behavior_server|bt_navigator|waypoint_follower|velocity_smoother|collision_monitor|opennav_docking|lifecycle_manager|map_server|static_transform_publisher)"
pkill -f "ros2 topic pub"; sleep 1

# --- RViz plugins ----------------------------------------------------------------------
# The libraries load by their full path (no DYLD_LIBRARY_PATH), and pluginlib knows them.
check "nav2_rviz_plugins and slam_toolbox's RViz plugin load (dlopen) and are registered" python3 -c "
import ctypes, glob, os, sys
from ament_index_python.packages import get_package_prefix, get_resource
for pkg, lib in (('nav2_rviz_plugins', 'libnav2_rviz_plugins.dylib'), ('slam_toolbox', 'libSlamToolboxPlugin.dylib')):
    path = os.path.join(get_package_prefix(pkg), 'lib', lib)
    ctypes.CDLL(path)
    xml, _ = get_resource('rviz_common__pluginlib__plugin', pkg)
    print(pkg, 'registered:', xml.strip()[:60])
"
if [ "$GUI" = "--gui" ]; then
  # Panels and displays of nav2_default_view.rviz are created through pluginlib: Nav2 Goal tool,
  # the Nav2 panel, costmap displays... A plugin that does not load is logged and the panel missing.
  rviz_nav2() {
    local pid ok=1
    rviz2 -d "$BRINGUP/rviz/nav2_default_view.rviz" > "$N/rviz_nav2.log" 2>&1 & pid=$!
    if wait_for 60 grep -q 'OpenGl version' "$N/rviz_nav2.log"; then
      ok=0
      for _ in $(seq 16); do kill -0 $pid 2>/dev/null || { ok=1; break; }; sleep 0.5; done   # still alive after loading its panels
    fi
    grep -qiE 'Could not load|failed to load|cannot load|Library not loaded|PluginlibException|Symbol not found' "$N/rviz_nav2.log" && ok=1
    [ $ok -eq 0 ] || tail -30 "$N/rviz_nav2.log"
    kill -KILL $pid 2>/dev/null; pkill -f "$PREFIX/.*rviz2"; wait $pid 2>/dev/null
    return $ok
  }
  check "rviz2 loads nav2_rviz_plugins' panels and tools (nav2_default_view.rviz) and keeps running" rviz_nav2
fi

# --- the other packages: each runs ------------------------------------------------------
cat > "$N/ekf.yaml" <<'YAML'
ekf_filter_node:
  ros__parameters:
    frequency: 10.0
    two_d_mode: true
    odom_frame: odom
    base_link_frame: base_link
    world_frame: odom
    odom0: /odom
    odom0_config: [false, false, false, false, false, false, true, true, false, false, false, true, false, false, false]
YAML
cat > "$N/odom_pub.py" <<'PY'
# A stamped Odometry with covariances (the EKF drops messages without a time stamp), 10 Hz.
import rclpy
from nav_msgs.msg import Odometry
rclpy.init()
node = rclpy.create_node('fake_odom')
pub = node.create_publisher(Odometry, '/odom', 10)
def tick():
    m = Odometry()
    m.header.stamp = node.get_clock().now().to_msg()
    m.header.frame_id, m.child_frame_id = 'odom', 'base_link'
    m.pose.pose.orientation.w = 1.0
    m.twist.twist.linear.x = 0.2
    for i in range(6):
        m.pose.covariance[i * 7] = 0.01
        m.twist.covariance[i * 7] = 0.01
    pub.publish(m)
node.create_timer(0.1, tick)
rclpy.spin(node)
PY
ekf_fuses_odometry() {
  ros2 run robot_localization ekf_node --ros-args --params-file "$N/ekf.yaml" > "$N/ekf.log" 2>&1 & local pid=$! ok=1
  python3 "$N/odom_pub.py" > "$N/ekf_odom.log" 2>&1 & local pub=$!
  limit 60 ros2 topic echo --once --no-arr /odometry/filtered nav_msgs/msg/Odometry > "$N/ekf_out.txt" && grep -q 'child_frame_id: base_link' "$N/ekf_out.txt" && ok=0
  [ $ok -eq 0 ] || { tail -8 "$N/ekf.log" "$N/ekf_odom.log"; }
  kill $pub $pid 2>/dev/null; pkill -f "$PREFIX/.*ekf_node"; pkill -f odom_pub.py
  return $ok
}
check "robot_localization ekf_node fuses /odom into /odometry/filtered" ekf_fuses_odometry
# slam_toolbox mapping a synthetic room: lifecycle configure (the CeresSolver plugin picks its sparse
# library: SuiteSparse is not in this Ceres, so Eigen's) and activate, then scans of a robot that
# creeps along a corridor; /map must come out with the walls in it. (Loop-closure solves are
# measured by addons/nav2/bench; the scan matcher, Boost serialization, TBB and karto run here.)
cat > "$N/room_feeder.py" <<'PY'
import math, sys, time, rclpy
from rclpy.node import Node
from rclpy.qos import QoSProfile, DurabilityPolicy, ReliabilityPolicy
from sensor_msgs.msg import LaserScan
from nav_msgs.msg import OccupancyGrid
from geometry_msgs.msg import TransformStamped
from tf2_ros import TransformBroadcaster
rclpy.init(); n = Node('room_feeder')
pub = n.create_publisher(LaserScan, '/scan', 10)
br = TransformBroadcaster(n)
grid = {}
n.create_subscription(OccupancyGrid, '/map', lambda g: grid.__setitem__('g', g),
                      QoSProfile(depth=1, durability=DurabilityPolicy.TRANSIENT_LOCAL, reliability=ReliabilityPolicy.RELIABLE))
def ray(x, y, a):  # distance to the walls of a 12 x 4 m corridor, with a pillar at (6, 0)
    best = 30.0
    dx, dy = math.cos(a), math.sin(a)
    for t_wall in ((6 - x) / dx if dx > 1e-9 else (-6 - x) / dx if dx < -1e-9 else None,
                   (2 - y) / dy if dy > 1e-9 else (-2 - y) / dy if dy < -1e-9 else None):
        if t_wall and 0 < t_wall < best: best = t_wall
    px, py = 6 - x, -y                                   # pillar: circle of 0.5 m
    b = dx * px + dy * py; c = px * px + py * py - 0.25
    if b * b - c > 0:
        t_p = b - math.sqrt(b * b - c)
        if 0 < t_p < best: best = t_p
    return best
steps = int(sys.argv[1])
for i in range(steps):
    x = -4.0 + 0.1 * i; stamp = n.get_clock().now().to_msg()
    tf = TransformStamped(); tf.header.stamp = stamp; tf.header.frame_id = 'odom'; tf.child_frame_id = 'base_footprint'
    tf.transform.translation.x = x; tf.transform.rotation.w = 1.0
    tf2 = TransformStamped(); tf2.header.stamp = stamp; tf2.header.frame_id = 'base_footprint'; tf2.child_frame_id = 'laser'
    tf2.transform.rotation.w = 1.0
    br.sendTransform([tf, tf2])
    s = LaserScan(); s.header.stamp = stamp; s.header.frame_id = 'laser'
    s.angle_min, s.angle_max, s.angle_increment = -math.pi, math.pi, math.radians(1.0)
    s.range_min, s.range_max, s.time_increment, s.scan_time = 0.1, 25.0, 0.0, 0.1
    s.ranges = [min(ray(x, 0.0, s.angle_min + k * s.angle_increment), 24.0) for k in range(361)]
    pub.publish(s)
    end = time.time() + 0.15
    while time.time() < end: rclpy.spin_once(n, timeout_sec=0.02)
end = time.time() + 15
while time.time() < end and 'g' not in grid: rclpy.spin_once(n, timeout_sec=0.2)
g = grid.get('g')
occupied = sum(1 for v in g.data if v == 100) if g else 0
print('map', (g.info.width, g.info.height) if g else None, 'occupied cells', occupied)
sys.exit(0 if g and occupied > 100 else 1)
PY
slam_maps_a_room() {
  ros2 run slam_toolbox async_slam_toolbox_node --ros-args --params-file "$(ros2 pkg prefix slam_toolbox)/share/slam_toolbox/config/mapper_params_online_async.yaml" \
    -p minimum_travel_distance:=0.05 -p minimum_time_interval:=0.05 -p map_update_interval:=1.0 -p throttle_scans:=1 -p laser_frame:=laser > "$N/slam.log" 2>&1 & local pid=$! ok=1
  if wait_for 40 has_node /slam_toolbox \
     && ros2 lifecycle set /slam_toolbox configure | grep -q 'Transitioning successful' \
     && ros2 lifecycle set /slam_toolbox activate | grep -q 'Transitioning successful' \
     && limit 120 python3 "$N/room_feeder.py" 80 | tee "$N/room.out"; then ok=0; fi
  [ $ok -eq 0 ] || { tail -12 "$N/slam.log"; }
  grep -q 'not available' "$N/slam.log" && { echo "solver: $(grep 'not available' "$N/slam.log")"; ok=1; }
  kill $pid 2>/dev/null; pkill -f "$PREFIX/.*async_slam_toolbox_node"; wait $pid 2>/dev/null
  return $ok
}
check "slam_toolbox configures its Ceres solver, activates, and maps a synthetic corridor" slam_maps_a_room
check "slam_toolbox async node starts (Ceres, TBB, karto) and stays up" node_stays_up /slam_toolbox slam_toolbox async_slam_toolbox_node
check "nav2_amcl starts and stays up" node_stays_up /amcl nav2_amcl amcl
check "nav2_costmap_2d standalone costmap node starts" node_stays_up /costmap/costmap nav2_costmap_2d nav2_costmap_2d --ros-args -r __ns:=/costmap -r __node:=costmap
check "BehaviorTree.CPP: the Nav2 BT plugin libraries load" python3 -c "
import ctypes, glob, os
from ament_index_python.packages import get_package_prefix
libs = sorted(glob.glob(os.path.join(get_package_prefix('nav2_behavior_tree'), 'lib', 'libnav2_*_bt_node.dylib')))
assert len(libs) > 40, libs
for l in libs: ctypes.CDLL(l)
print(len(libs), 'plugin libraries loaded')"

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

# --- the loopback simulations of nav2_bringup (no Gazebo): the whole stack, composed, headless, on the robot -----
# descriptions of nav2_minimal_tb3_sim / nav2_minimal_tb4_description. The loopback simulator waits for an initial pose
# (RViz's "2D Pose Estimate"): publish it until it says it has it; then a NavigateToPose goal must succeed.
loopback_goal() {  # loopback_goal <tb3|tb4> <initial x> <initial y> <goal x> <goal y>
  local name=$1 ix=$2 iy=$3 gx=$4 gy=$5 pid ok=1 log="$N/loopback_$1.log"
  # perl directly: $pid is then limit.pl, whose SIGTERM handler takes down the whole process group of the launch
  perl "$WORK/limit.pl" 900 ros2 launch nav2_bringup "${name}_loopback_simulation.launch.py" use_rviz:=False > "$log" 2>&1 & pid=$!
  pose_given() { grep -q 'Received initial pose' "$log" || { ros2 topic pub --once /initialpose geometry_msgs/msg/PoseWithCovarianceStamped \
    "{header: {frame_id: map}, pose: {pose: {position: {x: $ix, y: $iy}, orientation: {w: 1.0}}}}" > /dev/null 2>&1; false; }; }
  goal_once() { limit 120 ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose \
    "{pose: {header: {frame_id: map}, pose: {position: {x: $gx, y: $gy}, orientation: {w: 1.0}}}}" > "$N/goal_$name.out" 2>&1 \
    && grep -q 'Goal finished with status: SUCCEEDED' "$N/goal_$name.out"; }
  if wait_for 180 pose_given && wait_for 300 lifecycle_active && wait_for 240 goal_once; then ok=0; fi
  [ $ok -eq 0 ] || { grep -E 'ERROR|FATAL' "$log" | tail -6; tail -12 "$N/goal_$name.out" 2>/dev/null; }
  kill $pid 2>/dev/null; wait $pid 2>/dev/null
  pkill -f "$PREFIX/.*(component_container|loopback_simulator|robot_state_publisher|map_server|lifecycle_manager)"
  return $ok
}
check "tb4_loopback_simulation.launch.py (headless) comes up and a NavigateToPose goal succeeds" loopback_goal tb4 0.0 0.0 1.0 0.0
check "tb3_loopback_simulation.launch.py (headless) comes up and a NavigateToPose goal succeeds" loopback_goal tb3 -2.0 -0.5 -1.0 -0.5
