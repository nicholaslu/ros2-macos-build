#!/usr/bin/env bash
# libzmq 4.3.5 and cppzmq 4.10.0 (Ubuntu 24.04: libzmq3-dev 4.3.5, cppzmq-dev 4.10.0), for gz-transport.
# libzmq without libsodium (no CURVE).
#
# The Nav2 add-on ships the same libraries as opt/zeromq (BehaviorTree.CPP). An add-on never overwrites another's
# files and neither may need the other, so this prefix has its own name: opt/gz_zeromq, with its own
# pseudo-package gz_zeromq_macos_dep. (Two copies of libzmq.5.dylib in one process are separate images: two-level
# namespaces keep their symbols apart.)
source "$(dirname "$0")/../../../common.sh"
zmq="$(fetch https://github.com/zeromq/libzmq/releases/download/v4.3.5/zeromq-4.3.5.tar.gz \
  6653ef5910f17954861fe72332e68b03ca6e4d9c7160eb3a8de5a5a913bfab43)"
cpp="$(fetch https://github.com/zeromq/cppzmq/archive/refs/tags/v4.10.0.tar.gz \
  c81c81bba8a7644c84932225f018b5088743a22999c6d82a2b5f5cd1e6942b74 cppzmq-4.10.0.tar.gz)"
unpack "$zmq" "$DEPS/src/gz_zeromq"
unpack "$cpp" "$DEPS/src/gz_cppzmq"
prefix="$DEPS/gz_zeromq"
cmake_install "$DEPS/src/gz_zeromq" "$prefix" -DBUILD_SHARED=ON -DBUILD_STATIC=OFF -DBUILD_TESTS=OFF \
  -DENABLE_CURVE=OFF -DWITH_LIBSODIUM=OFF -DWITH_DOCS=OFF -DENABLE_DRAFTS=OFF \
  -DWITH_PERF_TOOL=OFF -DENABLE_CPACK=OFF
# cppzmq is header-only and finds libzmq as a CMake package: install it into the same prefix.
cmake -S "$DEPS/src/gz_cppzmq" -B "$DEPS/build/gz_cppzmq" -DCMAKE_INSTALL_PREFIX="$prefix" -DCPPZMQ_BUILD_TESTS=OFF \
  -DCMAKE_PREFIX_PATH="$prefix" -DCMAKE_INSTALL_LIBDIR=lib -Wno-dev > /dev/null
cmake --install "$DEPS/build/gz_cppzmq" > /dev/null
rm -rf "$DEPS/build/gz_cppzmq"
make_relocatable "$prefix"
install_licenses "$prefix" gz_zeromq "$DEPS/src/gz_zeromq/LICENSE" "$DEPS/src/gz_cppzmq/LICENSE"
license_info "$prefix" gz_zeromq "4.3.5 (cppzmq 4.10.0)" "MPL-2.0 (libzmq), MIT (cppzmq)"
