# shellcheck shell=bash
# The Gazebo add-on's checks. tools/smoke_test.sh sources this inside its sandbox, after the
# core's own checks, with the helpers defined there: check, skip, limit, wait_for, has_node,
# $WORK, $PREFIX, $GUI. Every check runs something; waits are polls for a condition with a
# timeout (the runner has 3 cores), never fixed sleeps; a check that fails says which step
# failed and shows the tail of the log it read. As in the core's checks, DYLD_* is gone here:
# a library only found through it is a broken rpath.

G=$WORK/gazebo; mkdir -p "$G"
PREFIX_Q="$PREFIX"

# --- the add-on is installed the way `ros2-macos-addon` says, and is this core's -----------
check "ros2-macos-addon: gazebo listed, matches this core, manifest complete" bash -c \
  "ros2-macos-addon list | grep -E '^gazebo .* ok\$' && ros2-macos-addon check"
check "add-on files are in the core's prefix (gz_sim_vendor, ros_gz_sim, ros_gz_bridge, sdformat_urdf ...)" bash -c \
  "for p in gz_sim_vendor gz_tools_vendor gz_ogre_next_vendor ros_gz_sim ros_gz_bridge ros_gz_image ros_gz_interfaces sdformat_urdf; do \
     d=\$(ros2 pkg prefix \$p 2>/dev/null || true); [ \"\$d\" = '$PREFIX' ] || { echo \"\$p: '\$d'\"; exit 1; }; done"
check "third-party libraries came with the add-on (opt/): protobuf, zeromq, glib, gts, freeimage, ffmpeg, gdal, proj, ode, fcl" bash -c \
  "for d in protobuf/lib/libprotobuf gz_zeromq/lib/libzmq glib/lib/libglib-2.0 gts/lib/libgts freeimage/lib/libfreeimage ffmpeg/lib/libavcodec gdal/lib/libgdal proj/lib/libproj ode/lib/libode fcl/lib/libfcl; do \
     ls '$PREFIX'/opt/\$d*.dylib > /dev/null || { echo missing \$d; exit 1; }; done"
check "Qt Quick and Qt Charts came with the add-on, as new files under opt/qt5 (QtQuick, QtQml, Controls 2, Location, QtCharts)" bash -c "
  m='$PREFIX/share/ros2_macos_addons/gazebo.files'
  for f in QtQml QtQuick QtQuickControls2 QtPositioning QtLocation; do grep -q \"^opt/qt5/lib/\$f.framework/\" \"\$m\" || { echo \"no \$f.framework in the manifest\"; exit 1; }; done
  grep -q '^opt/qt5/qml/QtQuick/Controls.2/' \"\$m\" || { echo 'no QML module QtQuick.Controls 2'; exit 1; }
  grep -q \"^opt/qt5/lib/QtCharts.framework/\" \"\$m\" && grep -q '^opt/qt5/qml/QtCharts/' \"\$m\" || { echo 'no Qt Charts (framework and QML module) in the manifest'; exit 1; }
  # new files only: not one path of opt/qt5 outside the manifest differs from the core's (the packager hashes them; here: the core's own libraries are still there)
  for f in QtCore QtGui QtWidgets; do test -e '$PREFIX/opt/qt5/lib/'\$f.framework/\$f || { echo \"core's \$f is gone\"; exit 1; }; done"
check "every opt/<name> of the add-on ships its licence texts (share/licenses/<name>/), and Qt Quick's and Qt Charts' are in opt/qt5/share/licenses/qtquick and qtcharts" bash -c "
  m='$PREFIX/share/ros2_macos_addons/gazebo.files'
  names=\$(sed -n 's|^opt/\([^/]*\)/.*|\1|p' \"\$m\" | sort -u | grep -v -x qt5)
  [ -n \"\$names\" ] || { echo \"no opt/ entries in \$m\"; exit 1; }
  for n in \$names; do
    grep -q \"^opt/\$n/share/licenses/\" \"\$m\" && [ -s \"$PREFIX/\$(grep -m1 \"^opt/\$n/share/licenses/\" \"\$m\")\" ] || { echo \"opt/\$n: no licence\"; exit 1; }
  done
  grep -q '^opt/qt5/share/licenses/qtquick/INFO\$' \"\$m\" && grep -q '^opt/qt5/share/licenses/qtquick/.*LGPL3' \"\$m\" || { echo 'no Qt Quick licence texts'; exit 1; }
  for q in qtcharts; do
    for f in INFO LICENSE.GPL3 SOURCE; do grep -q \"^opt/qt5/share/licenses/\$q/\$f\\$\" \"\$m\" || { echo \"no \$q \$f\"; exit 1; }; done
  done
  for s in \$(grep '/SOURCE\$' \"\$m\"); do
    f=\"$PREFIX/\$s\"; e=\$(grep -c ' corresponding source' \"\$f\"); c=\$(grep -cE '^  commit: +[0-9a-f]{40}( |\$)' \"\$f\")
    [ \"\$e\" -gt 0 ] && [ \"\$e\" = \"\$c\" ] && [ \"\$(grep -c '^  repository: *https://github.com/nicholaslu/ros2-macos-build\$' \"\$f\")\" = \"\$e\" ] || { echo \"\$s: not every entry names the repository and a 40-digit commit\"; cat \"\$f\"; exit 1; }
  done
  nf=\"$PREFIX/opt/qt5/share/licenses/qtcharts/NOTE\"
  for p in lib/QtCharts.framework qml/QtCharts lib/cmake/Qt5Charts lib/pkgconfig/Qt5Charts.pc 'mkspecs/modules/*charts*.pri' share/licenses/qtcharts; do
    grep -qF \"opt/qt5/\$p\" \"\$nf\" || { echo \"the Qt Charts NOTE does not name opt/qt5/\$p\"; exit 1; }
    ls \"$PREFIX\"/opt/qt5/\$p > /dev/null 2>&1 || { echo \"opt/qt5/\$p (named in the NOTE) does not exist\"; exit 1; }
  done
  for n in glib gts ffmpeg zziplib freeimage gdal; do grep -q \"^opt/\$n/share/licenses/\$n/SOURCE\\$\" \"\$m\" || { echo \"opt/\$n: no SOURCE (where the corresponding source is)\"; exit 1; }; done
  for f in libintl.8.dylib; do [ -e \"$PREFIX/opt/glib/lib/\$f\" ] && grep -q '^opt/glib/share/licenses/glib/proxy-libintl-COPYING.txt\$' \"\$m\" || { echo 'libintl is shipped without its licence'; exit 1; }; done
  ! grep -qE '/libffi[.0-9]*\\.dylib\$|girepository' \"\$m\" || { echo 'libffi or girepository is shipped (GLib uses the system libffi)'; exit 1; }
  grep -q 'GPL-3.0' \"$PREFIX/opt/qt5/share/licenses/qtcharts/INFO\" || { echo 'qtcharts INFO does not name the GPL'; exit 1; }
  echo ok"
check "with the add-on, setup.bash still puts no opt/ directory on DYLD_LIBRARY_PATH" bash -c \
  "d=\$(/bin/bash -c 'source \"$PREFIX/setup.bash\"; printf %s \"\$DYLD_LIBRARY_PATH\"'); case \":\$d:\" in *\":$PREFIX/opt/\"*) echo \"\$d\" | tr : '\\n' | grep /opt/; false;; esac"
check "THIRD_PARTY_LICENSES-gazebo.md lists the libraries with version and licence; the LGPL ones say they are shared libraries" bash -c "
  f='$PREFIX/THIRD_PARTY_LICENSES-gazebo.md'
  for n in protobuf gz_zeromq glib gts freeimage ffmpeg gdal proj ode fcl zziplib qtquick qtcharts; do grep -q \"^| \$n | [^|]* | [^|]* | \" \"\$f\" || { echo \"\$n missing from \$f\"; exit 1; }; done
  for n in glib gts ffmpeg zziplib qtquick; do grep \"^| \$n | \" \"\$f\" | grep -q 'LGPL.*shared librar' || { echo \"\$n: the licence column does not say LGPL and shared\"; exit 1; }; done
  grep '^| freeimage | ' \"\$f\" | grep -q 'GPL-2.0.*GPL-3.0.*FreeImage Public License.*recipient' || { echo 'freeimage: the licence column does not offer all three licences'; exit 1; }
  grep '^| qtcharts | ' \"\$f\" | grep -q 'GPL-3.0' || { echo 'qtcharts: the licence column does not say GPL-3.0'; exit 1; }
  echo ok"
check "FFmpeg is LGPL: libavutil says so; nothing the add-on ships links a GPL library, and nothing but Qt Charts itself links Qt Charts (the add-on's one GPL-only library)" python3 - "$PREFIX" <<'PY'
import ctypes, os, subprocess, sys
prefix = sys.argv[1]
lib = ctypes.CDLL(os.path.join(prefix, "opt/ffmpeg/lib/libavutil.58.dylib"))
lib.avutil_license.restype = ctypes.c_char_p
lic = lib.avutil_license().decode()
assert lic.startswith("LGPL"), lic
assert "GPL" not in lic.replace("LGPL", ""), lic
files = [l.strip() for l in open(prefix + "/share/ros2_macos_addons/gazebo.files") if l.endswith((".dylib\n", ".so\n"))]
assert files, "no libraries in the manifest"
# Qt Charts' own files (the framework, its QML plugin) may link it; nothing else: everything else of the add-on is under
# the licences of THIRD_PARTY_LICENSES-gazebo.md and Qt Charts is loaded only by a QML `import QtCharts`.
charts = [f for f in files if "QtCharts" in f or "qtchart" in f.lower()]
assert charts, "no Qt Charts libraries in the manifest"
others = [f for f in files if f not in charts]
out = subprocess.run(["otool", "-L"] + [os.path.join(prefix, f) for f in others], capture_output=True, text=True).stdout
bad = [l for l in out.splitlines() if any(w in l for w in ("libgmp", "libreadline", "libx264", "libx265", "libfdk", "libxvid", "libpostproc", "QtCharts", "Qt5Charts"))]
assert not bad, bad[:5]
print(lic, "-", len(others), "libraries checked,", len(charts), "of Qt Charts")
PY
check "GDAL_DATA and PROJ_DATA point into the prefix, and what GDAL and PROJ read there exists" bash -c "
  [ \"\$GDAL_DATA\" = '$PREFIX/opt/gdal/share/gdal' ] || { echo \"GDAL_DATA=\$GDAL_DATA\"; exit 1; }
  [ \"\$PROJ_DATA\" = '$PREFIX/opt/proj/share/proj' ] || { echo \"PROJ_DATA=\$PROJ_DATA\"; exit 1; }
  [ -s \"\$GDAL_DATA/gdalvrt.xsd\" ] && [ -s \"\$PROJ_DATA/proj.db\" ] || { echo 'gdalvrt.xsd or proj.db is missing'; exit 1; }"
check "Python: the message packages of the add-on (actuator_msgs, gps_msgs, marine_acoustic_msgs, simulation_interfaces, ros_gz_interfaces)" python3 -c "
from actuator_msgs.msg import Actuators
from gps_msgs.msg import GPSFix
from marine_acoustic_msgs.msg import RawSonarImage
from simulation_interfaces.srv import GetEntities
from ros_gz_interfaces.msg import Entity, WorldControl
print(Actuators().__class__.__name__, GPSFix().__class__.__name__, RawSonarImage().__class__.__name__, GetEntities.__name__, WorldControl().__class__.__name__)"

# --- gz: the command-line tool (Ruby, run by /usr/bin/ruby) and the simulator ----------------
check "gz sim --version (Gazebo Sim 8)" bash -c "gz sim --version 2>&1 | tee '$G/version.txt' | grep -E '^Gazebo Sim, version 8\\.[0-9]+\\.[0-9]+'"

cat > "$G/drop.sdf" <<'SDF'
<?xml version="1.0"?>
<sdf version="1.9"><world name="drop">
  <plugin filename="gz-sim-physics-system" name="gz::sim::systems::Physics"/>
  <plugin filename="gz-sim-scene-broadcaster-system" name="gz::sim::systems::SceneBroadcaster"/>
  <plugin filename="gz-sim-user-commands-system" name="gz::sim::systems::UserCommands"/>
  <model name="ball"><pose>0 0 3 0 0 0</pose><link name="l">
    <inertial><mass>1</mass></inertial>
    <collision name="c"><geometry><sphere><radius>0.2</radius></sphere></geometry></collision>
  </link></model>
</world></sdf>
SDF
cat > "$G/box.sdf" <<'SDF'
<?xml version="1.0"?><sdf version="1.9"><model name="spawned_box"><pose>1 0 2 0 0 0</pose><link name="l">
<inertial><mass>1</mass></inertial><collision name="c"><geometry><box><size>0.3 0.3 0.3</size></box></geometry></collision>
</link></model></sdf>
SDF

# Gazebo Transport discovers peers by multicast, which fails ("No route to host") on machines with several or odd
# network interfaces and inside VMs: everything here talks over the loopback interface.
export GZ_IP=127.0.0.1

# wait_s <seconds> <command...>: poll until the command succeeds or the time is up (wait_for counts rounds, not seconds,
# and one round of these commands can take several seconds).
wait_s() { local end=$((SECONDS + $1)); shift; while [ $SECONDS -lt $end ]; do "$@" > /dev/null 2>&1 && return 0; sleep 0.5; done; return 1; }

# z_of <model>: the z of a model in a Pose_V text message on stdin; "none" for anything else (an empty input too).
z_of() {
  python3 -c '
import re, sys
t = sys.stdin.read()
m = re.search(r"name: \"" + re.escape(sys.argv[1]) + r"\".*?position \{[^}]*?z: ([-0-9.e+]+)", t, re.S)
print(m.group(1) if m else "none")' "$1"
}
# pose_z <world> <model>: the z of one model, from one message of the world's pose topic ("none" if there is none yet).
pose_z() { limit 5 gz topic -e -t "/world/$1/pose/info" -n 1 2> /dev/null | z_of "$2"; }
have_z() { [ "$(pose_z "$1" "$2")" != none ]; }
# Everything this script starts runs in a process group of its own (setsid), recorded here: `gz` is a Ruby wrapper
# whose real process renames itself ("gz gui ...") and outlives the wrapper, and a pattern like "ros2 launch ros_gz_sim"
# would also match the user's own launches. stop_gz stops exactly these groups, by pid, and nothing else.
SPAWNED=()
# spawn <log> <command...>: starts the command in the background in its own group; its pid (= the group's) is in $SPAWNED_PID.
spawn() {
  local log=$1; shift
  perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV or die "exec $ARGV[0]: $!\n"' "$@" > "$log" 2>&1 &
  SPAWNED_PID=$!; SPAWNED+=("$SPAWNED_PID")
}
stop_gz() {
  local p
  for p in ${SPAWNED[@]+"${SPAWNED[@]}"}; do kill -TERM -- "-$p" 2> /dev/null; done
  sleep 1
  for p in ${SPAWNED[@]+"${SPAWNED[@]}"}; do kill -KILL -- "-$p" 2> /dev/null; wait "$p" 2> /dev/null; done
  SPAWNED=()
  return 0
}

# A sphere dropped from 3 m must fall: the pose topic first shows it high, then at least a metre lower.
# <engine> is the gz-physics plugin: dartsim (the default), bullet-featherstone.
ball_falls() {
  local engine=$1 log="$G/server-$1.log" z1="none" z2 pid ok=1
  spawn "$log" gz sim -s -r -v 3 --physics-engine "gz-physics-$engine-plugin" "$G/drop.sdf"; pid=$SPAWNED_PID
  if ! wait_s 90 have_z drop ball; then echo "step 1: no pose of 'ball' on /world/drop/pose/info within 90 s"; tail -15 "$log"; stop_gz; return 1; fi
  z1=$(pose_z drop ball)
  fell() { local z; z=$(pose_z drop ball); [ "$z" != none ] && python3 -c "import sys; sys.exit(0 if float(sys.argv[1]) < float(sys.argv[2]) - 1 else 1)" "$z" "$1"; }
  if wait_s 30 fell "$z1"; then ok=0; fi
  z2=$(pose_z drop ball)
  [ $ok -eq 0 ] && echo "$engine: ball fell from z=$z1 to z=$z2" || { echo "step 2: ball did not fall by 1 m within 30 s (z=$z1, then $z2)"; tail -6 "$log"; }
  stop_gz
  return $ok
}
check "gz sim server: a falling body, DART (the default engine)" ball_falls dartsim
check "gz sim server: a falling body, Bullet (bullet-featherstone)" ball_falls bullet-featherstone

# ROS: ros_gz_sim launches the server, ros_gz_bridge carries /clock to ROS, ros_gz_sim create spawns a model.
ros_gz_works() {
  local launch bridge ok=1
  spawn "$G/launch.log" ros2 launch ros_gz_sim gz_sim.launch.py gz_args:="-s -r -v 2 '$G/drop.sdf'"; launch=$SPAWNED_PID
  spawn "$G/bridge.log" ros2 run ros_gz_bridge parameter_bridge /clock@rosgraph_msgs/msg/Clock[gz.msgs.Clock; bridge=$SPAWNED_PID
  if ! wait_s 120 have_z drop ball; then echo "step 1: ros_gz_sim launched no server (no pose on /world/drop/pose/info in 120 s)"; tail -15 "$G/launch.log"; ok=2; fi
  if [ $ok -eq 1 ]; then
    if ! wait_s 60 bash -c "limit() { perl '$WORK/limit.pl' \"\$@\"; }; limit 15 ros2 topic echo --once /clock rosgraph_msgs/msg/Clock > '$G/clock.txt' 2>&1 && grep -q '^clock:' '$G/clock.txt'"; then
      echo "step 2: /clock did not reach ROS through ros_gz_bridge in 60 s"; tail -5 "$G/clock.txt"; tail -10 "$G/bridge.log"; ok=2
    fi
  fi
  if [ $ok -eq 1 ]; then
    limit 60 ros2 run ros_gz_sim create -world drop -file "$G/box.sdf" -name spawned_box > "$G/create.log" 2>&1
    if ! wait_s 30 have_z drop spawned_box; then echo "step 3: ros_gz_sim create: no 'spawned_box' in the world within 30 s"; tail -8 "$G/create.log"; ok=2; fi
  fi
  [ $ok -eq 1 ] && ok=0
  stop_gz
  [ $ok -eq 0 ] && echo "ros_gz: /clock bridged, box spawned (z=$(pose_z drop spawned_box 2> /dev/null))"
  return $ok
}
check "ros_gz: ros_gz_sim launches the server, ros_gz_bridge bridges /clock, ros_gz_sim create spawns a model" ros_gz_works

# --- rendering: ogre2 on Metal, headless ----------------------------------------------------
cat > "$G/cam.sdf" <<'SDF'
<?xml version="1.0"?>
<sdf version="1.9"><world name="cam">
  <plugin filename="gz-sim-physics-system" name="gz::sim::systems::Physics"/>
  <plugin filename="gz-sim-scene-broadcaster-system" name="gz::sim::systems::SceneBroadcaster"/>
  <plugin filename="gz-sim-sensors-system" name="gz::sim::systems::Sensors"><render_engine>ogre2</render_engine></plugin>
  <light type="directional" name="sun"><direction>-0.5 0.1 -0.9</direction><diffuse>1 1 1 1</diffuse></light>
  <model name="box"><static>true</static><pose>2 0 0.5 0 0 0</pose><link name="l">
    <visual name="v"><geometry><box><size>1 1 1</size></box></geometry>
      <material><diffuse>1 0 0 1</diffuse><ambient>1 0 0 1</ambient></material></visual></link></model>
  <model name="camera"><static>true</static><pose>0 0 0.5 0 0 0</pose><link name="l">
    <sensor name="cam" type="camera"><update_rate>10</update_rate><topic>cam</topic>
      <camera><horizontal_fov>1.0</horizontal_fov><image><width>64</width><height>48</height></image>
      <clip><near>0.1</near><far>50</far></clip></camera></sensor></link></model>
</world></sdf>
SDF
# red_pixels <image text from `gz topic -e`>: prints "<red>/<all>" of the RGB_INT8 image and fails unless the red box
# fills more than 5 % of it. Empty input, no image data or a wrong size fail.
cat > "$G/red_pixels.py" <<'PY'
import ast, re, sys
t = open(sys.argv[1]).read()
m = re.search(r'data: "(.*)"', t, re.S)
if not m:
    sys.exit("no image data in " + sys.argv[1])
raw = ast.literal_eval('b"' + m.group(1) + '"')
w = int(re.search(r"width: (\d+)", t).group(1))
h = int(re.search(r"height: (\d+)", t).group(1))
if (w, h) != (64, 48) or len(raw) != w * h * 3:
    sys.exit(f"image is {w}x{h} with {len(raw)} bytes, expected 64x48 RGB")
px = [raw[i:i + 3] for i in range(0, len(raw), 3)]
red = sum(1 for p in px if p[0] > 60 and p[1] < 20 and p[2] < 20)
print(f"{w}x{h} image, {red}/{len(px)} red pixels (the box)")
sys.exit(0 if red > len(px) * 0.05 else 1)
PY
# Metal: does this machine have a device? A virtual machine (GitHub's runners) may have none; Ogre then has nothing to render with.
cat > "$G/metal_device.py" <<'PY'
import ctypes, sys
try:
    metal = ctypes.CDLL("/System/Library/Frameworks/Metal.framework/Metal")
    metal.MTLCreateSystemDefaultDevice.restype = ctypes.c_void_p
    device = metal.MTLCreateSystemDefaultDevice()
except OSError as e:
    print("Metal.framework cannot be loaded:", e)
    sys.exit(3)
if not device:
    print("MTLCreateSystemDefaultDevice() returned no device")
    sys.exit(3)
print("Metal device present")
PY
metal_camera_image() {
  local log="$G/render-metal.log" pid ok=1
  spawn "$log" gz sim -s -r -v 3 --render-engine-server-api-backend metal "$G/cam.sdf"; pid=$SPAWNED_PID
  if wait_s 120 bash -c "limit() { perl '$WORK/limit.pl' \"\$@\"; }; limit 15 gz topic -e -t /cam -n 1 > '$G/image.txt' 2> /dev/null && grep -q 'data: ' '$G/image.txt'"; then
    python3 "$G/red_pixels.py" "$G/image.txt" && ok=0
    [ $ok -eq 0 ] || echo "step 2: the image is not the red box"
  else
    echo "step 1: no image on /cam within 120 s"; tail -15 "$log"
  fi
  stop_gz
  return $ok
}
python3 "$G/metal_device.py" > "$G/metal_device.txt" 2>&1; metal=$?
if [ $metal -eq 0 ]; then
  check "camera sensor: ogre2 on Metal renders the red box (headless server)" metal_camera_image
elif [ $metal -eq 3 ]; then
  skip "camera sensor: ogre2 on Metal renders the red box" "no Metal device on this machine ($(head -1 "$G/metal_device.txt")); a virtual machine, say"
else
  check "camera sensor: is there a Metal device? (the probe itself failed)" bash -c "cat '$G/metal_device.txt'; false"
fi

# --- the plotting panels (Qt Charts), without a window ----------------------------------------
# gz-gui's TransportPlotting and gz-sim's Plotting import QtCharts in QML that is compiled into the libraries as Qt resources
# (no installed .qml file says so). QT_QPA_PLATFORM=offscreen needs no display; a panel that cannot load logs "module QtCharts
# is not installed" and the process ends within a second or two. A panel that loads keeps running; gz writes its log in blocks, so the
# log is read after the process was stopped (TERM makes gz end normally and flush). No `script`/pty trick for a live log: its child
# leaves the process group and outlives the check. The core's Qt ships the offscreen platform plugin.
plotting_panel() { # <panel>: 0 loaded and still running, 1 QML error or plugin not loaded, 3 ended without a QML error
  local panel=$1 log="$G/plot-$1.log" pid rc=0
  QT_QPA_PLATFORM=offscreen GZ_GUI_PLUGIN_PATH="$PREFIX/opt/gz_sim_vendor/lib/gz-sim-8/plugins/gui:${GZ_GUI_PLUGIN_PATH:-}" \
    spawn "$log" gz gui -v 4 -s "$panel"; pid=$SPAWNED_PID
  local ended=0
  wait_s 20 bash -c "! kill -0 $pid 2> /dev/null" && ended=1       # a failing panel ends by itself
  if [ $ended -eq 0 ]; then
    kill -TERM -- "-$pid" 2> /dev/null
    wait_s 15 bash -c "! kill -0 $pid 2> /dev/null"                  # let gz flush its log and end
  fi
  stop_gz
  if grep -aqE "Failed to instantiate QML|is not installed|\[Err\]" "$log"; then rc=1
  elif ! grep -aq "Loaded plugin.*$panel" "$log"; then rc=1
  elif [ $ended -eq 1 ]; then rc=3; fi
  [ $rc -eq 0 ] || { echo "panel $panel (rc $rc, ended by itself: $ended), log:"; grep -aE "Err|QML|qrc:|file::|not installed" "$log" | head -6; tail -4 "$log"; }
  return $rc
}
plotting_panels() {
  local panel rc=0 r
  for panel in TransportPlotting Plotting; do
    plotting_panel $panel; r=$?
    [ $r -eq 0 ] || rc=$r
  done
  [ $rc -ne 0 ] || echo "TransportPlotting (gz-gui) and Plotting (gz-sim) load their QML, which imports QtCharts, without an error"
  return $rc
}
plotting_panels > "$G/plotting.txt" 2>&1; plotting=$?
if [ $plotting -eq 3 ] && [ $metal -ne 0 ]; then
  skip "plotting panels (Qt Charts) load without a QML error (offscreen)" "the GUI process ended without a QML error and this machine has no Metal device ($(head -1 "$G/metal_device.txt"))"
else
  check "plotting panels: gz-gui's TransportPlotting and gz-sim's Plotting load their QML (import QtCharts) without an error, offscreen" bash -c "cat '$G/plotting.txt'; exit $plotting"
fi

# --- Nav2 and Gazebo in one prefix -------------------------------------------------------
if ros2 pkg prefix nav2_bringup > /dev/null 2>&1; then
  check "with the Nav2 add-on too: both listed and complete, each with its own ZeroMQ, both load" bash -c "
    ros2-macos-addon list | grep -E '^gazebo .* ok\$' && ros2-macos-addon list | grep -E '^nav2 .* ok\$' && ros2-macos-addon check || exit 1
    python3 - '$PREFIX' <<'PY'
import ctypes, os, sys
v = []
for d in ('zeromq', 'gz_zeromq'):
    lib = ctypes.CDLL(os.path.join(sys.argv[1], 'opt', d, 'lib', 'libzmq.5.dylib'))
    a, b, c = ctypes.c_int(), ctypes.c_int(), ctypes.c_int()
    lib.zmq_version(ctypes.byref(a), ctypes.byref(b), ctypes.byref(c))
    v.append('%d.%d.%d' % (a.value, b.value, c.value))
assert v[0] == v[1] == '4.3.5', v
print('libzmq', v)
PY"
fi

# --- the GUI (opens a window): --gui only ----------------------------------------------------
if [ "$GUI" = "--gui" ]; then
  gui_starts() {
    local server gui ok=1 why=""
    spawn "$G/gui-server.log" gz sim -s -r -v 3 "$G/drop.sdf"; server=$SPAWNED_PID
    spawn "$G/gui.log" gz sim -g -v 3; gui=$SPAWNED_PID
    # The GUI loads its plugins (QML), the MinimalScene plugin makes the 3D scene (ogre2 in the window).
    if ! wait_s 120 grep -q 'Loaded plugin.*MinimalScene' "$G/gui.log"; then why="the MinimalScene plugin did not load within 120 s"
    else
      # Once the plugins are in, the GUI has to stay up (a render engine that cannot start ends the process or logs an error).
      sleep 10
      if ! kill -0 $gui 2> /dev/null; then why="the GUI process ended"
      elif grep -qiE 'qml.*(error|not installed)|is not installed|Cannot load library|Failed to load|\[Err\]' "$G/gui.log"; then why="the GUI logged an error"
      else ok=0; fi
    fi
    [ $ok -eq 0 ] || { tail -12 "$G/gui.log"; echo "step: $why"; }
    stop_gz
    return $ok
  }
  check "gz sim -g: the GUI starts against a server, its QML plugins load without errors" gui_starts
fi
