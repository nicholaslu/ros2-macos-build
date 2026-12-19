#!/usr/bin/env bash
# FCL 0.7.0 (Ubuntu 24.04: libfcl-dev 0.7.0), the Flexible Collision Library, for DART. No octomap
# (DART's octomap support is optional and Gazebo does not use it).
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/flexible-collision-library/fcl/archive/refs/tags/0.7.0.tar.gz \
  90409e940b24045987506a6b239424a4222e2daf648c86dd146cbcb692ebdcbc fcl-0.7.0.tar.gz)"
unpack "$tgz" "$DEPS/src/fcl"
cmake_install "$DEPS/src/fcl" "$DEPS/fcl" -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF -DFCL_WITH_OCTOMAP=OFF \
  -DFCL_USE_X64_SSE=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DCMAKE_PREFIX_PATH="$DEPS/libccd;$ADDON_CORE/opt/eigen"
install_licenses "$DEPS/fcl" fcl "$DEPS/src/fcl/LICENSE"
license_info "$DEPS/fcl" fcl "0.7.0" "BSD-3-Clause"
