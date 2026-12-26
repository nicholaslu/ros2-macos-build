#!/usr/bin/env bash
# tl::expected 1.1.0 (Ubuntu 24.04: libexpected-dev 1.1.0), header-only, as the CMake package `tl-expected`: RSL and
# control_toolbox find it by that name (the ROS `tl_expected` package of cpp_polyfills is a separate copy, an ament
# package under another name, which generate_parameter_library uses).
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/TartanLlama/expected/archive/refs/tags/v1.1.0.tar.gz \
  1db357f46dd2b24447156aaf970c4c40a793ef12a8a9c2ad9e096d9801368df6 expected-1.1.0.tar.gz)"
unpack "$tgz" "$DEPS/src/expected"
cmake_install "$DEPS/src/expected" "$DEPS/expected" -DEXPECTED_BUILD_TESTS=OFF -DEXPECTED_BUILD_PACKAGE_DEB=OFF
install_licenses "$DEPS/expected" expected "$DEPS/src/expected/COPYING"
license_info "$DEPS/expected" expected "1.1.0" "CC0-1.0"
