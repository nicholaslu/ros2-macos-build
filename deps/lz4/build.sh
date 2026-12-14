#!/usr/bin/env bash
# LZ4 1.10.0 (Ubuntu 26.04: liblz4-dev 1.10.0). mcap_vendor (rosbag2's MCAP storage)
# links it through lz4_cmake_module; macOS has no liblz4 in its SDK.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/lz4/lz4/archive/refs/tags/v1.10.0.tar.gz \
  537512904744b35e232912055ccf8ec66d768639ff3abe5788d90d792ec5f48b lz4-1.10.0.tar.gz)"
unpack "$tgz" "$DEPS/src/lz4"
cmake_install "$DEPS/src/lz4/build/cmake" "$DEPS/lz4" \
  -DBUILD_SHARED_LIBS=ON -DBUILD_STATIC_LIBS=OFF -DLZ4_BUILD_CLI=OFF -DLZ4_BUILD_LEGACY_LZ4C=OFF
# The library (lib/) is BSD-2-Clause; the programs in programs/ are GPL-2.0 and are not built. LICENSE has both.
install_licenses "$DEPS/lz4" lz4 "$DEPS/src/lz4/LICENSE"
license_info "$DEPS/lz4" lz4 1.10.0 "BSD-2-Clause (library; the GPL-2.0 programs are not built)"
