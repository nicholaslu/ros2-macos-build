#!/usr/bin/env bash
# PCL 1.14.0 (Ubuntu 24.04: libpcl-dev 1.14.0+dfsg), shared libraries, against the core's Boost and Eigen, the add-on's FLANN
# 1.9.2 and Qhull 2020.2, VTK 9.1.0 (with its Qt support), libpng, the SDK's libpcap and zlib, and LLVM's OpenMP runtime.
#
# Every module of Ubuntu's libpcl-dev: common, kdtree, octree, search, sample_consensus, filters, features, keypoints, ml,
# segmentation, io, surface, registration, recognition, tracking, stereo, people, outofcore, visualization and the apps
# library. Off, as in no driver at all: OpenNI, OpenNI2 and libusb (drivers of Kinect-type cameras), the Ensenso, DAVID, DS
# and RealSense SDKs, CUDA. What that removes: the grabber classes that need them (OpenNIGrabber, OpenNI2Grabber,
# DinastGrabber, EnsensoGrabber, DavidSDKGrabber, DepthSenseGrabber, RealSenseGrabber, RealSense2Grabber) and the programs that
# use them; every other grabber (PCDGrabber, ImageGrabber, HDL and Velodyne with libpcap, TIM, RobotEye) stays.
#
# Programs (what Ubuntu has as `pcl-tools`, which no ROS package depends on): the build makes them all, the prefix keeps
# pcl_viewer and the file converters (PROGRAMS below); the rest is left out to keep the add-on small.
#
# Where CMake looks, in order: this add-on's prefixes (.deps/<name>, CMAKE_PREFIX_PATH) and the core's opt/<name>; nothing
# in Homebrew (addons/toolchain.cmake ignores it). The OpenMP runtime is the add-on's own (pcl_openmp): Apple Clang
# has none. PCLConfig.cmake finds it for the users of PCL as well (patches/pclconfig_apple_openmp.patch).
source "$(dirname "$0")/../../../common.sh"
PCL_VERSION=1.14.0
# The programs the prefix keeps: the viewer and the file converters. (Names as the build installs them; the others are examples of
# one algorithm each, about 15 MB, and need nobody's `pcl-tools` habits.)
PROGRAMS="pcl_viewer pcl_pcd2ply pcl_ply2pcd pcl_pcd2vtk pcl_vtk2pcd pcl_pcd2png pcl_png2pcd pcl_ply2obj pcl_obj2pcd pcl_obj2ply pcl_obj2vtk pcl_vtk2obj pcl_vtk2ply pcl_ply2vtk pcl_ply2raw pcl_ply2ply pcl_plyheader pcl_xyz2pcd pcl_tiff2pcd pcl_pclzf2pcd pcl_mesh2pcd pcl_convert_pcd_ascii_binary pcl_pcd_convert_NaN_nan pcl_pcd_introduce_nan pcl_concatenate_points_pcd pcl_transform_point_cloud"
tgz="$(fetch https://github.com/PointCloudLibrary/pcl/archive/refs/tags/pcl-$PCL_VERSION.tar.gz \
  de297b929eafcb93747f12f98a196efddf3d55e4edf1b6729018b436d5be594d pcl-$PCL_VERSION.tar.gz)"
src="$DEPS/src/pcl" prefix="$DEPS/pcl"
unpack "$tgz" "$src"
for patch in "$(dirname "$0")"/patches/*.patch; do
  [[ -e "$patch" ]] || continue
  patch -p1 -d "$src" -s < "$patch" || { echo "patch $(basename "$patch") does not apply" >&2; exit 1; }
done
omp="$DEPS/pcl_openmp"
for d in flann qhull pcl_boost pcl_openmp pcl_png vtk; do
  [[ -d "$DEPS/$d" ]] || { echo "missing .deps/$d (build the add-on's dependencies in order)" >&2; exit 1; }
done
export CMAKE_PREFIX_PATH="$DEPS/flann:$DEPS/qhull:$DEPS/pcl_boost:$DEPS/pcl_png:$DEPS/vtk:$CMAKE_PREFIX_PATH"
export PKG_CONFIG_LIBDIR="$DEPS/flann/lib/pkgconfig:$DEPS/qhull/lib/pkgconfig:$DEPS/pcl_png/lib/pkgconfig"
# FLANN's CMake files name the core's lz4 as ../liblz4_vendor next to their own prefix (where it is in the unpacked archive); here
# that is .deps/, so the sibling is a symlink for the length of the build.
ln -sfn "$ADDON_CORE/opt/liblz4_vendor" "$DEPS/liblz4_vendor"
trap 'rm -f "$DEPS/liblz4_vendor"' EXIT
JOBS="${PCL_JOBS:-$(( JOBS > 6 ? 6 : JOBS ))}"
start=$SECONDS
cmake_install "$src" "$prefix" \
  -DPCL_SHARED_LIBS=ON -DPCL_ENABLE_MARCHNATIVE=OFF -DPCL_ENABLE_SSE=OFF -DPCL_NO_PRECOMPILE=OFF \
  -DBUILD_tools=ON -DBUILD_apps=ON -DBUILD_examples=OFF -DBUILD_global_tests=OFF -DBUILD_benchmarks=OFF \
  -DBUILD_documentation=OFF -DBUILD_CUDA=OFF -DBUILD_GPU=OFF \
  -DWITH_OPENNI=OFF -DWITH_OPENNI2=OFF -DWITH_LIBUSB=OFF -DWITH_ENSENSO=OFF -DWITH_DAVIDSDK=OFF -DWITH_DSSDK=OFF \
  -DWITH_RSSDK=OFF -DWITH_RSSDK2=OFF -DWITH_CUDA=OFF -DWITH_PCAP=ON -DWITH_PNG=ON -DWITH_QHULL=ON -DWITH_VTK=ON \
  -DWITH_OPENGL=ON -DWITH_QT=QT5 -DWITH_OPENMP=ON -DWITH_SYSTEM_ZLIB=ON \
  -DOpenMP_C_FLAGS="-Xpreprocessor -fopenmp" -DOpenMP_CXX_FLAGS="-Xpreprocessor -fopenmp" \
  -DOpenMP_C_INCLUDE_DIR="$omp/include" -DOpenMP_CXX_INCLUDE_DIR="$omp/include" \
  -DOpenMP_C_LIB_NAMES=omp -DOpenMP_CXX_LIB_NAMES=omp -DOpenMP_omp_LIBRARY="$omp/lib/libomp.dylib" \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5
echo "pcl: $((SECONDS - start)) s with $JOBS jobs"

# Programs: the build installed all of them; keep the whitelist. On macOS the GUI ones are bundles (bin/pcl_viewer.app/Contents/MacOS/
# pcl_viewer); a script next to the bundle makes `pcl_viewer` a command.
for f in "$prefix"/bin/*; do
  name="$(basename "$f")"; keep=0
  for p in $PROGRAMS; do [[ "$name" == "$p" || "$name" == "$p.app" ]] && keep=1; done
  [[ $keep == 1 ]] || rm -rf "$f"
done
for app in "$prefix"/bin/*.app; do
  [[ -d "$app" ]] || continue
  exe="$(basename "$app" .app)"
  printf '#!/bin/sh\nexec "$(dirname "$0")/%s.app/Contents/MacOS/%s" "$@"\n' "$exe" "$exe" > "$prefix/bin/$exe"
  chmod 755 "$prefix/bin/$exe"
done
fix_install_names "$prefix"
echo 'prepend-non-duplicate;PATH;bin' > "$prefix/share/macos_dep.dsv"   # the programs are commands (tools/package.py makes this the prefix's colcon hook)

# Licences: PCL's (BSD-3-Clause) and the bundled third-party code of surface and recognition and io (see the report's licence table).
l="$DEPS/build/pcl-licenses"; rm -rf "$l"; mkdir -p "$l"
cp "$src/surface/src/3rdparty/opennurbs/readme.txt" "$l/opennurbs-readme.txt"            # McNeel's terms ("AS IS", free use) in full
cp "$src/surface/src/3rdparty/opennurbs/opennurbs_zlib_readme.txt" "$l/opennurbs-zlib-readme.txt"   # zlib's licence, as it was copied there
sed -n '1,20p' "$src/surface/include/pcl/surface/3rdparty/poisson4/octree_poisson.h" > "$l/poisson4-header.txt"     # Kazhdan and Bolitho, BSD-3-Clause
sed -n '1,50p' "$src/surface/include/pcl/surface/3rdparty/opennurbs/opennurbs_rtree.h" > "$l/opennurbs-rtree-header.txt"   # "Entirely free for all uses"
cp "$src/recognition/include/pcl/recognition/3rdparty/metslib/README.md" "$l/metslib-README.md"
sed -n '1,30p' "$src/recognition/include/pcl/recognition/3rdparty/metslib/mets.hh" > "$l/metslib-header.txt"  # BSD-3-Clause
sed -n '1,22p' "$src/outofcore/include/pcl/outofcore/cJSON.h" > "$l/cjson-header.txt"          # MIT
sed -n '1,30p' "$src/io/src/lzf.cpp" > "$l/lzf-header.txt"                                         # BSD-2-Clause (Marc Lehmann) in PCL's BSD file
install_licenses "$prefix" pcl pcl-LICENSE.txt="$src/LICENSE.txt" pcl-AUTHORS.txt="$src/AUTHORS.txt" \
  opennurbs-readme.txt="$l/opennurbs-readme.txt" opennurbs-zlib-readme.txt="$l/opennurbs-zlib-readme.txt" \
  opennurbs-rtree-header.txt="$l/opennurbs-rtree-header.txt" poisson4-header.txt="$l/poisson4-header.txt" \
  metslib-README.md="$l/metslib-README.md" metslib-header.txt="$l/metslib-header.txt" \
  cjson-header.txt="$l/cjson-header.txt" lzf-header.txt="$l/lzf-header.txt"
rm -rf "$l"
license_info "$prefix" pcl "$PCL_VERSION" "BSD-3-Clause (bundled: openNURBS with its R-tree and zlib, Poisson reconstruction, METSlib's BSD copy, cJSON MIT, LZF)"
if grep -rIl -e "$ADDON_CORE" -e "$ROOT" --exclude='*.cmake' --exclude='*.pc' "$prefix" > /dev/null; then
  echo "pcl: a text file names the build tree or the core" >&2; exit 1
fi
