#!/usr/bin/env bash
# nanoflann 1.5.4 (Ubuntu 24.04: libnanoflann-dev 1.5.4), header-only, for nav2_route.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/jlblancoc/nanoflann/archive/refs/tags/v1.5.4.tar.gz \
  a7f64d0bdff42614c561e52680b16de46c0edac9719f21f935c5e1f8b0654afc nanoflann-1.5.4.tar.gz)"
unpack "$tgz" "$DEPS/src/nanoflann"
cmake_install "$DEPS/src/nanoflann" "$DEPS/nanoflann" -DNANOFLANN_BUILD_EXAMPLES=OFF -DNANOFLANN_BUILD_TESTS=OFF
install_licenses "$DEPS/nanoflann" nanoflann "$DEPS/src/nanoflann/COPYING"
license_info "$DEPS/nanoflann" nanoflann "1.5.4" "BSD-2-Clause"
