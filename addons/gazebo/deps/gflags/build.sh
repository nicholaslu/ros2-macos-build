#!/usr/bin/env bash
# gflags 2.2.2 (Ubuntu 24.04: libgflags-dev 2.2.2), for gz-fuel-tools' and gz-launch's command lines.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/gflags/gflags/archive/refs/tags/v2.2.2.tar.gz \
  34af2f15cf7367513b352bdcd2493ab14ce43692d2dcd9dfc499492966c64dcf gflags-2.2.2.tar.gz)"
unpack "$tgz" "$DEPS/src/gflags"
cmake_install "$DEPS/src/gflags" "$DEPS/gflags" -DBUILD_SHARED_LIBS=ON -DBUILD_STATIC_LIBS=OFF \
  -DBUILD_TESTING=OFF -DREGISTER_INSTALL_PREFIX=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5
install_licenses "$DEPS/gflags" gflags "$DEPS/src/gflags/COPYING.txt"
license_info "$DEPS/gflags" gflags "2.2.2" "BSD-3-Clause"
