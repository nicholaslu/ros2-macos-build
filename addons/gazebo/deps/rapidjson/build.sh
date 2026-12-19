#!/usr/bin/env bash
# RapidJSON 1.1.0 (Ubuntu 24.04: rapidjson-dev 1.1.0), header-only, for OGRE-next's HLMS JSON materials.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/Tencent/rapidjson/archive/refs/tags/v1.1.0.tar.gz \
  bf7ced29704a1e696fbccf2a2b4ea068e7774fa37f6d7dd4039d0787f8bed98e rapidjson-1.1.0.tar.gz)"
unpack "$tgz" "$DEPS/src/rapidjson"
rm -rf "$DEPS/rapidjson"; mkdir -p "$DEPS/rapidjson/include"
cp -R "$DEPS/src/rapidjson/include/rapidjson" "$DEPS/rapidjson/include/"
install_licenses "$DEPS/rapidjson" rapidjson "$DEPS/src/rapidjson/license.txt"
license_info "$DEPS/rapidjson" rapidjson "1.1.0" "MIT"
