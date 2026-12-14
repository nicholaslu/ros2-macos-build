#!/usr/bin/env bash
# Bullet 3.24 (Ubuntu 24.04: libbullet-dev 3.24). Used by tf2_bullet.
# Single precision, as in Debian and Homebrew.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/bulletphysics/bullet3/archive/refs/tags/3.24.tar.gz \
  6b1e987d6f8156fa8a6468652f4eaad17b3e11252c9870359e5bca693e35780b bullet3-3.24.tar.gz)"
unpack "$tgz" "$DEPS/src/bullet"
# Only the core libraries (LinearMath, Collision, Dynamics, SoftBody): no demos,
# extras, examples, Python bindings or unit tests.
cmake_install "$DEPS/src/bullet" "$DEPS/bullet" \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DBUILD_SHARED_LIBS=ON -DINSTALL_LIBS=ON \
  -DBUILD_BULLET2_DEMOS=OFF -DBUILD_CPU_DEMOS=OFF -DBUILD_OPENGL3_DEMOS=OFF \
  -DBUILD_EXTRAS=OFF -DBUILD_UNIT_TESTS=OFF -DBUILD_PYBULLET=OFF \
  -DBUILD_ENET=OFF -DBUILD_CLSOCKET=OFF -DBUILD_BULLET_ROBOTICS_EXTRA=OFF \
  -DBUILD_BULLET_ROBOTICS_GUI_EXTRA=OFF -DBUILD_GIMPACTUTILS_EXTRA=OFF \
  -DBUILD_HACD_EXTRA=OFF -DBUILD_OBJ2SDF_EXTRA=OFF -DBUILD_SERIALIZE_EXTRA=OFF \
  -DBUILD_CONVEX_DECOMPOSITION_EXTRA=OFF -DBUILD_INVERSE_DYNAMIC_EXTRA=OFF \
  -DUSE_GRAPHICAL_BENCHMARK=OFF -DCMAKE_INSTALL_RPATH=@loader_path
install_licenses "$DEPS/bullet" bullet "$DEPS/src/bullet/LICENSE.txt"   # zlib licence
license_info "$DEPS/bullet" bullet 3.24 Zlib
