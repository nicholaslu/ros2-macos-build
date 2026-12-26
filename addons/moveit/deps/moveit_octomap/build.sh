#!/usr/bin/env bash
# OctoMap 1.9.8 (Ubuntu 24.04: liboctomap-dev 1.9.8), the 3D occupancy octree of moveit_core's collision checking and the occupancy map monitor, and what
# FCL's octree support (FCL_WITH_OCTOMAP) is built on. Only the library (liboctomap, liboctomath): no octovis viewer (GPL-2.0, needs Qt and
# libQGLViewer), no dynamicEDT3D (nothing here uses it).
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/OctoMap/octomap/archive/refs/tags/v1.9.8.tar.gz \
  417af6da4e855e9a83b93458aa98b01a2c88f880088baad2b59d323ce162586e octomap-1.9.8.tar.gz)"
unpack "$tgz" "$DEPS/src/moveit_octomap"
cmake_install "$DEPS/src/moveit_octomap/octomap" "$DEPS/moveit_octomap" -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF -DOCTOMAP_OMP=OFF \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5
strip_sdk_paths "$DEPS/moveit_octomap"
install_licenses "$DEPS/moveit_octomap" moveit_octomap "$DEPS/src/moveit_octomap/octomap/LICENSE.txt"
license_info "$DEPS/moveit_octomap" moveit_octomap "1.9.8" "BSD-3-Clause (the octomap library; octovis, which is GPL-2.0, is not built)"
