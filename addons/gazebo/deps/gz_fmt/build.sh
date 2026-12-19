#!/usr/bin/env bash
# {fmt} 9.1.0 (Ubuntu 24.04: libfmt-dev 9.1.0), for DART (gz-physics' dartsim plugin). Static library off,
# shared on, as Ubuntu's.
#
# The Nav2 add-on ships the same library as opt/fmt (ros2_control). Neither add-on may overwrite the other's
# files or need the other, so this prefix has its own name (see gz_zeromq/build.sh).
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/fmtlib/fmt/archive/refs/tags/9.1.0.tar.gz \
  5dea48d1fcddc3ec571ce2058e13910a0d4a6bab4cc09a809d8b1dd1c88ae6f2 fmt-9.1.0.tar.gz)"
unpack "$tgz" "$DEPS/src/gz_fmt"
cmake_install "$DEPS/src/gz_fmt" "$DEPS/gz_fmt" -DBUILD_SHARED_LIBS=ON -DFMT_TEST=OFF -DFMT_DOC=OFF -DFMT_INSTALL=ON \
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON
install_licenses "$DEPS/gz_fmt" gz_fmt "$DEPS/src/gz_fmt/LICENSE.rst"
license_info "$DEPS/gz_fmt" gz_fmt "9.1.0" "MIT"
