#!/usr/bin/env bash
# libccd 2.1 (Ubuntu 24.04: libccd-dev 2.1), collision detection between convex shapes, for FCL (MoveIt's own copy: the Gazebo add-on's is opt/libccd).
# Double precision, as Ubuntu builds it.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/danfis/libccd/archive/refs/tags/v2.1.tar.gz \
  542b6c47f522d581fbf39e51df32c7d1256ac0c626e7c2b41f1040d4b9d50d1e libccd-2.1.tar.gz)"
unpack "$tgz" "$DEPS/src/moveit_libccd"
cmake_install "$DEPS/src/moveit_libccd" "$DEPS/moveit_libccd" -DBUILD_SHARED_LIBS=ON -DENABLE_DOUBLE_PRECISION=ON \
  -DBUILD_TESTING=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5
strip_sdk_paths "$DEPS/moveit_libccd"
install_licenses "$DEPS/moveit_libccd" moveit_libccd "$DEPS/src/moveit_libccd/BSD-LICENSE"
license_info "$DEPS/moveit_libccd" moveit_libccd "2.1" "BSD-3-Clause"
