# shellcheck shell=bash
# The MoveIt add-on's checks. tools/smoke_test.sh sources this inside its sandbox, after the core's own checks, with the
# helpers defined there: check, skip, limit, wait_for, wait_s, spawn, stop_spawned, has_node, $WORK, $PREFIX, $ROOT, $GUI,
# $ADDONS. Every check runs something; waits are polls for a condition with a timeout in real seconds, never fixed sleeps; a
# check that fails says which step failed and shows the tail of the log it read. As in the core's checks, DYLD_* is gone here:
# a library only found through it is a broken rpath. The planning checks run `move_group` on the Panda of moveit_resources
# with ros2_control's mock hardware (nothing is simulated beyond that: the controller manager, the trajectory controller and
# the action server are the real ones) and talk to it through its ROS API, as a user's program does.

M=$WORK/moveit; mkdir -p "$M"
SRC_USER="$ROOT/addons/moveit/user_workspace"

# --- the add-on is installed the way `ros2-macos-addon` says, and is this core's ---------------
check "ros2-macos-addon: moveit listed, matches this core and the ros2_control it was built against, manifest complete" bash -c \
  "ros2-macos-addon list | grep -E '^moveit .* ok\$' && ros2-macos-addon list | grep -E '^ros2_control .* ok\$' && ros2-macos-addon check"
check "moveit requires ros2_control: it is installed and no file is in both manifests" bash -c "
  grep -q '^requires=ros2_control\$' '$PREFIX/share/ros2_macos_addons/moveit.core' || { echo 'no requires=ros2_control in moveit.core'; exit 1; }
  sort '$PREFIX/share/ros2_macos_addons/moveit.files' '$PREFIX/share/ros2_macos_addons/ros2_control.files' | uniq -d | head -3 > '$M/overlap_rc.txt'
  [ ! -s '$M/overlap_rc.txt' ] || { cat '$M/overlap_rc.txt'; exit 1; }
  echo ok"
check "every package of Ubuntu's ros-jazzy-moveit (and the other packages built from moveit2) is in the core's prefix" bash -c "
  for p in moveit moveit_common moveit_core moveit_kinematics moveit_msgs moveit_planners moveit_planners_ompl moveit_planners_chomp \
           chomp_motion_planner pilz_industrial_motion_planner moveit_planners_stomp stomp moveit_plugins moveit_simple_controller_manager \
           moveit_ros moveit_ros_planning moveit_ros_planning_interface moveit_ros_move_group moveit_ros_warehouse moveit_ros_visualization \
           moveit_ros_robot_interaction moveit_ros_occupancy_map_monitor moveit_ros_perception moveit_ros_benchmarks moveit_ros_control_interface \
           moveit_servo moveit_hybrid_planning moveit_py moveit_ros_trajectory_cache moveit_setup_assistant moveit_setup_framework \
           moveit_setup_core_plugins moveit_setup_srdf_plugins moveit_setup_controllers moveit_setup_app_plugins moveit_configs_utils \
           moveit_resources_panda_description moveit_resources_panda_moveit_config srdfdom geometric_shapes eigen_stl_containers random_numbers \
           object_recognition_msgs octomap_msgs osqp_vendor warehouse_ros warehouse_ros_sqlite urdfdom_py launch_param_builder \
           topic_tools topic_tools_interfaces py_binding_tools; do
    d=\$(ros2 pkg prefix \$p 2>/dev/null || true); [ \"\$d\" = '$PREFIX' ] || { echo \"\$p: '\$d'\"; exit 1; }
  done
  # ruckig is a plain CMake package (no ament index entry): its library and CMake files
  [ -e '$PREFIX/lib/libruckig.dylib' ] && ls '$PREFIX'/lib/cmake/ruckig/ruckig-config.cmake > /dev/null || { echo 'ruckig: no lib/libruckig.dylib or lib/cmake/ruckig'; exit 1; }
  echo ok"
check "no file name of the add-on has an empty version in it (libname..dylib: an unset CMake VERSION)" bash -c "! grep -E '\\.\\.(dylib|so)\$|[a-z]\\.\\.[0-9]' '$PREFIX/share/ros2_macos_addons/moveit.files' | head -3 | grep ."
check "third-party libraries came with the add-on (opt/): moveit_fcl, moveit_libccd, moveit_octomap, moveit_ompl, moveit_osqp, moveit_qhull, moveit_boost" bash -c \
  "for d in moveit_fcl/lib/libfcl moveit_libccd/lib/libccd moveit_octomap/lib/liboctomap moveit_ompl/lib/libompl moveit_osqp/lib/libosqp moveit_qhull/lib/libqhull_r moveit_boost/lib/libmoveit_boost_iostreams moveit_boost/lib/libmoveit_boost_random; do \
     ls '$PREFIX'/opt/\$d*.dylib > /dev/null 2>&1 || { echo missing \$d; exit 1; }; done"
check "no library of the add-on is linked to Homebrew, Xcode or a build tree, every @rpath dependency is found, and no library name of the add-on exists twice in the prefix" python3 - "$PREFIX" <<'PY'
import collections, os, subprocess, sys
prefix = sys.argv[1]
files = [l.strip() for l in open(prefix + "/share/ros2_macos_addons/moveit.files") if l.rstrip("\n").endswith((".dylib", ".so"))]
assert len(files) > 200, len(files)
paths = [os.path.join(prefix, f) for f in files]
out = subprocess.run(["otool", "-L"] + paths, capture_output=True, text=True).stdout
deps = [l.strip() for l in out.splitlines() if l.startswith("\t")]
bad = [l for l in deps if "/opt/homebrew" in l or "/usr/local/" in l or "/Applications/Xcode" in l or "/Users/" in l or "/.deps/" in l]
assert not bad, bad[:5]
import re
other = [l for l in deps if re.search(r"/(libgomp|libiomp5?|libomp)[.0-9]*\.dylib", l)]   # not libompl (OMPL)
assert not other, ("the add-on links an OpenMP runtime", other[:5])
# one copy of every third-party library family in the whole prefix: no libfcl, libccd, liboctomap, libompl, libosqp, libqhull in two places
allfiles = collections.defaultdict(list)
for root, _, names in os.walk(prefix + "/opt"):
    for n in names:
        if n.endswith(".dylib") and not os.path.islink(os.path.join(root, n)):
            allfiles[n.split(".")[0]].append(os.path.join(root, n)[len(prefix) + 1:])
dups = {k: v for k, v in allfiles.items() if len(v) > 1 and k in ("libfcl", "libccd", "liboctomap", "liboctomath", "libompl", "libosqp", "libqhull_r", "libqhull", "libdynamicedt3d")}
own = {k: [x for x in v if x.startswith("opt/moveit_")] for k, v in dups.items()}
print("copies of the same library name in several opt/ prefixes (the add-ons keep their own; reported, not an error):", dups)
assert not [k for k, v in own.items() if len(v) > 1], ("one library twice inside the add-on's own prefixes", own)
core_copies = {k: v for k, v in dups.items() if any(not x.startswith("opt/moveit_") and x.split("/")[1] in ("boost", "eigen", "bullet", "opencv", "tinyxml2") for x in v)}
assert not core_copies, ("the add-on repeats a library of the core", core_copies)
print(len(files), "libraries checked")
PY

# --- licences ---------------------------------------------------------------------------------
check "every opt/<name> of the add-on ships its licence texts (share/licenses/<name>/) and an INFO, and a SOURCE where a licence asks for it" bash -c "
  m='$PREFIX/share/ros2_macos_addons/moveit.files'
  names=\$(sed -n 's|^opt/\([^/]*\)/.*|\1|p' \"\$m\" | sort -u)
  [ -n \"\$names\" ] || { echo \"no opt/ entries in \$m\"; exit 1; }
  for n in \$names; do
    grep -q \"^opt/\$n/share/licenses/\$n/INFO\\$\" \"\$m\" && [ -s \"$PREFIX/opt/\$n/share/licenses/\$n/INFO\" ] || { echo \"opt/\$n: no INFO\"; exit 1; }
    [ \$(grep -c \"^opt/\$n/share/licenses/\$n/\" \"\$m\") -ge 2 ] || { echo \"opt/\$n: no licence text\"; exit 1; }
  done
  echo \$names | tr ' ' '\n' | sort | tr '\n' ' '"
check "THIRD_PARTY_LICENSES-moveit.md lists every library with version and licence" bash -c "
  f='$PREFIX/THIRD_PARTY_LICENSES-moveit.md'
  for n in moveit_fcl moveit_libccd moveit_octomap moveit_ompl moveit_osqp moveit_qhull moveit_boost; do grep -q \"^| \$n | [^|]* | [^|]* | \" \"\$f\" || { echo \"\$n missing from \$f\"; exit 1; }; done
  echo ok"
check "every package of the add-on has its licence: a <license> tag in its package.xml, and a licence file for ruckig" python3 - "$PREFIX" <<'PY'
import os, re, sys
prefix = sys.argv[1]
manifest = [l.strip() for l in open(prefix + "/share/ros2_macos_addons/moveit.files")]
pkgs = sorted({m.split("/")[4] for m in manifest if m.startswith("share/ament_index/resource_index/packages/")})
bad = []
for p in pkgs:
    f = "%s/share/%s/package.xml" % (prefix, p)
    if not os.path.isfile(f) or not re.search(r"<license[^>]*>[^<]+<", open(f).read()):
        bad.append(p)
print(len(pkgs), "packages;", "without a licence tag:", bad)
assert any(m == "share/ruckig/LICENSE" for m in manifest), "ruckig installs no LICENSE"
sys.exit(1 if bad else 0)
PY
check "the licence notes are shipped (share/licenses/moveit/NOTES.md) and name the LGPL file and the Apache-2.0 Panda meshes" bash -c "
  f='$PREFIX/share/licenses/moveit/NOTES.md'
  grep -q 'chainiksolver_vel_mimic_svd' \"\$f\" && grep -q 'LGPL-2.1' \"\$f\" && grep -q 'franka_ros' \"\$f\" && grep -q 'IKFast' \"\$f\" || { echo 'NOTES.md incomplete'; exit 1; }
  head -c 300 \"\$f\"; echo"
check "nothing of the add-on is GPL-only: no GPL text among the licence files of the add-on's libraries" bash -c "
  m='$PREFIX/share/ros2_macos_addons/moveit.files'
  for f in \$(grep -E '/share/licenses/.*(GPL|gpl)' \"\$m\"); do echo \"GPL text: \$f\"; bad=1; done
  [ -z \"\${bad:-}\" ] || exit 1
  echo ok"

# --- plugins: pluginlib loads every one of them (a missing symbol or rpath fails here, not at the user's first use) ----------------------
cat > "$M/plugins.py" <<'PY'
# Loads the classes of every moveit plugin description with pluginlib's own loader: the ROS 2 way, through ament's resource index.
import ctypes, os, re, subprocess, sys
from ament_index_python.packages import get_package_prefix
from ament_index_python.resources import get_resource, get_resources
found = {}
tbl = {}
for rtype in sorted(os.listdir(get_package_prefix("moveit_core") + "/share/ament_index/resource_index")):
    if not rtype.endswith("__pluginlib__plugin"):
        continue
    for pkg in get_resources(rtype):
        if not (pkg.startswith(("moveit", "pilz", "chomp", "stomp", "ompl"))):
            continue
        content, base = get_resource(rtype, pkg)
        for line in content.splitlines():
            if not line.strip():
                continue
            path = line if os.path.isabs(line) else os.path.join(base, line)
            xml = re.sub(r"<!--.*?-->", "", open(path).read(), flags=re.S)   # a library or class in a comment is not registered
            for lib in re.findall(r'<library\s+path="([^"]+)"', xml):
                tbl.setdefault((rtype, pkg), set()).add(lib)
            for name in re.findall(r'<class\s+(?:[^>]*\s)?name="([^"]+)"', xml):
                found.setdefault(rtype, []).append((pkg, name))
bad = []
for (rtype, pkg), libs in sorted(tbl.items()):
    prefix = get_package_prefix(pkg)
    for lib in libs:
        cand = [os.path.join(prefix, "lib", "lib" + lib + ".dylib"), os.path.join(prefix, "lib", "lib" + os.path.basename(lib) + ".dylib")]
        ok = False
        for c in cand:
            if os.path.exists(c):
                try:
                    ctypes.CDLL(c); ok = True
                except OSError as e:
                    bad.append("%s %s: %s" % (pkg, c, e)); ok = True
                break
        if not ok:
            bad.append("%s: library %s not found" % (pkg, lib))
n = sum(len(v) for v in found.values())
print("%d plugin classes in %d resource types, %d libraries loaded" % (n, len(found), sum(len(l) for l in tbl.values())))
for k, v in sorted(found.items()):
    print("  %s: %d classes" % (k, len(v)))
need = {"OMPL": "ompl_interface/OMPLPlanner", "Pilz": "pilz_industrial_motion_planner/CommandPlanner", "CHOMP": "chomp_interface/CHOMPPlanner",
        "STOMP": "stomp_moveit/StompPlanner", "KDL kinematics": "kdl_kinematics_plugin/KDLKinematicsPlugin", "Ruckig smoothing": "default_planning_response_adapters/AddRuckigTrajectorySmoothing",
        "FCL collision": "FCL", "Bullet collision": "Bullet", "ros2_control controller manager": "moveit_ros_control_interface/Ros2ControlManager",
        "octomap from point clouds": "occupancy_map_monitor/PointCloudOctomapUpdater", "octomap from depth images": "occupancy_map_monitor/DepthImageOctomapUpdater"}
allnames = {n for v in found.values() for _, n in v}
for what, cls in need.items():
    if cls not in allnames:
        bad.append("%s: class %s is not registered" % (what, cls))
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
check "pluginlib: the plugin libraries of the moveit packages (OMPL, Pilz, CHOMP, STOMP, KDL kinematics, FCL collision, ...) load and the classes are registered" python3 "$M/plugins.py"

# --- a library of the add-on is the one that loads: FCL, OMPL, octomap are not found twice in one process --------------------------------
check "the libraries of the add-on's third-party prefixes are the ones a loaded moveit_core / move_group links (one copy of each in the process)" python3 - "$PREFIX" <<'PY'
import ctypes, os, subprocess, sys
prefix = sys.argv[1]
ctypes.CDLL(prefix + "/lib/libmoveit_collision_detection_fcl.dylib")
ctypes.CDLL(prefix + "/lib/libmoveit_ompl_interface.dylib") if os.path.exists(prefix + "/lib/libmoveit_ompl_interface.dylib") else None
ctypes.CDLL(prefix + "/lib/libmoveit_robot_model.dylib")
out = subprocess.run(["vmmap", "-w", str(os.getpid())], capture_output=True, text=True).stdout
import re
libs = sorted({l.split()[-1] for l in out.splitlines() if re.search(r"/lib(fcl|ccd|octomap|octomath|dynamicedt3d|ompl|osqp|qhull_r|qhull)[.0-9]*\.dylib", l)})
print("\n".join(libs))
names = [os.path.basename(l).split(".")[0] for l in libs]
assert len(names) == len(set(names)), "two copies of one library: %s" % libs
assert any("libfcl" in l for l in libs), "libfcl not loaded by moveit_collision_detection_fcl"
assert all("/opt/moveit_" in l for l in libs), [l for l in libs if "/opt/moveit_" not in l]
PY

# --- the demo stack: ros2_control with mock hardware + move_group on the Panda -----------------------------------------------------------
cat > "$M/moveit_demo.launch.py" <<'PY'
# What moveit_resources_panda_moveit_config's demo.launch.py starts, without the database and with RViz only on request: robot_state_publisher,
# a static world frame, ros2_control_node with mock hardware, the three spawners, move_group (OMPL, CHOMP, Pilz, STOMP) and
# optionally moveit_servo.
import os
from ament_index_python.packages import get_package_share_directory
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument
from launch.conditions import IfCondition
from launch.substitutions import LaunchConfiguration
from launch_param_builder import ParameterBuilder
from launch_ros.actions import Node
from moveit_configs_utils import MoveItConfigsBuilder


def generate_launch_description():
    moveit_config = (
        MoveItConfigsBuilder("moveit_resources_panda")
        .robot_description(file_path="config/panda.urdf.xacro", mappings={"ros2_control_hardware_type": "mock_components"})
        .robot_description_semantic(file_path="config/panda.srdf")
        .planning_scene_monitor(publish_robot_description=True, publish_robot_description_semantic=True)
        .trajectory_execution(file_path="config/gripper_moveit_controllers.yaml")
        .planning_pipelines(pipelines=["ompl", "chomp", "pilz_industrial_motion_planner", "stomp"])
        .to_moveit_configs()
    )
    share = get_package_share_directory("moveit_resources_panda_moveit_config")
    servo_params = {"moveit_servo": ParameterBuilder("moveit_servo").yaml("config/panda_simulated_config.yaml").to_dict()}
    nodes = [
        Node(package="moveit_ros_move_group", executable="move_group", output="screen", parameters=[moveit_config.to_dict()]),
        Node(package="tf2_ros", executable="static_transform_publisher", arguments=["0", "0", "0", "0", "0", "0", "world", "panda_link0"]),
        Node(package="robot_state_publisher", executable="robot_state_publisher", parameters=[moveit_config.robot_description]),
        Node(package="controller_manager", executable="ros2_control_node", parameters=[os.path.join(share, "config", "ros2_controllers.yaml")],
             remappings=[("/controller_manager/robot_description", "/robot_description")], output="screen"),
        Node(package="controller_manager", executable="spawner", arguments=["joint_state_broadcaster", "--controller-manager", "/controller_manager"]),
        Node(package="controller_manager", executable="spawner", arguments=["panda_arm_controller", "-c", "/controller_manager"]),
        Node(package="controller_manager", executable="spawner", arguments=["panda_hand_controller", "-c", "/controller_manager"]),
        Node(package="moveit_servo", executable="servo_node", name="servo_node", output="screen",
             parameters=[servo_params, {"update_period": 0.01}, {"planning_group_name": "panda_arm"}, moveit_config.robot_description,
                         moveit_config.robot_description_semantic, moveit_config.robot_description_kinematics, moveit_config.joint_limits],
             condition=IfCondition(LaunchConfiguration("servo"))),
        # as in demo.launch.py: the display needs the kinematics for its interactive markers
        Node(package="rviz2", executable="rviz2", name="rviz2", output="screen", arguments=["-d", os.path.join(share, "launch", "moveit.rviz")],
             parameters=[moveit_config.robot_description, moveit_config.robot_description_semantic, moveit_config.planning_pipelines,
                         moveit_config.robot_description_kinematics, moveit_config.joint_limits],
             condition=IfCondition(LaunchConfiguration("rviz"))),
    ]
    return LaunchDescription([DeclareLaunchArgument("servo", default_value="false"), DeclareLaunchArgument("rviz", default_value="false")] + nodes)
PY

# The client: everything goes through the ROS API of move_group, as a user's program does (the MoveGroup action, /apply_planning_scene,
# /check_state_validity, /compute_fk). One file, one sub-command per check.
cat > "$M/mg.py" <<'PY'
import argparse, json, math, sys, time
import rclpy
from rclpy.action import ActionClient
from rclpy.node import Node
from geometry_msgs.msg import Pose
from moveit_msgs.action import MoveGroup
from moveit_msgs.msg import (BoundingVolume, CollisionObject, Constraints, JointConstraint, MotionPlanRequest, MoveItErrorCodes,
                             OrientationConstraint, PlanningScene, PositionConstraint, RobotState)
from moveit_msgs.srv import ApplyPlanningScene, GetPositionFK, GetStateValidity
from sensor_msgs.msg import JointState
from shape_msgs.msg import SolidPrimitive

ARM = ["panda_joint%d" % i for i in range(1, 8)]
READY = [0.0, -0.785398, 0.0, -2.356194, 0.0, 1.570796, 0.785398]
GOAL = [1.2, 0.3, -0.8, -1.6, 0.4, 2.0, 0.3]            # a second, quite different configuration
CODES = {v: k for k, v in vars(MoveItErrorCodes).items() if isinstance(v, int) and k.isupper()}

rclpy.init()
node = Node("mg_client")


def call(client, req, what, timeout=60):
    if not client.wait_for_service(timeout_sec=timeout):
        sys.exit("service %s not available" % what)
    f = client.call_async(req)
    rclpy.spin_until_future_complete(node, f, timeout_sec=timeout)
    if f.result() is None:
        sys.exit("no answer from %s" % what)
    return f.result()


fk_client = node.create_client(GetPositionFK, "/compute_fk")
valid_client = node.create_client(GetStateValidity, "/check_state_validity")
scene_client = node.create_client(ApplyPlanningScene, "/apply_planning_scene")
action = ActionClient(node, MoveGroup, "/move_action")
current = {}
node.create_subscription(JointState, "/joint_states", lambda m: current.update(zip(m.name, m.position)), 10)


def state(q):
    s = RobotState(); s.joint_state.name = list(ARM); s.joint_state.position = list(q); return s


def tip(q, link="panda_link8"):
    r = GetPositionFK.Request(); r.header.frame_id = "panda_link0"; r.fk_link_names = [link]; r.robot_state = state(q)
    res = call(fk_client, r, "/compute_fk")
    p = res.pose_stamped[0].pose
    return p


def xyz(p):
    return (p.position.x, p.position.y, p.position.z)


def valid(q):
    r = GetStateValidity.Request(); r.group_name = "panda_arm"; r.robot_state = state(q)
    return call(valid_client, r, "/check_state_validity").valid


def box(name, centre, size, add=True):
    o = CollisionObject(); o.id = name; o.header.frame_id = "panda_link0"
    o.operation = CollisionObject.ADD if add else CollisionObject.REMOVE
    if add:
        s = SolidPrimitive(); s.type = SolidPrimitive.BOX; s.dimensions = list(size)
        p = Pose(); p.position.x, p.position.y, p.position.z = centre; p.orientation.w = 1.0
        o.primitives.append(s); o.primitive_poses.append(p)
    return o


def apply_objects(objs):
    ps = PlanningScene(); ps.is_diff = True; ps.world.collision_objects = objs
    r = ApplyPlanningScene.Request(); r.scene = ps
    assert call(scene_client, r, "/apply_planning_scene").success, "apply_planning_scene refused"


def joint_goal(q, tol=1e-3):
    c = Constraints()
    for n, v in zip(ARM, q):
        c.joint_constraints.append(JointConstraint(joint_name=n, position=float(v), tolerance_above=tol, tolerance_below=tol, weight=1.0))
    return c


def pose_goal(p, tol=0.002, link="panda_link8"):
    c = Constraints()
    pc = PositionConstraint(); pc.header.frame_id = "panda_link0"; pc.link_name = link; pc.weight = 1.0
    s = SolidPrimitive(); s.type = SolidPrimitive.SPHERE; s.dimensions = [tol]
    pc.constraint_region.primitives.append(s); pc.constraint_region.primitive_poses.append(p)
    oc = OrientationConstraint(); oc.header.frame_id = "panda_link0"; oc.link_name = link; oc.orientation = p.orientation
    oc.absolute_x_axis_tolerance = oc.absolute_y_axis_tolerance = oc.absolute_z_axis_tolerance = 0.01; oc.weight = 1.0
    c.position_constraints.append(pc); c.orientation_constraints.append(oc)
    return c


def move(goal, start=None, pipeline="ompl", planner="", plan_only=True, time_limit=20.0, attempts=4, scale=0.5, retries=0):
    """Send one MoveGroup goal; returns (error code, trajectory points as [(time, positions)], the request).
    retries: plan again when the pipeline refused the plan. OMPL's path, once time-parameterized (TOTG rounds corners by up to its path tolerance),
    can touch an obstacle that the path itself clears: the ValidateSolution adapter then refuses it, correctly, and a new random path usually passes."""
    for _ in range(retries):
        code, names, pts = move(goal, start, pipeline, planner, plan_only, time_limit, attempts, scale)
        if code == MoveItErrorCodes.SUCCESS:
            return code, names, pts
        print("planning was refused (%s); planning again" % CODES.get(code, code))
    req = MotionPlanRequest()
    req.group_name = "panda_arm"; req.pipeline_id = pipeline; req.planner_id = planner
    req.num_planning_attempts = attempts; req.allowed_planning_time = time_limit
    req.max_velocity_scaling_factor = scale; req.max_acceleration_scaling_factor = scale
    req.goal_constraints = [goal]
    if start is not None:
        req.start_state = state(start)
    else:
        req.start_state.is_diff = True
    g = MoveGroup.Goal(); g.request = req; g.planning_options.plan_only = plan_only
    if not action.wait_for_server(timeout_sec=60):
        sys.exit("no /move_action action server (the MoveGroup action of move_group)")
    f = action.send_goal_async(g); rclpy.spin_until_future_complete(node, f, timeout_sec=30)
    h = f.result()
    if not h or not h.accepted:
        sys.exit("goal not accepted")
    r = h.get_result_async(); rclpy.spin_until_future_complete(node, r, timeout_sec=time_limit * attempts + 120)
    res = r.result().result
    pts = [(p.time_from_start.sec + p.time_from_start.nanosec * 1e-9, list(p.positions)) for p in res.planned_trajectory.joint_trajectory.points]
    names = list(res.planned_trajectory.joint_trajectory.joint_names)
    return res.error_code.val, names, pts


def need_success(code, what):
    if code != MoveItErrorCodes.SUCCESS:
        sys.exit("%s: error code %s (%d), not SUCCESS" % (what, CODES.get(code, "?"), code))


def wait_states(q, tol=0.02, timeout=40):
    end = time.time() + timeout
    while time.time() < end:
        rclpy.spin_once(node, timeout_sec=0.1)
        if all(n in current for n in ARM) and all(abs(current[n] - v) < tol for n, v in zip(ARM, q)):
            return True
    return False


def dist(a, b):
    return math.dist(a, b)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("case")
    o = ap.parse_args()
    c = o.case
    if c == "ready":     # move to the ready pose through the trajectory controller (the start of every other case)
        code, names, pts = move(joint_goal(READY), plan_only=False)
        need_success(code, "move to ready")
        assert wait_states(READY), "joint_states did not reach ready: %s" % {n: round(current.get(n, 9), 3) for n in ARM}
        print("at ready:", [round(current[n], 3) for n in ARM])
    elif c == "joint":   # OMPL, joint goal, plan and execute; /joint_states must end at the goal
        code, names, pts = move(joint_goal(GOAL), plan_only=False)
        need_success(code, "OMPL joint goal")
        assert names == ARM, names
        assert len(pts) > 2, "a trajectory of %d points" % len(pts)
        assert dist(pts[0][1], READY) < 0.05, "does not start at ready: %s" % pts[0][1]
        assert wait_states(GOAL), "joint_states did not reach the goal: %s" % {n: round(current.get(n, 9), 3) for n in ARM}
        print("OMPL joint goal: %d points, %.2f s, /joint_states at the goal" % (len(pts), pts[-1][0]))
    elif c == "pose":    # OMPL, pose goal = the tip of a third configuration; the executed tip must be there
        third = [-0.6, 0.5, 0.3, -1.9, -0.2, 2.2, 0.0]
        want = tip(third)
        code, names, pts = move(pose_goal(want), plan_only=False)
        need_success(code, "OMPL pose goal")
        assert wait_states(pts[-1][1], tol=0.02), "joint_states did not reach the last trajectory point"
        got = tip([current[n] for n in ARM])
        err = dist(xyz(got), xyz(want))
        print("OMPL pose goal: tip %.4f %.4f %.4f, wanted %.4f %.4f %.4f, error %.4f m" % (*xyz(got), *xyz(want), err))
        assert err < 0.01, "tip %.4f m from the goal" % err
    elif c == "around":  # a plan around a collision object differs from the plan without it; a goal inside an object is refused
        start, goal = READY, GOAL
        mid = [(a + b) / 2 for a, b in zip(start, goal)]
        centre = xyz(tip(mid))
        # a box on the middle of the straight joint-space path, that the start and the goal themselves are clear of
        b = box("blocker", centre, (0.12, 0.12, 0.12))
        free_code, _, free = move(joint_goal(goal), start=start)
        need_success(free_code, "plan without the box")
        try:
            apply_objects([b])
            assert valid(start) and valid(goal), "the box touches the start or the goal"
            assert not all(valid(p) for _, p in free), "the free plan does not touch the box: the box is not in the way"
            code, _, around = move(joint_goal(goal), start=start, retries=4)
            need_success(code, "plan around the box")
            bad = [i for i, (_, p) in enumerate(around) if not valid(p)]
            assert not bad, "the plan around the box has %d waypoints in collision" % len(bad)
            same = len(free) == len(around) and all(dist(p, q) < 1e-6 for (_, p), (_, q) in zip(free, around))
            assert not same, "the plan with the box is the plan without it"
            print("without the box: %d points, %d in collision with it; around it: %d points, none" %
                  (len(free), sum(1 for _, p in free if not valid(p)), len(around)))
            # a goal inside the object: the tip of the goal configuration is where a second box sits
            apply_objects([box("blocker", (0, 0, 0), (0, 0, 0), add=False)])
            gtip = xyz(tip(goal))
            apply_objects([box("trap", gtip, (0.2, 0.2, 0.2))])
            assert not valid(goal), "the goal is not inside the object"
            code, _, pts = move(joint_goal(goal), start=start, time_limit=5.0, attempts=1)
            print("goal inside an object: %s (%d)" % (CODES.get(code, "?"), code))
            assert code != MoveItErrorCodes.SUCCESS and not pts, "a goal inside an object was planned"
        finally:   # the stack is shared with the cases after this one: leave no object in its scene, whatever happened
            for oid in ("blocker", "trap"):
                try:
                    apply_objects([box(oid, (0, 0, 0), (0, 0, 0), add=False)])   # refused when it is not there: fine
                except AssertionError:
                    pass
    elif c == "pilz_lin":   # Pilz LIN: the tip stays on the straight line from the start pose to the goal pose
        start = READY
        p0 = tip(start)
        p1 = Pose(); p1.position.x, p1.position.y, p1.position.z = p0.position.x + 0.10, p0.position.y - 0.12, p0.position.z - 0.08
        p1.orientation = p0.orientation
        code, names, pts = move(pose_goal(p1, tol=0.001), start=start, pipeline="pilz_industrial_motion_planner", planner="LIN", scale=0.1)
        need_success(code, "Pilz LIN")
        a, b = xyz(p0), xyz(p1)
        ab = [y - x for x, y in zip(a, b)]; L = math.sqrt(sum(x * x for x in ab))
        worst = 0.0
        for _, q in pts:
            t = xyz(tip(q))
            ap_ = [x - y for x, y in zip(t, a)]
            along = sum(x * y for x, y in zip(ap_, ab)) / L
            off = math.sqrt(max(0.0, sum(x * x for x in ap_) - along * along))
            worst = max(worst, off)
        end = xyz(tip(pts[-1][1]))
        print("Pilz LIN: %d points, line length %.3f m, largest distance from the line %.6f m, end error %.6f m" % (len(pts), L, worst, dist(end, b)))
        assert worst < 0.001, "not a straight line: %.4f m off" % worst
        assert dist(end, b) < 0.002, "end %.4f m from the goal" % dist(end, b)
        # the same two poses with OMPL's PTP-like planner are not a line (it is a joint-space path): the check can tell them apart
        code2, _, pts2 = move(pose_goal(p1, tol=0.001), start=start, pipeline="pilz_industrial_motion_planner", planner="PTP", scale=0.1)
        need_success(code2, "Pilz PTP")
        worst2 = 0.0
        for _, q in pts2:
            t = xyz(tip(q)); ap_ = [x - y for x, y in zip(t, a)]
            along = sum(x * y for x, y in zip(ap_, ab)) / L
            worst2 = max(worst2, math.sqrt(max(0.0, sum(x * x for x in ap_) - along * along)))
        print("Pilz PTP between the same poses: largest distance from the line %.6f m" % worst2)
        assert worst2 > worst * 3 and worst2 > 0.002, "PTP is as straight as LIN: the straightness check cannot tell them apart"
    elif c == "chomp" or c == "stomp":
        code, names, pts = move(joint_goal(GOAL), start=READY, pipeline=c, planner="")
        need_success(code, c)
        print("%s: %d points" % (c, len(pts)))
    else:
        sys.exit("unknown case " + c)
    rclpy.shutdown()


main()
PY
mg_case() {  # mg_case <case> [seconds]: one case of mg.py against the running stack
  local case=$1 rc=0
  limit "${2:-300}" python3 "$M/mg.py" "$case" > "$M/mg_$case.log" 2>&1 || rc=$?
  # the failure comes last (the checks show the tail of what they print): the stack's log first, then the client's
  if [ $rc -ne 0 ]; then echo "-- move_group / stack log"; tail -8 "$M/stack.log"; echo "step: mg.py $case exit $rc"; fi
  tail -8 "$M/mg_$case.log"
  return $rc
}
no_move_group() { ! ros2 node list 2> /dev/null | grep -q -e '^/move_group$' -e '^/controller_manager$'; }
stack_down() {   # stops the stack that stack_up started (by the pid it recorded) and waits until it is out of the graph
  local p
  [ -f "$M/stack.pid" ] || return 0
  p=$(cat "$M/stack.pid"); rm -f "$M/stack.pid"
  kill -TERM -- "-$p" 2> /dev/null; sleep 1; kill -KILL -- "-$p" 2> /dev/null
  wait_s 30 no_move_group
}
stack_up() {   # stack_up [servo]: ros2_control + move_group (+ servo); true when move_group and the controllers are ready
  # a second move_group (or controller_manager) in the graph answers the same actions: refuse to start next to one
  wait_s 30 no_move_group || { echo "another move_group or controller_manager is still in the graph: not starting a second one"; ros2 node list 2>&1 | head; return 1; }
  spawn "$M/stack.log" ros2 launch "$M/moveit_demo.launch.py" servo:="${1:-false}"
  echo "$SPAWNED_PID" > "$M/stack.pid"   # a check runs in a subshell: the main shell's stop_spawned does not know this process group
  wait_s 120 grep -q 'You can start planning now' "$M/stack.log" || { echo "move_group did not become ready"; tail -30 "$M/stack.log"; return 1; }
  wait_s 90 bash -c "ros2 control list_controllers 2>/dev/null | grep -E '^panda_arm_controller .* active'" || { echo "panda_arm_controller not active"; ros2 control list_controllers 2>&1 | tail -5; tail -20 "$M/stack.log"; return 1; }
  return 0
}
check "move_group starts on the Panda with mock hardware (OMPL, CHOMP, Pilz, STOMP loaded) and the controllers become active" stack_up true
check "move_group executes a plan to the ready pose (the start of the cases below): /joint_states reaches it" mg_case ready
check "plan and execute with OMPL to a joint goal: the trajectory starts at ready, and /joint_states ends at the goal" mg_case joint
check "OMPL pose goal: the executed tip is at the pose of the goal" mg_case pose
check "a plan around a collision object differs from the plan without it and has no waypoint in collision; a goal inside an object is refused" mg_case around
check "Pilz LIN: the tip follows the straight line (max 1 mm off it); Pilz PTP between the same poses does not" mg_case pilz_lin
check "CHOMP plans to a joint goal" mg_case chomp
check "STOMP plans to a joint goal" mg_case stomp

# --- moveit_servo, on the same stack: a joint jog moves a joint of the running arm ------------------------------------------------------
cat > "$M/servo_jog.py" <<'PY'
import sys, time, rclpy
from rclpy.node import Node
from control_msgs.msg import JointJog
from moveit_msgs.srv import ServoCommandType
from sensor_msgs.msg import JointState
rclpy.init(); n = Node("servo_jog")
cur = {}
n.create_subscription(JointState, "/joint_states", lambda m: cur.update(zip(m.name, m.position)), 10)
cli = n.create_client(ServoCommandType, "/servo_node/switch_command_type")
assert cli.wait_for_service(timeout_sec=60), "no /servo_node/switch_command_type"
r = ServoCommandType.Request(); r.command_type = ServoCommandType.Request.JOINT_JOG
f = cli.call_async(r); rclpy.spin_until_future_complete(n, f, timeout_sec=30)
assert f.result() and f.result().success, "servo refused the command type"
end = time.time() + 20
while time.time() < end and "panda_joint1" not in cur:
    rclpy.spin_once(n, timeout_sec=0.1)
start = cur["panda_joint1"]
pub = n.create_publisher(JointJog, "/servo_node/delta_joint_cmds", 10)
end = time.time() + 30
while time.time() < end and abs(cur["panda_joint1"] - start) < 0.15:
    m = JointJog(); m.header.stamp = n.get_clock().now().to_msg(); m.joint_names = ["panda_joint1"]; m.velocities = [0.5]
    pub.publish(m); rclpy.spin_once(n, timeout_sec=0.02)
print("panda_joint1: %.3f -> %.3f" % (start, cur["panda_joint1"]))
sys.exit(0 if cur["panda_joint1"] - start >= 0.15 else 1)
PY
servo_case() {
  local rc=0
  limit 120 python3 "$M/servo_jog.py" > "$M/servo.log" 2>&1 || rc=$?
  tail -5 "$M/servo.log"
  [ $rc -eq 0 ] && { tail -3 "$M/servo.log"; return 0; }
  echo "-- stack log"; tail -8 "$M/stack.log"; echo "step: servo_jog exit $rc"; tail -8 "$M/servo.log"
  return $rc
}
check "moveit_servo: a joint jog command moves panda_joint1 of the running arm through the trajectory controller" servo_case
negative_cases() {  # the checks above can fail: a goal that cannot be reached is refused, a straight-line check on PTP-like motion is refused
  local rc=0 out
  cat > "$M/neg.py" <<'PY'
import sys
sys.argv = ["mg.py", "none"]
exec(open(__import__("os").environ["MG_PY"]).read().rsplit("\nmain()", 1)[0])
p = Pose(); p.position.x, p.position.y, p.position.z = 3.0, 0.0, 0.5; p.orientation.w = 1.0   # 3 m away: the Panda reaches 0.855 m
code, _, pts = move(pose_goal(p), start=READY, time_limit=5.0, attempts=1)
print("pose goal 3 m away:", CODES.get(code), code, len(pts), "points")
assert code != MoveItErrorCodes.SUCCESS and not pts
rclpy.shutdown()
PY
  MG_PY="$M/mg.py" limit 120 python3 "$M/neg.py" > "$M/neg.log" 2>&1 || rc=$?
  [ $rc -eq 0 ] || { tail -8 "$M/neg.log"; echo "the negative case itself failed (a pose goal 3 m away was accepted, or the script broke)"; return 1; }
  # the 'around' check must fail when the box is not in the way: run it with a scene that has nothing blocking and a changed expectation
  out=$(limit 200 python3 - "$M" 2>&1 <<'PY'
import os, sys
M = sys.argv[1]
sys.argv = ["mg.py", "none"]
exec(open(M + "/mg.py").read().rsplit("\nmain()", 1)[0])
code, _, free = move(joint_goal(GOAL), start=READY)
need_success(code, "plan")
print("a plan with no object in the scene is entirely valid:", all(valid(p) for _, p in free))
assert all(valid(p) for _, p in free)
rclpy.shutdown()
PY
  ) || { echo "$out" | tail -5; echo "the free plan is not valid without objects"; return 1; }
  echo "$out" | tail -2
  echo "a pose goal 3 m away is refused; without a box every waypoint of the free plan is valid (so the 'around' check does say something)"
}
check "the planning checks can fail: a pose goal out of reach is refused, and the free path is valid when nothing is in the way" negative_cases
stack_down

# --- moveit_py: the Python bindings import and plan ------------------------------------------------------------------------------------
cat > "$M/moveit_py_plan.py" <<'PY'
# moveit_py: MoveItPy on the Panda, a plan to a named state with OMPL, the trajectory ends at it. No controller: planning only.
import sys, time
from moveit.core.robot_state import RobotState
from moveit.planning import MoveItPy
from moveit_configs_utils import MoveItConfigsBuilder

cfg = (MoveItConfigsBuilder("moveit_resources_panda")
       .robot_description(file_path="config/panda.urdf.xacro", mappings={"ros2_control_hardware_type": "mock_components"})
       .robot_description_semantic(file_path="config/panda.srdf")
       .trajectory_execution(file_path="config/gripper_moveit_controllers.yaml")
       .planning_pipelines(pipelines=["ompl"])
       .to_moveit_configs().to_dict())
cfg["planning_scene_monitor_options"] = {"name": "planning_scene_monitor", "robot_description": "robot_description",
                                          "joint_state_topic": "/joint_states", "attach_collision_object_topic": "/moveit_cpp/planning_scene_monitor",
                                          "publish_planning_scene_topic": "/moveit_cpp/publish_planning_scene",
                                          "monitored_planning_scene_topic": "/moveit_cpp/monitored_planning_scene",
                                          "wait_for_initial_state_timeout": 10.0}
cfg["planning_pipelines"] = {"pipeline_names": ["ompl"]}
cfg["plan_request_params"] = {"planning_attempts": 3, "planning_pipeline": "ompl", "planning_time": 10.0,
                              "max_velocity_scaling_factor": 0.5, "max_acceleration_scaling_factor": 0.5}
robot = MoveItPy(node_name="moveit_py_smoke", config_dict=cfg)
arm = robot.get_planning_component("panda_arm")
model = robot.get_robot_model()
assert model.name == "panda", model.name
start = RobotState(model); start.set_to_default_values()
start.set_joint_group_positions("panda_arm", [0.0, -0.785398, 0.0, -2.356194, 0.0, 1.570796, 0.785398]); start.update()   # the all-zero pose collides
goal = RobotState(model)
goal.set_joint_group_positions("panda_arm", [0.3, -0.5, 0.2, -2.0, 0.1, 1.8, 0.5]); goal.update()
arm.set_start_state(robot_state=start)
arm.set_goal_state(robot_state=goal)
res = arm.plan()
assert res, "moveit_py: no plan (%s)" % res.error_code
traj = res.trajectory
n = traj.get_robot_trajectory_msg().joint_trajectory.points
last = list(n[-1].positions)
print("moveit_py: %d points, last %s" % (len(n), [round(x, 3) for x in last]))
want = [0.3, -0.5, 0.2, -2.0, 0.1, 1.8, 0.5]
assert all(abs(a - b) < 0.01 for a, b in zip(last, want)), last
# Leave without tearing the C++ side down in Python's finalizer: that SIGSEGVs on macOS (see the check below this one and the README).
sys.stdout.flush(); sys.stderr.flush()
import os
os._exit(0)
PY
moveit_py_case() {
  # moveit_py's planning scene monitor needs /joint_states: the demo stack (ros2_control mock hardware) runs while it plans
  wait_s 30 no_move_group || { echo "another move_group or controller_manager is still in the graph"; ros2 node list 2>&1 | head; return 1; }
  spawn "$M/py_rsp.log" ros2 launch "$M/moveit_demo.launch.py" servo:=false
  wait_s 120 grep -q 'You can start planning now' "$M/py_rsp.log" || { echo "stack did not start"; tail -20 "$M/py_rsp.log"; stop_spawned; return 1; }
  wait_s 60 bash -c "ros2 control list_controllers 2>/dev/null | grep -E '^joint_state_broadcaster .* active'" || { echo "no joint_state_broadcaster"; stop_spawned; return 1; }
  local rc=0
  limit 300 python3 "$M/moveit_py_plan.py" > "$M/moveit_py.log" 2>&1 || rc=$?
  stop_spawned
  tail -8 "$M/moveit_py.log"
  [ $rc -eq 0 ] || echo "step: moveit_py_plan exit $rc"
  return $rc
}
check "moveit_py imports (moveit.core, moveit.planning, moveit.policies), and MoveItPy plans a joint goal with OMPL on the Panda" python3 -c "
import moveit.core.robot_state, moveit.core.robot_model, moveit.core.planning_scene, moveit.core.kinematic_constraints, moveit.planning, moveit.policies, moveit.core.collision_detection
print('imported')"
check "moveit_py: MoveItPy loads the Panda, plans to a joint goal and the last point is the goal (the script leaves with os._exit)" moveit_py_case
skip "moveit_py: the interpreter exits normally after using MoveItPy" "KNOWN ISSUE: a script that ends normally gets SIGSEGV while Python finalizes the moveit modules (after all its work is done): the plugin libraries (class_loader) are unloaded before objects of theirs are destroyed. Pinning the library of the controller plugin moves the crash but does not remove it. End scripts with os._exit(0). See the README."

# --- a depth camera: mesh_filter (OpenGL in a windowless CGL context) takes the robot out of the image, the rest becomes the octomap ----------
depth_camera_case() {
  wait_s 30 no_move_group || { echo "another move_group or controller_manager is still in the graph"; ros2 node list 2>&1 | head; return 1; }
  spawn "$M/depth_stack.log" ros2 launch "$ROOT/addons/moveit/depth_camera/move_group.launch.py"
  local rc=0
  limit 300 python3 "$ROOT/addons/moveit/depth_camera/check.py" > "$M/depth_camera.log" 2>&1 || rc=$?
  stop_spawned
  if [ $rc -ne 0 ]; then echo "-- move_group log"; tail -8 "$M/depth_stack.log"; echo "step: check.py exit $rc"; fi
  tail -8 "$M/depth_camera.log"
  return $rc
}
DEPTH_CAMERA="depth camera: mesh_filter removes the arm from the image and nothing else, the octomap has the obstacle and not the arm (and has it when the arm is elsewhere)"
# a machine without any OpenGL 2.1 renderer cannot make the context (the attributes are those of the filter: legacy profile, 24-bit colour and depth, 8-bit alpha)
if limit 60 python3 -c "
import ctypes, sys
gl = ctypes.CDLL('/System/Library/Frameworks/OpenGL.framework/OpenGL')
fmt, n, ctx = ctypes.c_void_p(), ctypes.c_int(), ctypes.c_void_p()
attributes = (ctypes.c_int * 10)(99, 0x1000, 8, 24, 11, 8, 12, 24, 96, 0)
sys.exit(0 if gl.CGLChoosePixelFormat(attributes, ctypes.byref(fmt), ctypes.byref(n)) == 0 and fmt.value and gl.CGLCreateContext(fmt, None, ctypes.byref(ctx)) == 0 else 3)"; then
  check "$DEPTH_CAMERA" depth_camera_case
else
  skip "$DEPTH_CAMERA" "no OpenGL 2.1 renderer on this machine"
fi

# --- tools that open windows: off-screen ---------------------------------------------------------------------------------------------
setup_assistant_case() {
  QT_QPA_PLATFORM=offscreen spawn "$M/msa.log" ros2 run moveit_setup_assistant moveit_setup_assistant
  local pid=$SPAWNED_PID ok=1
  # it is up when the process stays alive for a few seconds with no error in its log (the GUI has no node of its own to look for)
  sleep 8
  kill -0 "$pid" 2>/dev/null && ! grep -qiE 'Could not load|failed to load|PluginlibException|Library not loaded|Symbol not found|Abort|Segmentation|terminate called' "$M/msa.log" && ok=0
  [ $ok -eq 0 ] || { echo "setup assistant did not stay up"; tail -25 "$M/msa.log"; }
  stop_spawned
  return $ok
}
check "moveit_setup_assistant starts off-screen and stays up (all its plugins load)" setup_assistant_case
# RViz needs a real window: with QT_QPA_PLATFORM=offscreen there is no NSView, and OGRE crashes a second after "OpenGl version" (on a machine
# without accelerated OpenGL, as GitHub's runners, before it). So --gui only, like the core's own rviz2 check.
rviz_case() {
  wait_s 30 no_move_group || { echo "another move_group or controller_manager is still in the graph"; ros2 node list 2>&1 | head; return 1; }
  local log="$WORK/moveit_rviz.log" ok=1
  spawn "$log" ros2 launch "$M/moveit_demo.launch.py" servo:=false rviz:=true
  # the display's own MoveGroupInterface says "Ready" once it is connected to move_group; then RViz must still run 8 s later
  wait_s 150 grep -qE '^\[rviz2-.*Ready to take commands for planning group|rviz2-[0-9]+\]: process has died' "$log" && sleep 8
  grep -q '^\[rviz2-.*Ready to take commands for planning group' "$log" && ! grep -qE 'rviz2-[0-9]+\]: process has died' "$log" && ok=0
  # (the configuration also lists the panel of rviz_visual_tools, which ros-jazzy-moveit does not bring on Ubuntu either)
  grep '^\[rviz2-' "$log" | grep -v 'rviz_visual_tools/RvizVisualToolsGui' |
    grep -qiE 'Could not load|failed to load|cannot load|Library not loaded|PluginlibException|Symbol not found|terminate called|No kinematics plugins defined' && ok=1
  [ $ok -eq 0 ] || grep 'rviz2-' "$log" | tail -30
  stop_spawned
  return $ok
}
RVIZ_DISPLAY="RViz (a window opens) loads the MotionPlanning display with the Panda's configuration, connects to move_group and stays up"
if [ "$GUI" = "--gui" ]; then check "$RVIZ_DISPLAY" rviz_case; else skip "$RVIZ_DISPLAY" "opens a window and needs accelerated OpenGL: --gui only"; fi
check "the RViz plugins of the add-on load (dlopen) and are registered: MotionPlanning, PlanningScene, RobotState, Trajectory" python3 -c "
import ctypes, os, re
from ament_index_python.resources import get_resource
content, base = get_resource('rviz_common__pluginlib__plugin', 'moveit_ros_visualization')
names = []
for rel in content.split():
    text = re.sub(r'<!--.*?-->', '', open(os.path.join(base, rel)).read(), flags=re.S)
    names += re.findall(r'<class\\s+(?:[^>]*\\s)?name=\"([^\"]+)\"', text)
    for lib in re.findall(r'<library\\s+path=\"([^\"]+)\"', text):
        ctypes.CDLL(os.path.join(base, 'lib', 'lib' + os.path.basename(lib) + '.dylib'))
print(sorted(names))
for want in ('moveit_rviz_plugin/MotionPlanning', 'moveit_rviz_plugin/PlanningScene', 'moveit_rviz_plugin/RobotState', 'moveit_rviz_plugin/Trajectory'):
    assert want in names, want
"

# --- the user's workspace: a separate colcon workspace against the unpacked prefix (a path with a space, no build tree) ---------------------
mkdir -p "$M/ws"
rm -rf "$M/ws/src"; cp -R "$SRC_USER" "$M/ws/src"
check "user workspace: colcon build of a package that uses moveit_core and MoveGroupInterface (and find_package of fcl, ompl, octomap)" bash -c \
  "cd '$M/ws' && colcon build --cmake-args -DCMAKE_BUILD_TYPE=Release > build.log 2>&1 || { grep -hE -A8 'CMake Error|error:|Failed' build.log log/latest_build/*/stdout_stderr.log | head -60; false; }"
set +u; source "$M/ws/install/setup.bash"; set -u
UW=$M/ws/install/moveit_user/lib/moveit_user
check "user workspace: moveit_core alone: URDF and SRDF of the Panda, forward kinematics, a PlanningScene with a collision object (FCL) collides" "$UW/core_only"
# find_package(ompl|fcl|octomap) of a user: in a prefix with MoveIt only, MoveIt's own; with Nav2 (its opt/ompl) or Gazebo (its opt/fcl) as well, whichever comes first on
# CMAKE_PREFIX_PATH: the same versions (checked below with the loaded libraries), so the user's build works either way
cat > "$M/find_dirs.sh" <<'SH'
#!/bin/bash
# find_dirs.sh <CMakeCache.txt> <prefix>
cache=$1 prefix=$2
grep -E '^(fcl|ompl|octomap)_DIR:' "$cache"
[ "$(grep -cE '^(fcl|ompl|octomap)_DIR:' "$cache")" -eq 3 ] || exit 1
if grep -qE 'homebrew|/usr/local' <(grep -E '^(fcl|ompl|octomap)_DIR:' "$cache"); then echo "one is from Homebrew"; exit 1; fi
for n in fcl ompl octomap; do
  d=$(sed -n "s/^${n}_DIR:[A-Z]*=//p" "$cache")
  case "$d" in *"/opt/"*) ;; *) echo "$n: $d is not in an add-on's opt/ directory"; exit 1 ;; esac
  if [ -d "$prefix/opt/$n" ]; then
    echo "$n -> $d (another add-on has opt/$n too)"
  else
    case "$d" in */opt/moveit_$n/*) echo "$n -> $d (MoveIt's own)" ;; *) echo "$n: $d is not MoveIt's own and no other add-on has an opt/$n"; exit 1 ;; esac
  fi
done
SH
check "user workspace: find_package(fcl), find_package(ompl), find_package(octomap) found an add-on's own copy (MoveIt's when no other add-on has one), none from Homebrew" bash "$M/find_dirs.sh" "$M/ws/build/moveit_user/CMakeCache.txt" "$PREFIX"
mgi_case() {
  wait_s 30 no_move_group || { echo "another move_group or controller_manager is still in the graph"; ros2 node list 2>&1 | head; return 1; }
  spawn "$M/stack.log" ros2 launch "$M/moveit_demo.launch.py" servo:=false
  wait_s 120 grep -q 'You can start planning now' "$M/stack.log" || { echo "stack did not start"; tail -20 "$M/stack.log"; stop_spawned; return 1; }
  wait_s 90 bash -c "ros2 control list_controllers 2>/dev/null | grep -E '^panda_arm_controller .* active'" || { echo "no controller"; stop_spawned; return 1; }
  wait_s 60 bash -c "ros2 control list_controllers 2>/dev/null | grep -E '^joint_state_broadcaster .* active'" || { echo "no joint_state_broadcaster"; stop_spawned; return 1; }
  local rc=0
  limit 200 "$UW/move_group_client" execute > "$M/mgi.log" 2>&1 || rc=$?
  tail -6 "$M/mgi.log"
  [ $rc -eq 0 ] || { echo "step: move_group_client exit $rc"; tail -25 "$M/stack.log"; }
  stop_spawned
  return $rc
}
check "user workspace: a MoveGroupInterface node plans to the named states 'extended' and 'ready' and executes both on the running move_group" mgi_case

# --- other add-ons in the same prefix --------------------------------------------------------------------------------------------------------
combined=""
for other in $ADDONS; do
  [ "$other" = moveit ] && continue
  combined=1
  check "with the $other add-on in the same prefix: ros2-macos-addon check passes and the two share no file" bash -c "
    ros2-macos-addon list | grep -E '^$other .* ok\$' || exit 1
    sort '$PREFIX/share/ros2_macos_addons/moveit.files' '$PREFIX/share/ros2_macos_addons/$other.files' | uniq -d | head -3 > '$M/overlap.txt'
    [ ! -s '$M/overlap.txt' ] || { echo 'files in both:'; cat '$M/overlap.txt'; exit 1; }
    echo ok"
done
if [ -n "$combined" ]; then
  cat > "$M/one_version.py" <<'PY'
# One process loads MoveIt's collision/planning libraries and one library of every other add-on that links the same third-party libraries
# (Nav2's smac planner: OMPL; Gazebo: FCL, libccd, octomap). Then every loaded copy of those libraries is listed. Several copies are what separate add-ons
# give (each add-on has its own opt/ directory), and they are fine if they are all one version and do not clash; two versions of one family are a failure.
import ctypes, glob, os, re, subprocess, sys
prefix = os.path.realpath(sys.argv[1])
fam = r"(?:libfcl|libccd|liboctomap|liboctomath|libdynamicedt3d|libompl|libosqp|libqhull_r|libqhull)"
def deps(f):
    return subprocess.run(["otool", "-L", f], capture_output=True, text=True).stdout
mine = [prefix + "/lib/" + n for n in ("libmoveit_collision_detection_fcl.dylib", "libmoveit_ompl_interface.dylib", "libmoveit_core.dylib")]
mine = [m for m in mine if os.path.exists(m)]
if not mine:
    print("MoveIt's libraries not found"); sys.exit(1)
others = []
seen = set()
users = re.compile(r"@rpath/(libfcl|libccd|liboctomap|liboctomath|libompl|libqhull_r|libqhull|libosqp)[.0-9]*\.dylib")
for m in sorted(glob.glob(prefix + "/share/ros2_macos_addons/*.files")):
    if os.path.basename(m) in ("moveit.files", "ros2_control.files"):
        continue
    for line in open(m):
        l = line.strip()
        if not re.search(r"\.(dylib|so)$", l) or "moveit" in l:
            continue
        f = prefix + "/" + l
        if os.path.islink(f) or not os.path.isfile(f):
            continue
        d = deps(f)
        names = set(x.group(1) for x in users.finditer(d)) - {os.path.basename(l).split(".")[0]}
        if not names:
            continue
        rp = subprocess.run(["otool", "-l", f], capture_output=True, text=True).stdout
        opts = tuple(sorted(set(re.sub(r"^.*?/opt/([a-z_0-9]+)/.*$", r"\1", r) for r in re.findall(r"cmd LC_RPATH\s+cmdsize \d+\s+path (\S+)", rp) if "/opt/" in r)))
        for n in names:
            if (n, opts) not in seen:   # one image for every family and every set of opt/ directories it resolves its libraries from
                seen.add((n, opts))
                if f not in others:
                    others.append(f)
print("loading:", [os.path.relpath(x, prefix) for x in mine + others])
for f in mine + others:
    ctypes.CDLL(f)
libc = ctypes.CDLL(None)
libc._dyld_image_count.restype = ctypes.c_uint32
libc._dyld_get_image_name.restype = ctypes.c_char_p
libc._dyld_get_image_name.argtypes = [ctypes.c_uint32]
loaded = []
for i in range(libc._dyld_image_count()):
    n = libc._dyld_get_image_name(i).decode()
    if re.search(r"/" + fam + r"[.0-9]*\.dylib$", n):
        loaded.append(os.path.realpath(n))
loaded = sorted(set(loaded))
fams = {}
for x in loaded:
    m = re.search(r"/(" + fam + r")((?:\.[0-9]+)*)\.dylib$", x)
    fams.setdefault(m.group(1), []).append((m.group(2).lstrip("."), os.path.relpath(x, prefix)))
bad = False
for name, copies in sorted(fams.items()):
    versions = sorted(set(v for v, _ in copies))
    print("%-18s %d loaded: %s" % (name, len(copies), ", ".join(p for _, p in copies)))
    # the file name carries the version (libompl.1.7.0.dylib, libfcl.0.7.0.dylib): the same family with two different ones is a bug
    full = set(re.sub(r"\.dylib$", "", os.path.basename(p)) for _, p in copies)
    if len(full) > 1:
        print("   MORE THAN ONE VERSION:", sorted(full)); bad = True
if not fams:
    print("no third-party library of the families was loaded: the check saw nothing"); bad = True
sys.exit(1 if bad else 0)
PY
  check "one process with MoveIt and the other add-ons' libraries (Nav2's OMPL, Gazebo's FCL ...): every third-party library family is one version (copies are listed)" python3 "$M/one_version.py" "$PREFIX"
fi
