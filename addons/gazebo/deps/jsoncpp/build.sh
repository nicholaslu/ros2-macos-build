#!/usr/bin/env bash
# JsonCpp 1.9.5 (Ubuntu 24.04: libjsoncpp-dev 1.9.5), for gz-fuel-tools.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/open-source-parsers/jsoncpp/archive/refs/tags/1.9.5.tar.gz \
  f409856e5920c18d0c2fb85276e24ee607d2a09b5e7d5f0a371368903c275da2 jsoncpp-1.9.5.tar.gz)"
unpack "$tgz" "$DEPS/src/jsoncpp"
cmake_install "$DEPS/src/jsoncpp" "$DEPS/jsoncpp" -DBUILD_SHARED_LIBS=ON -DBUILD_STATIC_LIBS=OFF \
  -DBUILD_OBJECT_LIBS=OFF -DJSONCPP_WITH_TESTS=OFF -DJSONCPP_WITH_POST_BUILD_UNITTEST=OFF
install_licenses "$DEPS/jsoncpp" jsoncpp "$DEPS/src/jsoncpp/LICENSE"
license_info "$DEPS/jsoncpp" jsoncpp "1.9.5" "MIT"
