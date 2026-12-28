# shellcheck shell=bash
# The perception add-on's checks. tools/smoke_test.sh sources this inside its sandbox, after the core's own checks, with the
# helpers defined there: check, skip, limit, wait_for, wait_s, spawn, stop_spawned, has_node, $WORK, $PREFIX, $ROOT, $GUI,
# $ADDONS. Every check runs something; waits are polls for a condition with a timeout in real seconds, never fixed sleeps; a
# check that fails says which step failed and shows the tail of the log it read. As in the core's checks, DYLD_* is gone here:
# a library only found through it is a broken rpath. Without a usable OpenGL (not known for GitHub's runner until the job has run once) the rendering check is a SKIP
# that says so, never a pass.

P=$WORK/perception; mkdir -p "$P"
SRC_USER="$ROOT/addons/perception/user_workspace"

# --- the add-on is installed the way `ros2-macos-addon` says, and is this core's ---------------
check "ros2-macos-addon: perception listed, matches this core, manifest complete" bash -c \
  "ros2-macos-addon list | grep -E '^perception .* ok\$' && ros2-macos-addon check"
check "add-on packages are in the core's prefix (pcl_conversions, pcl_ros, pcl_msgs, perception_pcl)" bash -c \
  "for p in pcl_conversions pcl_ros pcl_msgs perception_pcl; do \
     d=\$(ros2 pkg prefix \$p 2>/dev/null || true); [ \"\$d\" = '$PREFIX' ] || { echo \"\$p: '\$d'\"; exit 1; }; done"
check "PCL: every module's library (19 modules and the apps library), shared, with the add-on, as Ubuntu's libpcl-dev has them" bash -c "
  for m in common kdtree octree search sample_consensus filters features keypoints ml segmentation io surface registration recognition tracking stereo people outofcore visualization apps; do
    ls '$PREFIX'/opt/pcl/lib/libpcl_\$m.1.14.*.dylib > /dev/null 2>&1 || { echo \"no libpcl_\$m\"; exit 1; }
  done
  ls '$PREFIX'/opt/pcl/include/pcl-1.14/pcl/point_types.h '$PREFIX'/opt/pcl/share/pcl-1.14/PCLConfig.cmake > /dev/null || exit 1
  echo ok"
check "third-party libraries came with the add-on (opt/): pcl, vtk, flann, qhull, pcl_openmp, pcl_boost, pcl_png" bash -c \
  "for d in pcl/lib/libpcl_common vtk/lib/libvtkCommonCore flann/lib/libflann_cpp qhull/lib/libqhull_r pcl_openmp/lib/libomp pcl_boost/lib/libpcl_boost_iostreams pcl_png/lib/libpng16; do \
     ls '$PREFIX'/opt/\$d*.dylib > /dev/null 2>&1 || { echo missing \$d; exit 1; }; done"
check "no library of the add-on is linked to Homebrew, Xcode or a build tree, and every @rpath dependency is found in the prefix" python3 - "$PREFIX" <<'PY'
import os, subprocess, sys
prefix = sys.argv[1]
files = [l.strip() for l in open(prefix + "/share/ros2_macos_addons/perception.files") if l.rstrip("\n").endswith((".dylib", ".so"))]
assert len(files) > 500, len(files)
paths = [os.path.join(prefix, f) for f in files]
out = subprocess.run(["otool", "-L"] + paths, capture_output=True, text=True).stdout
deps = [l.strip() for l in out.splitlines() if l.startswith("\t")]   # the dependency lines (the others are the files' own paths)
bad = [l for l in deps if "/opt/homebrew" in l or "/usr/local/" in l or "/Applications/Xcode" in l or "/Users/" in l or "/.deps/" in l]
assert not bad, bad[:5]
# omp is the add-on's one runtime: nothing of it links another OpenMP (libgomp, libiomp5) or the SDK's missing one
other = [l for l in deps if "libgomp" in l or "libiomp" in l]
assert not other, other[:5]
print(len(files), "libraries checked")
PY
check "Homebrew is not seen by PCL: PCLConfig.cmake finds Boost, Eigen, FLANN and Qhull in this prefix (cmake --find-package)" bash -c "
  cd '$P'; rm -rf findpcl; mkdir findpcl; cd findpcl
  printf 'cmake_minimum_required(VERSION 3.16)\nproject(f CXX)\nfind_package(PCL REQUIRED COMPONENTS common io filters)\nfind_package(OpenMP REQUIRED COMPONENTS CXX)\nforeach(v Boost_DIR Eigen3_DIR flann_DIR Qhull_DIR OpenMP_omp_LIBRARY VTK_DIR PNG_LIBRARY_RELEASE)\n  message(STATUS \"VAR \${v}=\${\${v}}\")\nendforeach()\nmessage(STATUS \"VAR PCL_INCLUDE_DIRS=\${PCL_INCLUDE_DIRS}\")\n' > CMakeLists.txt
  cmake -S . -B b > cfg.log 2>&1 || { tail -30 cfg.log; exit 1; }
  grep -q 'VAR' cfg.log || { echo 'no VAR lines'; exit 1; }
  grep -E '^-- VAR (Boost_DIR|Eigen3_DIR|flann_DIR|Qhull_DIR|OpenMP_omp_LIBRARY|VTK_DIR|PNG_LIBRARY_RELEASE|PCL_INCLUDE_DIRS)=' cfg.log | sed 's/^-- //' > vars.txt
  cat vars.txt
  [ \$(grep -c -v '=\$' vars.txt) -eq 8 ] || { echo 'a variable is empty or missing'; exit 1; }
  ! grep -q -e homebrew -e /usr/local vars.txt || { echo 'something comes from Homebrew'; exit 1; }
  # every path of them is in the prefix (the core's opt/boost and opt/eigen, or the add-on's), or the SDK's own headers (zlib's, for
  # PNG). \$PREFIX is a real path (/private/var/...); CMake may print the same directory as /var/..., so compare without /private.
  sed 's/^VAR [^=]*=//' vars.txt | tr ';' '\n' | sed 's|^/private/|/|' > paths.txt
  ! grep -v -F '${PREFIX#/private}/' paths.txt | grep -v '/MacOSX[0-9.]*\.sdk/usr/include\$' | grep . || { echo 'a path is outside the prefix'; exit 1; }
  echo ok"

# --- licences ----------------------------------------------------------------------------
check "every opt/<name> of the add-on ships its licence texts (share/licenses/<name>/), a SOURCE where a licence asks for it, and the texts of what PCL bundles" bash -c "
  m='$PREFIX/share/ros2_macos_addons/perception.files'
  names=\$(sed -n 's|^opt/\([^/]*\)/.*|\1|p' \"\$m\" | sort -u)
  [ -n \"\$names\" ] || { echo \"no opt/ entries in \$m\"; exit 1; }
  for n in \$names; do
    grep -q \"^opt/\$n/share/licenses/\$n/INFO\\$\" \"\$m\" && [ -s \"$PREFIX/opt/\$n/share/licenses/\$n/INFO\" ] || { echo \"opt/\$n: no INFO\"; exit 1; }
    [ \$(grep -c \"^opt/\$n/share/licenses/\$n/\" \"\$m\") -ge 2 ] || { echo \"opt/\$n: no licence text\"; exit 1; }
  done
  for f in pcl-LICENSE.txt opennurbs-readme.txt opennurbs-zlib-readme.txt opennurbs-rtree-header.txt poisson4-header.txt metslib-README.md metslib-header.txt cjson-header.txt lzf-header.txt; do
    [ -s \"$PREFIX/opt/pcl/share/licenses/pcl/\$f\" ] || { echo \"no \$f in the PCL licence directory\"; exit 1; }
  done
  for f in vtk-Copyright.txt eigen-COPYING.MPL2 freetype-FTL.TXT gl2ps-COPYING.GL2PS hdf5-COPYING; do
    [ -s \"$PREFIX/opt/vtk/share/licenses/vtk/\$f\" ] || { echo \"no \$f in the VTK licence directory\"; exit 1; }
  done
  [ -s \"$PREFIX/opt/pcl_openmp/share/licenses/pcl_openmp/\"*LICENSE.TXT ] || { echo 'no LLVM licence with libomp'; exit 1; }
  for n in vtk; do
    s=\"$PREFIX/opt/\$n/share/licenses/\$n/SOURCE\"
    e=\$(grep -c ' corresponding source' \"\$s\"); c=\$(grep -cE '^  commit: +[0-9a-f]{40}( |\$)' \"\$s\")
    [ \"\$e\" -gt 0 ] && [ \"\$e\" = \"\$c\" ] || { echo \"\$s: not every entry names a 40-digit commit\"; exit 1; }
  done
  echo ok"
check "THIRD_PARTY_LICENSES-perception.md lists the libraries with version and licence" bash -c "
  f='$PREFIX/THIRD_PARTY_LICENSES-perception.md'
  for n in pcl vtk flann qhull pcl_openmp pcl_boost pcl_png; do grep -q \"^| \$n | [^|]* | [^|]* | \" \"\$f\" || { echo \"\$n missing from \$f\"; exit 1; }; done
  grep '^| pcl_openmp | ' \"\$f\" | grep -q 'Apache-2.0 WITH LLVM-exception' || { echo 'pcl_openmp: the licence column does not say Apache-2.0 with the LLVM exception'; exit 1; }
  echo ok"
check "nothing of the add-on is GPL-only: no GPL text among the licence files of the add-on's libraries except a choice offered (FreeType, gl2ps)" bash -c "
  m='$PREFIX/share/ros2_macos_addons/perception.files'
  for f in \$(grep -E '/share/licenses/.*(GPL|gpl)' \"\$m\" | grep -v -e freetype -e gl2ps -e ittnotify); do echo \"GPL text without a choice: \$f\"; bad=1; done
  [ -z \"\${bad:-}\" ] || exit 1
  for n in pcl vtk flann qhull pcl_openmp pcl_boost pcl_png; do
    grep -E '^license:' '$PREFIX/opt/'\$n/share/licenses/\$n/INFO | grep -E -q '(^|[^L])GPL' && ! grep -E '^license:' '$PREFIX/opt/'\$n/share/licenses/\$n/INFO | grep -q -E 'or|OR' && { echo \"\$n: GPL only\"; exit 1; }
  done
  echo ok"

# --- the user's workspace: a separate colcon workspace against the unpacked prefix ------------
# (what the README promises: find_package(PCL ...), pcl_conversions and pcl_ros, OpenMP, pcl_visualization; no build tree)
mkdir -p "$P/ws"
rm -rf "$P/ws/src"; cp -R "$SRC_USER" "$P/ws/src"
check "user workspace: colcon build of a package that uses PCL (common io filters segmentation features search sample_consensus kdtree visualization), pcl_conversions, pcl_ros, OpenMP" bash -c \
  "cd '$P/ws' && colcon build --cmake-args -DCMAKE_BUILD_TYPE=Release > build.log 2>&1 || { grep -hE -A8 'CMake Error|error:|Failed' build.log log/latest_build/*/stdout_stderr.log | head -60; false; }"
set +u; source "$P/ws/install/setup.bash"; set -u
UW=$P/ws/install/pcl_user/lib/pcl_user
check "user workspace: the compile and link flags carry OpenMP (-Xpreprocessor -fopenmp, include of omp.h and libomp from opt/pcl_openmp)" bash -c "
  cd '$P/ws/build/pcl_user'; grep -l -e '-fopenmp' CMakeFiles/omp_normals.dir/flags.make > /dev/null || { echo 'no -fopenmp in omp_normals'; exit 1; }
  grep -q 'pcl_openmp/include' CMakeFiles/omp_normals.dir/flags.make || { echo 'no pcl_openmp/include'; exit 1; }
  grep -q 'pcl_openmp/lib/libomp.dylib' CMakeFiles/omp_normals.dir/link.txt || { echo 'libomp is not linked from pcl_openmp'; exit 1; }
  echo ok"
check "pcl_conversions: PointCloud2 <-> pcl::PointCloud round trip of 100 known XYZRGB points, and pcl_ros' transformPointCloud" "$UW/roundtrip"
check "PCL: RANSAC plane segmentation finds the 400 plane points, ExtractIndices leaves the 25 outliers, VoxelGrid, KdTreeFLANN" "$UW/plane"
check "OpenMP: NormalEstimationOMP on a sphere (every normal radial)" "$UW/omp_normals"

# --- pcl_ros as nodes: a known cloud in, a known cloud out ---------------------------------
cat > "$P/cloud_io.py" <<'PY'
# cloud_io.py pub|sub ... : publishes a known cloud, or waits for one. A 10 x 10 x 10 grid of points 0.01 apart (0 .. 0.09).
import argparse, glob, struct, sys, time
import rclpy
from rclpy.node import Node
from rclpy.qos import qos_profile_sensor_data
from sensor_msgs.msg import PointCloud2, PointField

def grid():
    return [(i * 0.01, j * 0.01, k * 0.01) for i in range(10) for j in range(10) for k in range(10)]

def make(points, frame="map"):
    m = PointCloud2()
    m.header.frame_id = frame
    m.height, m.width = 1, len(points)
    m.fields = [PointField(name=n, offset=4 * i, datatype=PointField.FLOAT32, count=1) for i, n in enumerate("xyz")]
    m.is_bigendian, m.point_step, m.is_dense = False, 12, True
    m.row_step = m.point_step * m.width
    m.data = b"".join(struct.pack("<fff", *p) for p in points)
    return m

def points_of(m):
    return [struct.unpack_from("<fff", m.data, i * m.point_step) for i in range(m.width * m.height)]

def main():
    a = argparse.ArgumentParser()
    a.add_argument("--publish", help="topic to publish the 1000-point grid on")
    a.add_argument("--receive", help="topic to wait for a cloud on")
    a.add_argument("--expect", type=int, default=0, help="number of points the received cloud must have")
    a.add_argument("--until-file", help="instead of receiving: publish until a file matching this glob exists")
    a.add_argument("--centres", help="comma separated: every received point's coordinates must be one of these (within 1e-4)")
    a.add_argument("--timeout", type=float, default=30)
    o = a.parse_args()
    rclpy.init()
    n = Node("cloud_io")
    got = []
    if o.receive:
        n.create_subscription(PointCloud2, o.receive, got.append, qos_profile_sensor_data)
    pub = n.create_publisher(PointCloud2, o.publish, qos_profile_sensor_data) if o.publish else None
    msg = make(grid())
    end = time.monotonic() + o.timeout
    while time.monotonic() < end and not got and not (o.until_file and glob.glob(o.until_file)):
        if pub:
            pub.publish(msg)
        rclpy.spin_once(n, timeout_sec=0.3)
    if o.until_file:
        found = glob.glob(o.until_file)
        print("files: %s" % found)
        sys.exit(0 if found else 1)
    if not got:
        print("no cloud on %s within %g s" % (o.receive, o.timeout)); sys.exit(1)
    pts = points_of(got[0])
    print("received %d points on %s" % (len(pts), o.receive))
    if len(pts) != o.expect:
        print("expected %d points" % o.expect); sys.exit(1)
    if o.centres:
        c = [float(x) for x in o.centres.split(",")]
        for p in pts:
            if not all(any(abs(v - w) < 1e-4 for w in c) for v in p):
                print("point %s is not at one of %s" % (p, c)); sys.exit(1)
    print("ok")

main()
PY
VOX_LOG=$P/voxel.log
voxel_case() {  # voxel_case <leaf size> <expected points> <centres> [log]: the VoxelGrid node on the 1000-point grid
  local leaf=$1 expect=$2 centres=$3 log=${4:-$VOX_LOG}
  spawn "$log" ros2 run pcl_ros filter_voxel_grid_node --ros-args -r input:=/pcl_in -r output:=/pcl_out -p leaf_size:="$leaf" -p min_points_per_voxel:=2
  local rc=0
  limit 40 python3 "$P/cloud_io.py" --publish /pcl_in --receive /pcl_out --expect "$expect" --centres "$centres" --timeout 30 > "$P/cloud_io.log" 2>&1 || rc=$?
  stop_spawned
  if [ $rc -ne 0 ]; then echo "step: cloud_io exit $rc"; tail -8 "$P/cloud_io.log"; echo "-- node log"; tail -12 "$log"; fi
  return $rc
}
check "pcl_ros: the VoxelGrid filter node, leaf 0.05: a 10x10x10 grid in, 8 voxel centroids out (at 0.02 or 0.07)" voxel_case 0.05 8 0.02,0.07
check "pcl_ros: the same node, leaf 0.5: one point (the centroid, 0.045)" voxel_case 0.5 1 0.045
component_case() {  # the VoxelGrid *component*, loaded into a container with `ros2 component load`
  spawn "$P/container.log" ros2 run rclcpp_components component_container --ros-args -r __node:=pcl_container
  if ! wait_s 30 has_container /pcl_container; then echo "step 1: the container did not appear"; tail -8 "$P/container.log"; stop_spawned; return 1; fi
  if ! limit 30 ros2 component load /pcl_container pcl_ros pcl_ros::VoxelGrid -r input:=/pcl_in -r output:=/pcl_out -p leaf_size:=0.05 > "$P/load.log" 2>&1; then
    echo "step 2: ros2 component load failed"; tail -8 "$P/load.log"; tail -8 "$P/container.log"; stop_spawned; return 1
  fi
  local rc=0
  limit 40 python3 "$P/cloud_io.py" --publish /pcl_in --receive /pcl_out --expect 8 --centres 0.02,0.07 --timeout 30 > "$P/cloud_io2.log" 2>&1 || rc=$?
  [ $rc -eq 0 ] || { echo "step 3: cloud_io exit $rc"; tail -8 "$P/cloud_io2.log"; tail -8 "$P/container.log"; }
  stop_spawned
  return $rc
}
check "pcl_ros: the VoxelGrid component, loaded into a component container (ros2 component load, pcl_ros::VoxelGrid), gives the same 8 points" component_case
check "pcl_ros: the filter components are registered (ExtractIndices, PassThrough, ProjectInliers, RadiusOutlierRemoval, StatisticalOutlierRemoval, CropBox, VoxelGrid)" bash -c "
  ros2 component types pcl_ros > '$P/types.txt'
  for c in ExtractIndices PassThrough ProjectInliers RadiusOutlierRemoval StatisticalOutlierRemoval CropBox VoxelGrid; do
    grep -q \"pcl_ros::\$c\\\$\" '$P/types.txt' || { cat '$P/types.txt'; echo \"no pcl_ros::\$c\"; exit 1; }
  done"
negative_voxel() {  # the checks above must be able to fail: a wrong expectation is refused, and with no node nothing arrives
  spawn "$P/neg.log" ros2 run pcl_ros filter_voxel_grid_node --ros-args -r input:=/pcl_in -r output:=/pcl_out -p leaf_size:=0.05
  if limit 40 python3 "$P/cloud_io.py" --publish /pcl_in --receive /pcl_out --expect 9 --timeout 30 > "$P/neg1.log" 2>&1; then
    echo "9 points expected and accepted"; stop_spawned; return 1
  fi
  grep -q 'expected 9 points' "$P/neg1.log" || { echo "failed for another reason:"; tail -5 "$P/neg1.log"; stop_spawned; return 1; }
  stop_spawned
  if limit 40 python3 "$P/cloud_io.py" --publish /pcl_in --receive /pcl_out --expect 8 --timeout 4 > "$P/neg2.log" 2>&1; then
    echo "no node running and a cloud was received"; return 1
  fi
  grep -q 'no cloud on /pcl_out within 4 s' "$P/neg2.log" || { echo "failed for another reason:"; tail -5 "$P/neg2.log"; return 1; }
  echo "a wrong count and a missing node both fail"
}
check "the voxel check can fail: 9 points expected is refused, and with no node the wait ends with 'no cloud'" negative_voxel

# --- pcd_to_pointcloud, pointcloud_to_pcd and the programs of the add-on ------------------------
cat > "$P/small.pcd" <<'PCD'
# .PCD v0.7 - Point Cloud Data file format
VERSION 0.7
FIELDS x y z
SIZE 4 4 4
TYPE F F F
COUNT 1 1 1
WIDTH 4
HEIGHT 1
VIEWPOINT 0 0 0 1 0 0 0
POINTS 4
DATA ascii
0 0 0
1 0 0
0 2 0
0 0 3
PCD
pcd_to_cloud() {
  spawn "$P/pcd_to_pointcloud.log" ros2 run pcl_ros pcd_to_pointcloud --ros-args -p file_name:="$P/small.pcd" -p publishing_period_ms:=300
  local rc=0
  limit 40 python3 "$P/cloud_io.py" --receive /cloud_pcd --expect 4 --centres 0,1,2,3 --timeout 30 > "$P/cloud_io3.log" 2>&1 || rc=$?
  [ $rc -eq 0 ] || { echo "cloud_io exit $rc"; tail -6 "$P/cloud_io3.log"; tail -8 "$P/pcd_to_pointcloud.log"; }
  stop_spawned
  return $rc
}
check "pcd_to_pointcloud publishes the 4 points of a PCD file on /cloud_pcd" pcd_to_cloud
cloud_to_pcd() {
  rm -rf "$P/out"; mkdir -p "$P/out"
  spawn "$P/pointcloud_to_pcd.log" ros2 run pcl_ros pointcloud_to_pcd --ros-args -r input:=/pcl_raw -p prefix:="$P/out/c_"
  local rc=0
  limit 40 python3 "$P/cloud_io.py" --publish /pcl_raw --until-file "$P/out/c_*.pcd" --timeout 30 > "$P/cloud_io4.log" 2>&1 || rc=$?
  stop_spawned
  [ $rc -eq 0 ] || { echo "no file written: cloud_io exit $rc"; tail -6 "$P/cloud_io4.log"; tail -8 "$P/pointcloud_to_pcd.log"; return 1; }
  local f; f=$(ls "$P"/out/c_*.pcd | head -1)
  grep -q '^POINTS 1000$' "$f" && grep -q '^WIDTH 1000$' "$f" || { echo "$f is not the 1000-point grid:"; sed -n 1,12p "$f"; return 1; }
  # the 1000th data line is the last point of the grid, 0.09 0.09 0.09 (up to float printing)
  tail -1 "$f" | awk '{ if ($1 > 0.0899 && $1 < 0.0901 && $2 > 0.0899 && $3 > 0.0899) exit 0; exit 1 }' || { echo "last point is: $(tail -1 "$f")"; return 1; }
  echo "$f: 1000 points"
}
check "pointcloud_to_pcd writes the published 1000-point grid to a PCD file (header and last point)" cloud_to_pcd
convert_tools() {
  cd "$P" || return 1
  pcl_pcd2ply small.pcd small.ply > c1.log 2>&1 || { cat c1.log; return 1; }
  grep -q '^element vertex 4$' small.ply || { head -12 small.ply; return 1; }
  pcl_ply2pcd small.ply back.pcd > c2.log 2>&1 || { cat c2.log; return 1; }
  grep -q '^POINTS 4$' back.pcd || { head -12 back.pcd; return 1; }
  pcl_convert_pcd_ascii_binary small.pcd small_bin.pcd 1 > c3.log 2>&1 || { cat c3.log; return 1; }
  grep -q '^DATA binary$' small_bin.pcd || { head -12 small_bin.pcd; return 1; }
  pcl_pcd2vtk small.pcd small.vtk > c4.log 2>&1 && grep -q 'POINTS 4 float' small.vtk || { cat c4.log; head -8 small.vtk; return 1; }
  [ -x "$PREFIX/opt/pcl/bin/pcl_viewer" ] || { echo "no bin/pcl_viewer"; return 1; }
  echo "pcd -> ply -> pcd, ascii -> binary, pcd -> vtk"
}
check "PCL programs (opt/pcl/bin, on the PATH): pcl_pcd2ply, pcl_ply2pcd, pcl_convert_pcd_ascii_binary, pcl_pcd2vtk keep 4 known points; pcl_viewer is installed" convert_tools
check "PCL programs: the library path of the programs is the prefix's (no DYLD_*), and opt/pcl/bin is on the PATH" bash -c "
  command -v pcl_pcd2ply | grep -q '$PREFIX/opt/pcl/bin/' || { command -v pcl_pcd2ply; exit 1; }
  case \"\${DYLD_LIBRARY_PATH:-}\" in *opt/pcl*|*opt/vtk*) echo \"DYLD_LIBRARY_PATH=\$DYLD_LIBRARY_PATH\"; exit 1;; esac"

# --- OpenMP: the speed-up, and two runtimes in one process ---------------------------------
omp_bench() {
  local out
  out=$("$UW/omp_normals" bench) || { echo "$out"; return 1; }
  echo "$out"
  local threads speed need
  threads=$(sed -n 's/.*OpenMP max threads \([0-9]*\).*/\1/p' <<< "$out" | head -1)
  speed=$(sed -n 's/.*speed-up \([0-9.]*\)x.*/\1/p' <<< "$out" | tail -1)
  [ -n "$threads" ] && [ -n "$speed" ] || { echo "no thread count or speed-up in the output"; return 1; }
  need=1.0; [ "$threads" -ge 4 ] && need=1.3
  awk -v s="$speed" -v n="$need" 'BEGIN { exit !(s > n) }' || { echo "speed-up $speed with $threads threads is not above $need"; return 1; }
}
check "OpenMP: NormalEstimationOMP of 400000 points is faster with all threads than with one (the measured speed-up is printed)" omp_bench

# Two copies of an OpenMP runtime in one process: PCL's own (opt/pcl_openmp) and another one, as a pip package such as PyTorch or
# scikit-learn brings (a copy of libomp under another path, with its own install name). The add-on does not set
# KMP_DUPLICATE_LIB_OK; what happens is what the README says it is.
cat > "$P/omp_side_b.c" <<'C'
#include <omp.h>
int omp_side_b(void)
{
  int n = 0;
#pragma omp parallel num_threads(2) reduction(+ : n)
  n += 1;
  return n;
}
C
cat > "$P/omp_driver.c" <<'C'
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
/* omp_driver <first lib> <first symbol> <second lib> <second symbol>: loads and runs them in this order */
int main(int argc, char ** argv)
{
  for (int i = 1; i + 1 < argc; i += 2) {
    void * h = dlopen(argv[i], RTLD_NOW | RTLD_GLOBAL);
    if (!h) { printf("dlopen %s: %s\n", argv[i], dlerror()); return 2; }
    int (*f)(void) = (int (*)(void))dlsym(h, argv[i + 1]);
    if (!f) { printf("dlsym %s: %s\n", argv[i + 1], dlerror()); return 2; }
    printf("%s -> %d\n", argv[i + 1], f());
    fflush(stdout);
  }
  return 0;
}
C
two_omp_setup() {
  mkdir -p "$P/omp2"
  cp "$PREFIX/opt/pcl_openmp/lib/libomp.dylib" "$P/omp2/libomp.dylib"
  chmod u+w "$P/omp2/libomp.dylib"
  install_name_tool -id "$P/omp2/libomp.dylib" "$P/omp2/libomp.dylib" && codesign -f -s - "$P/omp2/libomp.dylib" > /dev/null 2>&1 || return 1
  cc -dynamiclib -o "$P/omp2/libside_b.dylib" "$P/omp_side_b.c" -Xpreprocessor -fopenmp -I"$PREFIX/opt/pcl_openmp/include" "$P/omp2/libomp.dylib" || return 1
  cc -o "$P/omp2/driver" "$P/omp_driver.c" || return 1
  # the two really are different runtimes: A (a user's library using PCL) loads the add-on's libomp, B the copy
  otool -L "$UW/libomp_side_a.dylib" | grep -q '@rpath/libomp.dylib' && otool -L "$P/omp2/libside_b.dylib" | grep -q "$P/omp2/libomp.dylib"
}
check "two OpenMP runtimes: a library using PCL's libomp and one using another libomp (a copy under another path) can be built and loaded" two_omp_setup
# What happens, measured (README): the first runtime works; loading the second one aborts the process (SIGABRT, "OMP: Error #15:
# Initializing libomp.dylib, but found libomp.dylib already initialized"), in either order. The check expects exactly that, and says
# what it saw if it is different (a libomp that tolerates a second copy is good news for users and must change the README).
two_omp_order() {  # two_omp_order <first lib> <first symbol> <second lib> <second symbol> <what the first is>
  [ -z "${KMP_DUPLICATE_LIB_OK:-}" ] || { echo "KMP_DUPLICATE_LIB_OK is set in the environment"; return 1; }
  local rc=0 out
  out=$(limit 60 "$P/omp2/driver" "$1" "$2" "$3" "$4" 2>&1) || rc=$?
  echo "$out" | cut -c1-160 | sed 's/^/  /'
  echo "  exit status $rc"
  grep -q "^$2 -> [1-9]" <<< "$out" || { echo "the first runtime did not run its parallel region"; return 1; }
  [ "$rc" -eq 134 ] && grep -q 'OMP: Error #15: Initializing libomp.dylib, but found libomp.dylib already initialized' <<< "$out" \
    || { echo "expected an abort with OMP: Error #15 when the second runtime is loaded, as the README says"; return 1; }
  echo "the second runtime aborts the process, as documented ($5 first)"
}
check "two OpenMP runtimes, PCL's libomp first: the first parallel region runs, loading the second runtime aborts with OMP: Error #15 (documented; KMP_DUPLICATE_LIB_OK is not set)" \
  two_omp_order "$UW/libomp_side_a.dylib" omp_side_a "$P/omp2/libside_b.dylib" omp_side_b PCL
check "two OpenMP runtimes, the other one first: the same, the other way round" \
  two_omp_order "$P/omp2/libside_b.dylib" omp_side_b "$UW/libomp_side_a.dylib" omp_side_a other
two_omp_alone() {  # each of the two works alone: the abort is about the pair, not about either library
  local a b
  a=$(limit 60 "$P/omp2/driver" "$UW/libomp_side_a.dylib" omp_side_a 2>&1) && grep -q '^omp_side_a -> 2000$' <<< "$a" || { echo "PCL's side alone: $a"; return 1; }
  b=$(limit 60 "$P/omp2/driver" "$P/omp2/libside_b.dylib" omp_side_b 2>&1) && grep -q '^omp_side_b -> 2$' <<< "$b" || { echo "the other side alone: $b"; return 1; }
  echo "$a; $b"
}
check "each side of that test works alone (NormalEstimationOMP on 2000 plane points gives 2000 normals along z; the other library 2 threads)" two_omp_alone

# --- rendering: PCLVisualizer off-screen into an image whose pixels are checked --------------------------------
render_case() {
  local rc=0 out
  out=$(limit 60 "$UW/render" 2>&1) || rc=$?
  echo "$out" | tail -5
  if [ $rc -eq 77 ]; then return 77; fi
  return $rc
}
if out=$(limit 60 "$UW/render" 2>&1); then
  echo "PASS  rendering: PCLVisualizer (VTK, OpenGL2) draws a cloud off-screen into an image whose pixels are checked (red points on a blue background)"; pass=$((pass+1))
  echo "$out" | tail -2 | sed 's/^/      /'
else
  rc=$?
  if [ $rc -eq 77 ]; then skip "rendering: PCLVisualizer off-screen into an image" "no usable OpenGL here (${out%%$'\n'*}); pcl_visualization and VTK load and link, the image was not drawn"
  else echo "FAIL  rendering: PCLVisualizer off-screen (exit $rc)"; echo "$out" | tail -12 | sed 's/^/      /'; fail=$((fail+1)); fi
fi
check "the rendering check can fail: an image of the wrong colours is refused (render with the argument 'expect-green')" bash -c "
  rc=0; out=\$('$UW/render' expect-green 2>&1) || rc=\$?
  [ \$rc -eq 77 ] && { echo 'no OpenGL: the rendering check was skipped, so is this'; exit 0; }
  [ \$rc -eq 1 ] && echo \"\$out\" | grep -q 'expected green' || { echo \"exit \$rc: \$out\"; exit 1; }
  echo 'refused'"

# --- with --gui: pcl_viewer opens a window on the small cloud -------------------------------------------------
if [ -n "${GUI:-}" ]; then
  check "pcl_viewer shows small.pcd for 8 seconds (a window opens; --gui only)" bash -c \
    "rc=0; perl '$WORK/limit.pl' 8 pcl_viewer '$P/small.pcd' > '$P/viewer.log' 2>&1 || rc=\$?; [ \$rc -eq 124 ] && ! grep -qiE 'segmentation|abort|Library not loaded|dyld' '$P/viewer.log' || { echo \"exit \$rc\"; tail -20 '$P/viewer.log'; false; }"
fi

# --- other add-ons in the same prefix --------------------------------------------------------------------------
for other in $ADDONS; do
  [ "$other" = perception ] && continue
  check "with the $other add-on in the same prefix: ros2-macos-addon check passes and the two share no file" bash -c "
    ros2-macos-addon list | grep -E '^$other .* ok\$' || exit 1
    sort '$PREFIX/share/ros2_macos_addons/perception.files' '$PREFIX/share/ros2_macos_addons/$other.files' | uniq -d | head -3 > '$P/overlap.txt'
    [ ! -s '$P/overlap.txt' ] || { echo 'files in both:'; cat '$P/overlap.txt'; exit 1; }
    echo ok"
done
