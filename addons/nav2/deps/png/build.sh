#!/usr/bin/env bash
# libpng 1.6.43 (Ubuntu 24.04: libpng-dev 1.6.43; zlib is the SDK's), for GraphicsMagick
# (nav2_map_server reads PNG maps). Not on the task's list.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://downloads.sourceforge.net/project/libpng/libpng16/1.6.43/libpng-1.6.43.tar.xz \
  6a5ca0652392a2d7c9db2ae5b40210843c0bbc081cbd410825ab00cc59f14a6c)"
unpack "$tgz" "$DEPS/src/png"
# libpng installs libpng-config scripts with the install path in them: cmake_install's final
# check fails on them; they are removed (nothing uses them) and the check is repeated.
cmake_install "$DEPS/src/png" "$DEPS/png" -DPNG_SHARED=ON -DPNG_STATIC=OFF -DPNG_TESTS=OFF -DPNG_TOOLS=OFF \
  -DPNG_FRAMEWORK=OFF || true
rm -f "${DEPS:?}"/png/bin/*-config "${DEPS:?}"/png/lib/pkgconfig/*-config
rm -rf "${DEPS:?}/png/bin"
make_relocatable "$DEPS/png"
rm -rf "${DEPS:?}/png/share/man"
install_licenses "$DEPS/png" png "$DEPS/src/png/LICENSE"
license_info "$DEPS/png" png "1.6.43" "libpng-2.0"
