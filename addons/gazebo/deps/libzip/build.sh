#!/usr/bin/env bash
# libzip 1.7.3 (Ubuntu 24.04: libzip-dev 1.7.3), for gz-fuel-tools. zlib and bzip2 from the SDK; no
# OpenSSL/GnuTLS/mbedTLS (no encrypted archives), no lzma/zstd.
source "$(dirname "$0")/../../../common.sh"
txz="$(fetch https://libzip.org/download/libzip-1.7.3.tar.xz \
  a60473ffdb7b4260c08bfa19c2ccea0438edac11193c3afbbb1f17fbcf6c6132 libzip-1.7.3.tar.xz)"
unpack "$txz" "$DEPS/src/libzip"
cmake_install "$DEPS/src/libzip" "$DEPS/libzip" -DBUILD_SHARED_LIBS=ON -DENABLE_COMMONCRYPTO=OFF \
  -DENABLE_GNUTLS=OFF -DENABLE_MBEDTLS=OFF -DENABLE_OPENSSL=OFF -DENABLE_LZMA=OFF -DENABLE_ZSTD=OFF \
  -DBUILD_TOOLS=OFF -DBUILD_REGRESS=OFF -DBUILD_EXAMPLES=OFF -DBUILD_DOC=OFF
install_licenses "$DEPS/libzip" libzip "$DEPS/src/libzip/LICENSE"
license_info "$DEPS/libzip" libzip "1.7.3" "BSD-3-Clause"
