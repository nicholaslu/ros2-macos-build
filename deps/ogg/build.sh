#!/usr/bin/env bash
# libogg 1.3.6 (Ubuntu 26.04: libogg-dev 1.3.6). For libtheora, hence theora_image_transport.
source "$(dirname "$0")/../common.sh"
txz="$(fetch https://downloads.xiph.org/releases/ogg/libogg-1.3.6.tar.xz \
  5c8253428e181840cd20d41f3ca16557a9cc04bad4a3d04cce84808677fa1061)"
unpack "$txz" "$DEPS/src/ogg"
cmake_install "$DEPS/src/ogg" "$DEPS/ogg" -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF \
  -DINSTALL_DOCS=OFF -DINSTALL_PKG_CONFIG_MODULE=ON -DINSTALL_CMAKE_PACKAGE_MODULE=ON \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5
install_licenses "$DEPS/ogg" ogg "$DEPS/src/ogg/COPYING"
license_info "$DEPS/ogg" ogg 1.3.6 BSD-3-Clause
