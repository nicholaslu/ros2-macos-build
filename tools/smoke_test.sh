#!/usr/bin/env bash
# Run a packaged prefix the way a user who downloaded it would, and check it works.
#
#   tools/smoke_test.sh <prefix> <python venv> [--variant ros-base] [--gui] [--overlay] [--addon <name>]...
#
# The tests run under sandbox-exec with reads denied for Homebrew (except the
# Python the venv was made from and the formulae it links), the build tree, and
# the directories in SMOKE_DENY (colon-separated: another ROS install on this
# machine, its venv), and with DYLD_LIBRARY_PATH unset:
# whatever the prefix still needed from those places fails to load here.
# --variant ros-base: the prefix is the ros-base archive; only the checks that apply to it run (no
# Qt, rqt, OpenCV, RViz, desktop packages; the overlay has no OpenCV and no RViz package), and the
# venv is made from requirements-ros-base.txt (and requirements-build.txt for --overlay).
# --gui also starts rviz2 for a few seconds (opens a window).
# --overlay also builds tools/overlay (messages, C++ and Python nodes, OpenCV,
# an RViz plugin) on top of the prefix and runs it, as a user's workspace would;
# the venv then needs the build tools too (requirements-build.txt).
# --addon <name> also runs addons/<name>/smoke.sh after the core's checks, in the same
# sandbox and with the same helpers (check, limit, wait_for, ...); the add-on's archive
# must already be unpacked into the prefix, and the venv needs what the archive's
# share/ros2_macos_addons/<name>.requirements.txt lists.
# --addon-only skips the core's own checks, for working on an add-on's (CI never uses it).
set -uo pipefail

PREFIX="$(cd "$1" && pwd -P)"
VENV="$(cd "$2" && pwd -P)"
GUI="" OVERLAY="" ADDONS="" ADDON_ONLY="" VARIANT=desktop
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
args=("${@:3}")
i=0
while [[ $i -lt ${#args[@]} ]]; do
  arg=${args[$i]}
  case $arg in
    --gui) GUI=--gui ;;
    --addon-only) ADDON_ONLY=1 ;;
    --variant)
      i=$((i + 1))
      case "${args[$i]:-}" in desktop|ros-base) VARIANT=${args[$i]} ;; *) echo "--variant: desktop or ros-base" >&2; exit 2 ;; esac ;;
    --overlay) OVERLAY="$(cd "$(dirname "${BASH_SOURCE[0]}")/overlay" && pwd -P)" ;;
    --addon)
      i=$((i + 1))
      [[ -f "$ROOT/addons/${args[$i]:-}/smoke.sh" ]] || { echo "no addons/${args[$i]:-}/smoke.sh" >&2; exit 2; }
      ADDONS+="${args[$i]} " ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
  i=$((i + 1))
done
[[ "$VARIANT" == desktop || -z "$GUI" ]] || { echo "--gui needs the desktop variant (ros-base has no RViz)" >&2; exit 2; }
BREW="${HOMEBREW_PREFIX:-/opt/homebrew}"

# The interpreter behind the venv, and the Homebrew formulae it links.
PY_REAL="$(cd "$(dirname "$(readlink -f "$VENV/bin/python3")")/.." && pwd -P)"
PY_FORMULA="$(sed -n 's|^home = .*/opt/\([^/]*\)/.*|\1|p;s|^home = .*/Cellar/\([^/]*\)/.*|\1|p' "$VENV/pyvenv.cfg" | head -1)"

allow=""
if [[ "$PY_REAL" == "$BREW"/* && -n "$PY_FORMULA" ]]; then
  # brew is often not on PATH in non-login shells (ssh host cmd)
  BREW_CMD="$(command -v brew || echo "$BREW/bin/brew")"
  deps="$("$BREW_CMD" deps "$PY_FORMULA")" || { echo "cannot list deps of $PY_FORMULA" >&2; exit 2; }
  for f in "$PY_FORMULA" $deps; do
    allow+="(subpath \"$BREW/Cellar/$f\") (subpath \"$BREW/opt/$f\") "
  done
fi

# Other places on this machine the prefix must not lean on (another ROS install, a source build,
# its venv): SMOKE_DENY, colon-separated. Unreadable during the tests, like Homebrew.
deny_extra=""
IFS=: read -r -a _deny <<< "${SMOKE_DENY:-}"
for d in ${_deny[@]+"${_deny[@]}"}; do [[ -n "$d" ]] && deny_extra+="(subpath \"$(cd "$d" 2>/dev/null && pwd -P || echo "$d")\") "; done
PROFILE="$(mktemp -t ros2-smoke).sb"
cat > "$PROFILE" <<EOF
(version 1)
(allow default)
(deny file-read* (subpath "$BREW") (subpath "$ROOT/ws") (subpath "$ROOT/.venv") (subpath "$ROOT/.deps") (subpath "$ROOT/.addon-scratch")
                 (regex #"^$ROOT/ws-addon-") $deny_extra)
(allow file-read* $allow)
(allow file-read-metadata (literal "$BREW") (literal "$BREW/opt") (literal "$BREW/Cellar"))
EOF

RUNNER="$(mktemp -t ros2-smoke).sh"
cat > "$RUNNER" <<'EOS'
set -uo pipefail
# colcon/ament setup scripts read unset variables; users do not run them under -u.
set +u
source "$VENV/bin/activate"
source "$PREFIX/setup.bash"
set -u
unset DYLD_LIBRARY_PATH DYLD_FALLBACK_LIBRARY_PATH
# Nodes left over from an earlier run share the graph and skew discovery.
if pgrep -f "$PREFIX/" >/dev/null; then
  echo "processes from $PREFIX are still running; stop them first:" >&2
  pgrep -fl "$PREFIX/" >&2
  exit 2
fi
# "ros2 run" does not pass signals on to the node it starts, so kill()ing it or
# its alarm leaves the node running: stop everything started from the prefix.
cleanup() { pkill -f "$PREFIX/"; pkill -f "$WORK/"; sleep 1; pkill -9 -f "$PREFIX/"; pkill -9 -f "$WORK/"; }
trap cleanup EXIT
# A ROS 2 graph on this machine in the same domain (another build's smoke test, a running
# robot) shares discovery with this one, and Fast DDS' shared-memory transport can then
# fail between different versions: pick a domain whose discovery port nobody is bound to.
for _ in $(seq 50); do
  ROS_DOMAIN_ID=$((RANDOM % 100 + 1))
  netstat -an -p udp 2>/dev/null | grep -q -E "\.$((7400 + 250 * ROS_DOMAIN_ID))[[:space:]]" || break
done
export ROS_DOMAIN_ID ROS_LOG_DIR="$WORK/log" HOME="$WORK"
cd "$WORK"
# GNU timeout lives in Homebrew, which is denied here, and perl's `alarm` + `exec` only
# kills the process it exec'ed: `ros2 run` leaves the node it started running, which keeps
# the pipe or $(...) of the check open, so a check that should fail hangs instead. limit.pl
# runs the command in its own process group and, on timeout (exit status 124) or when the
# command is done, kills the whole group (TERM, then KILL: rclpy swallows SIGTERM). SIGINT
# and SIGTERM sent to limit.pl are passed on to the group (a recorder needs the SIGINT).
cat > "$WORK/limit.pl" <<'PL'
my $t = shift @ARGV;
my $pid = fork();
die "fork: $!" unless defined $pid;
if (!$pid) { setpgrp(0, 0); $SIG{INT} = 'DEFAULT'; $SIG{TERM} = 'DEFAULT'; exec @ARGV or exit 127; }
my $timeout = 0;
$SIG{ALRM} = sub { $timeout = 1; kill 'TERM', -$pid; select(undef, undef, undef, 1.0); kill 'KILL', -$pid; };
$SIG{INT} = sub { kill 'INT', -$pid };
$SIG{TERM} = sub { kill 'KILL', -$pid; exit 143 };
alarm $t;
my $r;
do { $r = waitpid($pid, 0) } while ($r == -1 && $!{EINTR});
my $st = $?;
alarm 0;
kill 'KILL', -$pid;   # what the command left behind in its group
exit 124 if $timeout;
exit(($st & 127) ? 128 + ($st & 127) : $st >> 8);
PL
limit() { local s=$1; shift; perl "$WORK/limit.pl" "$s" "$@"; }
pass=0 fail=0 skipped=0
check() {  # check <name> <command...>   (an external command is stopped after $CHECK_LIMIT s)
  local name=$1; shift
  if [ "$(type -t "$1")" = file ]; then set -- limit "${CHECK_LIMIT:-600}" "$@"; fi
  if out=$("$@" 2>&1); then echo "PASS  $name"; pass=$((pass+1))
  else echo "FAIL  $name"; echo "$out" | tail -15 | sed 's/^/      /'; fail=$((fail+1)); fi
}

skip() {  # skip <name> <reason>: a check that cannot run on this machine; it says so and is counted, never a PASS
  echo "SKIP  $1: $2"; skipped=$((skipped+1))
}

# wait_for <seconds> <command...>: poll until the command succeeds (no fixed sleeps).
wait_for() { local n=$(( $1 * 2 )); shift; for _ in $(seq "$n"); do "$@" >/dev/null 2>&1 && return 0; sleep 0.5; done; return 1; }
has_node() { ros2 node list 2>/dev/null | grep -qx "$1"; }
# `ros2 component load` accepts a container only when its services are discovered too, which can be a moment after its node name.
has_container() { ros2 component list 2>/dev/null | grep -qx "$1"; }
# wait_s <seconds> <command...>: poll until the command succeeds or the time is up. wait_for counts rounds, not seconds, and one
# round of a command that takes seconds itself (gz topic, ros2 topic echo) is much longer than its 0.5 s sleep.
wait_s() { local end=$((SECONDS + $1)); shift; while [ $SECONDS -lt $end ]; do "$@" > /dev/null 2>&1 && return 0; sleep 0.5; done; return 1; }
# Everything an add-on's checks start in the background runs in a process group of its own (setsid), recorded here: a launcher
# (`gz`, `ros2 launch`) starts processes that rename themselves and outlive it, and a name pattern would also match the user's
# own. stop_spawned stops exactly these groups, by pid, and nothing else.
SPAWNED=()
# spawn <log> <command...>: starts the command in the background in its own group; its pid (= the group's) is in $SPAWNED_PID.
spawn() {
  local log=$1; shift
  perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV or die "exec $ARGV[0]: $!\n"' "$@" > "$log" 2>&1 &
  SPAWNED_PID=$!; SPAWNED+=("$SPAWNED_PID")
}
stop_spawned() {
  local p
  for p in ${SPAWNED[@]+"${SPAWNED[@]}"}; do kill -TERM -- "-$p" 2> /dev/null; done
  sleep 1
  for p in ${SPAWNED[@]+"${SPAWNED[@]}"}; do kill -KILL -- "-$p" 2> /dev/null; wait "$p" 2> /dev/null; done
  SPAWNED=()
  return 0
}
# A node that must come up and stay up: it appears in the graph, and the process is alive.
node_stays_up() {  # node_stays_up <node name> <ros2 run args...>
  local node=$1 pid ok=1; shift
  ros2 run "$@" > "node_${node//\//_}.log" 2>&1 & pid=$!
  wait_for 40 has_node "$node" && sleep 1 && kill -0 $pid 2>/dev/null && ok=0
  [ $ok -eq 0 ] || tail -5 "node_${node//\//_}.log"
  pkill -f "$PREFIX/.*${2##*/}"; kill $pid 2>/dev/null; wait $pid 2>/dev/null
  return $ok
}
if [ -z "$ADDON_ONLY" ]; then   # --addon-only skips the core's checks (developing an add-on's)
# Read something that exists on every Homebrew install; qt@5 may simply be absent.
# (No -e test first: inside the sandbox the file is invisible either way.)
check "no Homebrew/build paths readable" bash -c "! head -c1 $BREW/bin/brew >/dev/null 2>&1"
check "rclpy node" python3 -c "import rclpy; rclpy.init(); n=rclpy.create_node('smoke'); print(n.get_name()); rclpy.shutdown()"
if [ "$VARIANT" = ros-base ]; then
  check "ros2 pkg list" bash -c "test \$(ros2 pkg list | wc -l) -gt 100"
else
  check "ros2 pkg list" bash -c "test \$(ros2 pkg list | wc -l) -gt 200"
fi
# Licence texts (tools/package.py): THIRD_PARTY_LICENSES.md lists every third-party library with the
# directory of its texts, and each directory has files; Qt's LGPL text and PySide2's are among them.
check "licence texts of the third-party libraries (THIRD_PARTY_LICENSES.md)" python3 -c '
import os, re
p = os.environ["PREFIX"]
text = open(p + "/THIRD_PARTY_LICENSES.md").read().split("\n## ")[0]
rows = re.findall(r"^\| (\S+) \| .* \| `([^`]+)` \(\d+ files\) \|$", text, re.M)
names = [n for n, _ in rows]
if os.environ["VARIANT"] == "ros-base":
    assert {"openssl"} <= set(names), names
    assert not {"qt5", "pyside2", "opencv"} & set(names), names
else:
    assert {"qt5", "pyside2", "opencv", "openssl", "boost"} <= set(names), names
for name, path in rows:
    files = [f for _, _, fs in os.walk(os.path.join(p, path)) for f in fs if f != "INFO"]
    assert files, "no licence texts for " + name
if os.environ["VARIANT"] == "desktop":
    q = [f for _, _, fs in os.walk(p + "/opt/qt5/share/licenses") for f in fs]
    assert any("LGPL3" in f for f in q), q
print(len(rows), "libraries with licence texts")
'
# Users source the prefix from zsh (macOS's default shell) as often as from bash: either must
# be silent (an environment hook's glob that matches nothing is an error in zsh, for example).
check "setup.zsh and setup.bash source without messages" bash -c \
  "out=\$( { /bin/zsh -c 'source \"\$PREFIX/setup.zsh\"'; /bin/bash -c 'source \"\$PREFIX/setup.bash\"'; } 2>&1 ); [ -z \"\$out\" ] || { echo \"\$out\"; false; }"
# The libraries the prefix ships in opt/ (OpenSSL, Boost, OpenCV, ...) are found through
# rpaths. On DYLD_LIBRARY_PATH they would replace same-named libraries of every program started
# from the shell that sourced the prefix: Homebrew's Python then fails to `import ssl`.
check "setup.bash puts no opt/ directory on DYLD_LIBRARY_PATH" bash -c \
  "d=\$(/bin/bash -c 'source \"\$PREFIX/setup.bash\"; printf %s \"\$DYLD_LIBRARY_PATH\"'); case \":\$d:\" in *\":\$PREFIX/opt/\"*) echo \"\$d\" | tr : '\\n' | grep /opt/; false;; esac"
check "Python's ssl module loads with the prefix sourced" bash -c \
  "source \"\$PREFIX/setup.bash\"; python3 -c 'import ssl; print(ssl.OPENSSL_VERSION)'"

if [ "$VARIANT" = ros-base ]; then
  # ros-base has no demo_nodes_*: ros2 topic pub is the talker (Python), static_transform_publisher a C++ one.
  ros2 topic pub -r 1 /chatter std_msgs/msg/String "{data: hello}" > talker.log 2>&1 & tp=$!
  check "Python publisher -> topic echo (rclpy, std_msgs)" limit 30 ros2 topic echo --once /chatter std_msgs/msg/String
  cpp_to_python() {   # a C++ node (tf2_ros) publishes, rclpy receives (/tf_static is transient local)
    ros2 run tf2_ros static_transform_publisher --frame-id a --child-frame-id b > static_tf.log 2>&1 &
    local out ok=1
    out=$(limit 40 ros2 topic echo --once --qos-durability transient_local --qos-reliability reliable /tf_static tf2_msgs/msg/TFMessage) \
      && echo "$out" | grep -q "child_frame_id: b" && ok=0
    [ $ok -eq 0 ] || { echo "$out" | tail -5; tail -5 static_tf.log; }
    pkill -f "$PREFIX/.*static_transform_publisher"
    return $ok
  }
  check "C++ node (tf2_ros static_transform_publisher) -> Python subscriber" cpp_to_python
else
ros2 run demo_nodes_cpp talker > talker.log 2>&1 & tp=$!
check "C++ talker -> topic echo" limit 20 ros2 topic echo --once /chatter std_msgs/msg/String
check "C++ talker -> Python listener" bash -c "perl $WORK/limit.pl 12 ros2 run demo_nodes_py listener > listener.log 2>&1; grep -q 'I heard' listener.log"
fi
# Stop the recorder with SIGINT like Ctrl-C: metadata.yaml is written on shutdown.
# A background job of a non-interactive shell starts with SIGINT ignored, and
# Python keeps it ignored, so perl restores the default before exec. alarm is a
# last resort so a recorder that ignores SIGINT fails the check, not the run.
# Count from the subscription: startup is slow on a cold cache, and "Recording..."
# can be printed before discovery has found the topic. talker is 1 Hz.
check "rosbag2 record + info" bash -c "perl $WORK/limit.pl 60 ros2 bag record -o bag /chatter >bag.log 2>&1 & r=\$!; for i in \$(seq 40); do grep -q 'Subscribed to topic' bag.log && break; sleep 1; done; sleep 4; kill -INT \$r; wait \$r; ros2 bag info bag | grep -E 'Messages: +[1-9]'"
kill $tp 2>/dev/null; wait $tp 2>/dev/null

check "tf2 static transform" bash -c "perl $WORK/limit.pl 4 ros2 run tf2_ros static_transform_publisher --frame-id a --child-frame-id b >/dev/null 2>&1; true"
# The rest of the desktop's checks need packages the ros-base archive does not have.
if [ "$VARIANT" = ros-base ]; then
  ros_cli() {   # the ros2 CLI against a running C++ node (tf2_ros): pkg, interface, node, topic, param, service
    local ifaces out ok=1
    ros2 pkg prefix rclcpp >/dev/null && ros2 interface show std_msgs/msg/String >/dev/null || return 1
    ifaces=$(ros2 interface list) && echo "$ifaces" | grep -q sensor_msgs/msg/Image || { echo "ros2 interface list: no sensor_msgs/msg/Image"; return 1; }
    out=$(ros2 pkg executables tf2_ros) && echo "$out" | grep -q static_transform_publisher || { echo "$out"; return 1; }
    ros2 run tf2_ros static_transform_publisher --frame-id a --child-frame-id b > cli_node.log 2>&1 &
    # Each query waits: on a slow runner discovery of the node's topic and services can lag
    # behind the node itself. A failure names the query.
    local step="node list"
    wait_for 40 bash -c "ros2 node list 2>/dev/null | grep '^/static_transform_publisher' >/dev/null" \
      && node=$(ros2 node list | grep '^/static_transform_publisher' | head -1) \
      && step="param get $node frame_id" \
      && wait_for 20 bash -c "ros2 param get '$node' frame_id 2>/dev/null | grep 'String value is: a' >/dev/null" \
      && step="topic list has /tf_static" \
      && wait_for 20 bash -c "ros2 topic list 2>/dev/null | grep -x /tf_static >/dev/null" \
      && step="topic info /tf_static: 1 publisher" \
      && wait_for 20 bash -c "ros2 topic info /tf_static 2>/dev/null | grep 'Publisher count: 1' >/dev/null" \
      && step="service list has $node/get_parameters" \
      && wait_for 20 bash -c "ros2 service list 2>/dev/null | grep '$node/get_parameters' >/dev/null" && ok=0
    [ $ok -eq 0 ] || { echo "failed at: $step"; tail -5 cli_node.log; }
    pkill -f "$PREFIX/.*static_transform_publisher"
    return $ok
  }
  check "ros2 CLI (pkg, interface, node, topic, param, service)" ros_cli
  launch_files() {   # ros2 launch runs a Python, an XML and a YAML launch file
    mkdir -p launch && cd launch || return 1
    printf 'from launch import LaunchDescription\nfrom launch_ros.actions import Node\ndef generate_launch_description():\n    return LaunchDescription([Node(package="rclcpp_components", executable="component_container")])\n' > t.launch.py
    printf '<launch><node pkg="rclcpp_components" exec="component_container"/></launch>\n' > t.launch.xml
    printf 'launch:\n  - node: {pkg: rclcpp_components, exec: component_container}\n' > t.launch.yaml
    local f bad=0
    for f in t.launch.py t.launch.xml t.launch.yaml; do
      perl "$WORK/limit.pl" 10 ros2 launch "./$f" > "../launch_$f.log" 2>&1
      grep -q 'process started' "../launch_$f.log" || { echo "$f:"; tail -5 "../launch_$f.log"; bad=1; }
      pkill -f "$PREFIX/.*component_container"
    done
    cd .. ; return $bad
  }
  check "ros2 launch (Python, XML, YAML)" launch_files
  check "kdl_parser, urdf and robot_state_publisher are there" bash -c \
    "ros2 pkg prefix kdl_parser >/dev/null && ros2 pkg prefix urdf >/dev/null && ros2 pkg executables robot_state_publisher | grep -q robot_state_publisher"
else
check "rqt plugins (PySide2, C++ plugins)" bash -c "QT_QPA_PLATFORM=offscreen perl $WORK/limit.pl 60 rqt --force-discover --list-plugins > rqt.log 2>&1; grep -q rqt_image_view/ImageView rqt.log && grep -q rqt_plot rqt.log"
# Listing a plugin does not load it. Load the C++ one and Python ones that have broken on
# PySide2 before, give each a few seconds to run its first refresh (rqt_topic's sort only
# failed then), and fail on any traceback or plugin load error in the log.
rqt_load() {
  local p log pid tp bad=0
  perl "$WORK/limit.pl" 600 ros2 run demo_nodes_cpp talker > rqt_talker.log 2>&1 & tp=$!
  for p in rqt_image_view/ImageView rqt_topic.topic.Topic rqt_bag.bag.Bag rqt_plot.plot.Plot \
           rqt_graph.ros_graph.RosGraph rqt_console.console.Console; do
    log="rqt_load_${p//[\/.]/_}.log"
    QT_QPA_PLATFORM=offscreen rqt --standalone "$p" > "$log" 2>&1 & pid=$!
    for _ in $(seq 120); do grep -q '_load_plugin(.*) successful' "$log" && break; sleep 0.5; done
    sleep 3
    # rclpy handles SIGTERM and SIGINT by shutting down its context only; the Qt event loop
    # keeps running, so rqt would not exit. The log is complete by now.
    kill -KILL $pid 2>/dev/null; wait $pid 2>/dev/null
    if ! grep -q '_load_plugin(.*) successful' "$log" || grep -q -E 'Traceback|Error|failed to load|could not load' "$log"; then
      echo "== $p"; grep -E -A4 'Traceback|Error|failed to load|could not load' "$log" | head -20; bad=1
    fi
  done
  kill $tp 2>/dev/null; wait $tp 2>/dev/null
  return $bad
}
check "rqt plugins load and run (C++ image_view, topic, bag, plot, graph, console)" rqt_load
# The theme setup is qt_gui's own (Main._set_theme_if_necessary, which finds the themes
# in <prefix>/opt/icons), not a copy of it; HOME is $WORK here, so nothing else can
# provide the icons. Without the fallback the zoom-original and object-rotate-* names
# (Tango lacks them) are null: rqt_image_view shows empty buttons.
check "rqt icons resolve (qt_gui theme setup)" bash -c "QT_QPA_PLATFORM=offscreen python3 -c \"
import sys
from python_qt_binding.QtWidgets import QApplication
from python_qt_binding.QtGui import QIcon
app = QApplication(sys.argv)
from qt_gui.main import Main
Main('')._set_theme_if_necessary()
names = ['zoom-original', 'zoom-in', 'zoom-out', 'object-rotate-left', 'object-rotate-right',
         'view-refresh', 'document-save-as']
missing = [n for n in names if QIcon.fromTheme(n).isNull()]
print('theme', QIcon.themeName(), 'fallback', QIcon.fallbackThemeName(), 'missing', missing)
sys.exit(1 if missing else 0)
\""
check "PyKDL (built for this Python)" python3 -c "import PyKDL; print(PyKDL.Vector(1,2,3).Norm())"
check "cv_bridge (Python fallback)" python3 -c "from cv_bridge import CvBridge; import numpy as np; m=CvBridge().cv2_to_imgmsg(np.zeros((4,4,3),np.uint8),'bgr8'); print(m.encoding)"

# --- desktop packages: each check runs the package, not just finds it -----------------
cat > t.xacro <<'XML'
<?xml version="1.0"?>
<robot xmlns:xacro="http://www.ros.org/wiki/xacro" name="smoke">
  <xacro:property name="w" value="0.5"/>
  <xacro:macro name="box_link" params="name size">
    <link name="${name}"><visual><geometry><box size="${size}"/></geometry></visual></link>
  </xacro:macro>
  <xacro:box_link name="base" size="${w * 2} 1 1"/>
</robot>
XML
check "xacro expands properties and macros" bash -c "xacro t.xacro | grep -q 'size=\"1.0 1 1\"'"
check "image_transport has raw, compressed, compressedDepth, theora, zstd" bash -c \
  "t=\$(ros2 run image_transport list_transports); for n in raw compressed compressedDepth theora zstd; do echo \"\$t\" | grep -q \"image_transport/\$n\" || { echo \"\$t\"; exit 1; }; done"
load_rectify() {
  ros2 run rclcpp_components component_container > container.log 2>&1 & local ok=1
  wait_for 40 has_container /ComponentManager \
    && ros2 component load /ComponentManager image_proc image_proc::RectifyNode | grep -q 'Loaded component' && ok=0
  [ $ok -eq 0 ] || tail -5 container.log
  pkill -f "$PREFIX/.*component_container"
  return $ok
}
check "image_proc::RectifyNode loads in a component container" load_rectify
check "joy_node starts without a joystick and stays up" node_stays_up /joy_node joy joy_node
check "depthimage_to_laserscan node starts" node_stays_up /depthimage_to_laserscan depthimage_to_laserscan depthimage_to_laserscan_node
check "teleop_twist_keyboard imports" python3 -c "import teleop_twist_keyboard"
check "teleop_twist_joy node starts" node_stays_up /teleop_twist_joy_node teleop_twist_joy teleop_node
check "vision_msgs, diagnostic_updater, angles, filters, camera_calibration import" python3 -c \
  "from vision_msgs.msg import Detection2D; import diagnostic_updater, angles, camera_calibration; print(angles.shortest_angular_distance(0.1, 3.0))"
# scan_to_scan_filter_chain exits at once if it cannot load the filter plugin it is given.
cat > laser_chain.yaml <<'YAML'
scan_to_scan_filter_chain:
  ros__parameters:
    filter1:
      name: range
      type: laser_filters/LaserScanRangeFilter
      params: {lower_threshold: 0.1, upper_threshold: 10.0}
YAML
check "laser_filters loads a filter chain" node_stays_up /scan_to_scan_filter_chain laser_filters scan_to_scan_filter_chain --ros-args --params-file laser_chain.yaml
# image_publisher publishes through image_transport; each transport's encoder only runs
# while somebody subscribes, so a message on its topic means the codec (JPEG, zlib, libtheora)
# ran. The Theora decoder must be listening before the encoder starts: it needs the stream headers.
image_transport_codecs() {
  local ok=0 pid rep
  python3 -c "
import cv2, numpy as np
img = np.zeros((48, 64, 3), np.uint8); img[:, :, 1] = np.arange(64) * 4; img[:, :, 2] = np.arange(48)[:, None] * 5
cv2.imwrite('cam.png', img)" || return 1
  ros2 run image_publisher image_publisher_node cam.png --ros-args -r image_raw:=/cam/image_raw > cam_pub.log 2>&1 & pid=$!
  ros2 run image_transport republish --ros-args -p in_transport:=theora -p out_transport:=raw \
    -r in/theora:=/cam/image_raw/theora -r out:=/cam_dec > cam_dec.log 2>&1 & rep=$!
  limit 60 ros2 topic echo --once --no-arr /cam_dec sensor_msgs/msg/Image | grep -q 'width: 64' \
    || { echo "theora: no decoded image"; tail -3 cam_dec.log; ok=1; }
  limit 60 ros2 topic echo --once --no-arr /cam/image_raw/compressed sensor_msgs/msg/CompressedImage | grep -q 'format: bgr8; jpeg' \
    || { echo "compressed: no JPEG"; ok=1; }
  limit 60 ros2 topic echo --once --no-arr /cam/image_raw/zstd sensor_msgs/msg/CompressedImage | grep -q 'format: zstd' \
    || { echo "zstd: no message"; ok=1; }
  kill $pid $rep 2>/dev/null; pkill -f "$PREFIX/.*image_publisher_node"; pkill -f "$PREFIX/.*republish"
  return $ok
}
check "image_publisher -> compressed, zstd and theora (encode + decode)" image_transport_codecs
if [ "$GUI" = "--gui" ]; then
  check "rviz2 starts and renders" bash -c "perl $WORK/limit.pl 15 rviz2 > rviz.log 2>&1; { grep -q 'OpenGl version' rviz.log && ! grep -qiE 'segmentation|abort|Library not loaded' rviz.log; } || { tail -40 rviz.log; false; }"
fi
fi
if [ -n "$OVERLAY" ]; then
  mkdir -p overlay && cp -R "$OVERLAY" overlay/src
  overlay_what="msgs, C++, Python, OpenCV, RViz plugin"
  # ros-base has no OpenCV and no RViz: the overlay is the messages, a C++ node and a Python node.
  [ "$VARIANT" = ros-base ] && { rm -rf overlay/src/smoke_cv overlay/src/smoke_rviz; overlay_what="msgs, C++, Python"; }
  check "overlay: colcon build ($overlay_what)" bash -c \
    "cd overlay && colcon build --cmake-args -DCMAKE_BUILD_TYPE=Release > build.log 2>&1 || { grep -hE -A6 'CMake Error|error:|Failed' build.log log/latest_build/*/stdout_stderr.log | head -60; false; }"
  set +u; source overlay/install/setup.bash; set -u
  ros2 run smoke_cpp probe_pub > probe_pub.log 2>&1 & pp=$!
  check "overlay: C++ node -> Python node (custom message)" bash -c \
    "perl $WORK/limit.pl 20 ros2 run smoke_py probe_sub | grep 'probe overlay 1.5 \[1.0, 2.0, 3.0\]' || { cat probe_pub.log; false; }"
  kill $pp 2>/dev/null; wait $pp 2>/dev/null
  if [ "$VARIANT" = desktop ]; then
  check "overlay: cv_bridge + OpenCV (C++)" bash -c "perl $WORK/limit.pl 20 ros2 run smoke_cv cv_check | grep 'cv_check 64x48 mono8'"
  # The overlay is an isolated install (install/<package>/lib). Load the library by its
  # full path: a bare name would be found through DYLD_LIBRARY_PATH, which the overlay's
  # setup.bash sets but which users' processes lose (SIP), and which would hide missing rpaths.
  check "overlay: RViz panel plugin loads" python3 -c "import ctypes, glob, os; [lib] = glob.glob('overlay/install/*/lib/libsmoke_rviz.dylib'); ctypes.CDLL(os.path.abspath(lib))"
  fi
fi
fi
# --- add-ons: addons/<name>/smoke.sh, sourced here so it shares the helpers above ----------
for addon in $ADDONS; do
  echo "--- add-on $addon"
  source "$ROOT/addons/$addon/smoke.sh"
done
echo "passed $pass, failed $fail, skipped $skipped"
[ "$fail" -eq 0 ]
EOS

WORK="$(mktemp -d -t ros2-smoke-work)"
echo "prefix: $PREFIX"
echo "python: $VENV -> $PY_REAL"
env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin TERM="${TERM:-dumb}" USER="$USER" TMPDIR="$TMPDIR" \
    PREFIX="$PREFIX" VENV="$VENV" WORK="$WORK" VARIANT="$VARIANT" BREW="$BREW" GUI="$GUI" OVERLAY="$OVERLAY" ADDONS="$ADDONS" ADDON_ONLY="$ADDON_ONLY" ROOT="$ROOT" \
    sandbox-exec -f "$PROFILE" /bin/bash "$RUNNER"
status=$?
echo "work dir: $WORK"
# CI keeps the checks' logs (rviz.log, the rqt logs, ROS's own) when SMOKE_LOG_DIR is set.
if [ -n "${SMOKE_LOG_DIR:-}" ]; then
  mkdir -p "$SMOKE_LOG_DIR" && cp "$WORK"/*.log "$SMOKE_LOG_DIR"/ 2>/dev/null
  cp -R "$WORK/log" "$SMOKE_LOG_DIR/ros-log" 2>/dev/null
fi
exit $status
