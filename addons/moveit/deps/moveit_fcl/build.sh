#!/usr/bin/env bash
# FCL 0.7.0 (Ubuntu 24.04: libfcl-dev 0.7.0), the Flexible Collision Library of moveit_core and geometric_shapes, with octree support
# (Ubuntu's build has it: libfcl-dev depends on liboctomap-dev; moveit_core's FCL collision checking includes fcl/geometry/octree).
# MoveIt's own copy: the Gazebo add-on's FCL (opt/fcl, without octomap) is not shared.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/flexible-collision-library/fcl/archive/refs/tags/0.7.0.tar.gz \
  90409e940b24045987506a6b239424a4222e2daf648c86dd146cbcb692ebdcbc fcl-0.7.0.tar.gz)"
unpack "$tgz" "$DEPS/src/moveit_fcl"
cmake_install "$DEPS/src/moveit_fcl" "$DEPS/moveit_fcl" -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF -DFCL_WITH_OCTOMAP=ON \
  -DFCL_USE_X64_SSE=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DCMAKE_PREFIX_PATH="$DEPS/moveit_libccd;$DEPS/moveit_octomap;$ADDON_CORE/opt/eigen"
strip_sdk_paths "$DEPS/moveit_fcl"
install_licenses "$DEPS/moveit_fcl" moveit_fcl "$DEPS/src/moveit_fcl/LICENSE"
license_info "$DEPS/moveit_fcl" moveit_fcl "0.7.0" "BSD-3-Clause"
