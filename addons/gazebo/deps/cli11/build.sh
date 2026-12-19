#!/usr/bin/env bash
# CLI11 2.4.1 (Ubuntu 24.04: libcli11-dev 2.4.1), header-only command-line parser, for ros_gz_sim.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/CLIUtils/CLI11/archive/refs/tags/v2.4.1.tar.gz \
  73b7ec52261ce8fe980a29df6b4ceb66243bb0b779451dbd3d014cfec9fdbb58 CLI11-2.4.1.tar.gz)"
unpack "$tgz" "$DEPS/src/cli11"
cmake_install "$DEPS/src/cli11" "$DEPS/cli11" -DCLI11_BUILD_TESTS=OFF -DCLI11_BUILD_EXAMPLES=OFF -DCLI11_BUILD_DOCS=OFF
install_licenses "$DEPS/cli11" cli11 "$DEPS/src/cli11/LICENSE"
license_info "$DEPS/cli11" cli11 "2.4.1" "BSD-3-Clause"
