#!/usr/bin/env bash
# Zstandard 1.5.7 (Ubuntu 26.04: libzstd-dev 1.5.7). rosbag2's zstd compression and
# mcap_vendor link it through zstd_cmake_module; macOS has no libzstd in its SDK.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/facebook/zstd/releases/download/v1.5.7/zstd-1.5.7.tar.gz \
  eb33e51f49a15e023950cd7825ca74a4a2b43db8354825ac24fc1b7ee09e6fa3)"
unpack "$tgz" "$DEPS/src/zstd"
# The library only: no zstd/zstdmt/... programs, tests, or static library.
cmake_install "$DEPS/src/zstd/build/cmake" "$DEPS/zstd" \
  -DZSTD_BUILD_PROGRAMS=OFF -DZSTD_BUILD_TESTS=OFF -DZSTD_BUILD_CONTRIB=OFF \
  -DZSTD_BUILD_STATIC=OFF -DZSTD_BUILD_SHARED=ON
# Offered under BSD-3-Clause (LICENSE) or GPL-2.0 (COPYING).
install_licenses "$DEPS/zstd" zstd "$DEPS/src/zstd/LICENSE" "$DEPS/src/zstd/COPYING"
license_info "$DEPS/zstd" zstd 1.5.7 "BSD-3-Clause OR GPL-2.0-only"
