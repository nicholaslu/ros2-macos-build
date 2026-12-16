#!/usr/bin/env bash
# oneTBB 2021.11.0 (Ubuntu 24.04: libtbb-dev 2021.11.0) for karto_sdk / slam_toolbox.
# Not on the task's list: slam_toolbox's package.xml needs it.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/oneapi-src/oneTBB/archive/refs/tags/v2021.11.0.tar.gz \
  782ce0cab62df9ea125cdea253a50534862b563f1d85d4cda7ad4e77550ac363 oneTBB-2021.11.0.tar.gz)"
unpack "$tgz" "$DEPS/src/tbb"
cmake_install "$DEPS/src/tbb" "$DEPS/tbb" -DTBB_TEST=OFF -DTBB_STRICT=OFF -DTBB_EXAMPLES=OFF -DBUILD_SHARED_LIBS=ON
install_licenses "$DEPS/tbb" tbb "$DEPS/src/tbb/LICENSE.txt"
license_info "$DEPS/tbb" tbb "2021.11.0" "Apache-2.0"
