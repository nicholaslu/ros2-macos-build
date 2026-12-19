#!/usr/bin/env bash
# Protocol Buffers 3.21.12 (Ubuntu 24.04: libprotobuf-dev 3.21.12; no abseil before 22.x), for gz-msgs and
# everything that speaks gz-transport. protoc is a build tool here; libprotobuf is shipped.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/protocolbuffers/protobuf/releases/download/v21.12/protobuf-cpp-3.21.12.tar.gz \
  4eab9b524aa5913c6fffb20b2a8abf5ef7f95a80bc0701f3a6dbb4c607f73460 protobuf-cpp-3.21.12.tar.gz)"
unpack "$tgz" "$DEPS/src/protobuf"
cmake_install "$DEPS/src/protobuf" "$DEPS/protobuf" -DBUILD_SHARED_LIBS=ON -Dprotobuf_BUILD_TESTS=OFF \
  -Dprotobuf_BUILD_SHARED_LIBS=ON -Dprotobuf_WITH_ZLIB=ON -Dprotobuf_BUILD_LIBPROTOC=ON
install_licenses "$DEPS/protobuf" protobuf "$DEPS/src/protobuf/LICENSE"
license_info "$DEPS/protobuf" protobuf "3.21.12" "BSD-3-Clause"
