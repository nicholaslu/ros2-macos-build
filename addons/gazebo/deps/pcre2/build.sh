#!/usr/bin/env bash
# PCRE2 10.42 (Ubuntu 24.04: libpcre2-dev 10.42), for GLib's GRegex. 8-bit library only.
source "$(dirname "$0")/../../../common.sh"
tbz="$(fetch https://github.com/PCRE2Project/pcre2/releases/download/pcre2-10.42/pcre2-10.42.tar.bz2 \
  8d36cd8cb6ea2a4c2bb358ff6411b0c788633a2a45dabbf1aeb4b701d1b5e840 pcre2-10.42.tar.bz2)"
unpack "$tbz" "$DEPS/src/pcre2"
# cmake_install's steps, minus the pcre2-config script and the HTML manual (they name the install path).
b="$DEPS/build/pcre2"; rm -rf "$b" "$DEPS/pcre2"
cmake -S "$DEPS/src/pcre2" -B "$b" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$DEPS/pcre2" \
  -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_NAME_DIR=@rpath -DCMAKE_OSX_ARCHITECTURES="$ARCH" \
  -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOSX_DEPLOYMENT_TARGET" -Wno-dev -DBUILD_SHARED_LIBS=ON -DBUILD_STATIC_LIBS=OFF \
  -DPCRE2_BUILD_PCRE2_8=ON -DPCRE2_BUILD_PCRE2_16=OFF -DPCRE2_BUILD_PCRE2_32=OFF -DPCRE2_BUILD_PCRE2GREP=OFF \
  -DPCRE2_BUILD_TESTS=OFF -DPCRE2_SUPPORT_JIT=ON > /dev/null
cmake --build "$b" --parallel "$JOBS" > /dev/null && cmake --install "$b" > /dev/null && rm -rf "$b"
rm -rf "$DEPS/pcre2/bin" "$DEPS/pcre2/share/doc" "$DEPS/pcre2/share/man"
make_relocatable "$DEPS/pcre2"
install_licenses "$DEPS/pcre2" pcre2 "$DEPS/src/pcre2/LICENCE"
license_info "$DEPS/pcre2" pcre2 "10.42" "BSD-3-Clause (with the PCRE2 exemption for binary distribution)"
