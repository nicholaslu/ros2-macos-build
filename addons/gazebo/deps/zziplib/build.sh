#!/usr/bin/env bash
# ZZIPlib 0.13.72 (Ubuntu 24.04: libzzip-dev 0.13.72), for OGRE-next's zip archives. zlib from the SDK.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/gdraheim/zziplib/archive/refs/tags/v0.13.72.tar.gz \
  93ef44bf1f1ea24fc66080426a469df82fa631d13ca3b2e4abaeab89538518dc zziplib-0.13.72.tar.gz)"
unpack "$tgz" "$DEPS/src/zziplib"
cmake_install "$DEPS/src/zziplib" "$DEPS/zziplib" -DBUILD_SHARED_LIBS=ON -DBUILD_STATIC_LIBS=OFF \
  -DZZIPTEST=OFF -DZZIPDOCS=OFF -DZZIPBINS=OFF -DZZIPSDL=OFF -DZZIPWRAP=OFF -DZZIPMMAPPED=OFF -DZZIPFSEEKO=OFF -DZZIP_TESTCVE=OFF
# The mmapped and fseeko variants are off; their .pc files are generated anyway, with a wrong prefix.
rm -f "$DEPS"/zziplib/lib/pkgconfig/zzip{mmapped,fseeko}.pc
install_licenses "$DEPS/zziplib" zziplib "$DEPS/src/zziplib/COPYING.LIB"
license_info "$DEPS/zziplib" zziplib "0.13.72" "LGPL-2.0-or-later OR MPL-1.1 (a shared library here)"
record_source "$DEPS/zziplib" zziplib https://github.com/gdraheim/zziplib/archive/refs/tags/v0.13.72.tar.gz 93ef44bf1f1ea24fc66080426a469df82fa631d13ca3b2e4abaeab89538518dc addons/gazebo/deps/zziplib/build.sh
