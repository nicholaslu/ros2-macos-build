#!/usr/bin/env bash
# {fmt} 9.1.0 (Ubuntu 24.04: libfmt-dev 9.1.0), for ros2_control (controller_interface, controller_manager,
# hardware_interface) and control_toolbox, which print with it. Static library off, shared on, as Ubuntu's.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/fmtlib/fmt/archive/refs/tags/9.1.0.tar.gz \
  5dea48d1fcddc3ec571ce2058e13910a0d4a6bab4cc09a809d8b1dd1c88ae6f2 fmt-9.1.0.tar.gz)"
unpack "$tgz" "$DEPS/src/fmt"
cmake_install "$DEPS/src/fmt" "$DEPS/fmt" -DBUILD_SHARED_LIBS=ON -DFMT_TEST=OFF -DFMT_DOC=OFF -DFMT_INSTALL=ON \
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON
install_licenses "$DEPS/fmt" fmt "$DEPS/src/fmt/LICENSE.rst"
license_info "$DEPS/fmt" fmt "9.1.0" "MIT"
