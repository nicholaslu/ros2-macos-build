#!/usr/bin/env bash
# libogg 1.3.5 (Ubuntu 22.04 and 24.04: libogg-dev 1.3.5). For libtheora, hence
# theora_image_transport.
source "$(dirname "$0")/../common.sh"
txz="$(fetch https://downloads.xiph.org/releases/ogg/libogg-1.3.5.tar.xz \
  c4d91be36fc8e54deae7575241e03f4211eb102afb3fc0775fbbc1b740016705)"
unpack "$txz" "$DEPS/src/ogg"
cmake_install "$DEPS/src/ogg" "$DEPS/ogg" -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF \
  -DINSTALL_DOCS=OFF -DINSTALL_PKG_CONFIG_MODULE=ON -DINSTALL_CMAKE_PACKAGE_MODULE=ON
install_licenses "$DEPS/ogg" ogg "$DEPS/src/ogg/COPYING"   # BSD-3-Clause
license_info "$DEPS/ogg" ogg 1.3.5 BSD-3-Clause
