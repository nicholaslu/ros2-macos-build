#!/usr/bin/env bash
# tinyxml2 10.0.0 (Ubuntu 24.04: libtinyxml2-dev 10.0.0). Used by tinyxml2_vendor,
# Fast DDS, urdfdom, rviz.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/leethomason/tinyxml2/archive/refs/tags/10.0.0.tar.gz \
  3bdf15128ba16686e69bce256cc468e76c7b94ff2c7f391cc5ec09e40bff3839 tinyxml2-10.0.0.tar.gz)"
unpack "$tgz" "$DEPS/src/tinyxml2"
cmake_install "$DEPS/src/tinyxml2" "$DEPS/tinyxml2" \
  -DBUILD_SHARED_LIBS=ON -Dtinyxml2_BUILD_TESTING=OFF
install_licenses "$DEPS/tinyxml2" tinyxml2 "$DEPS/src/tinyxml2/LICENSE.txt"   # zlib licence
license_info "$DEPS/tinyxml2" tinyxml2 10.0.0 Zlib
