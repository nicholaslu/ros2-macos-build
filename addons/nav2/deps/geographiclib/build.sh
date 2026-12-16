#!/usr/bin/env bash
# GeographicLib 2.3 (Ubuntu 24.04: libgeographiclib-dev 2.3), for robot_localization's navsat_transform.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/geographiclib/geographiclib/archive/refs/tags/r2.3.tar.gz \
  cb1135f1612da26bae0eea1e65d97272d2c2c1811f611a8202b08f1ec79c7881 GeographicLib-2.3.tar.gz)"
unpack "$tgz" "$DEPS/src/geographiclib"
cmake_install "$DEPS/src/geographiclib" "$DEPS/geographiclib" -DBUILD_SHARED_LIBS=ON -DBUILD_DOCUMENTATION=OFF \
  -DBUILD_MANPAGES=OFF -DBUILD_BOTH_LIBS=OFF -DEXAMPLEDIR=
# The exported CMake targets name the command-line tools in bin/ (CartConvert, GeoConvert, ...), so they stay.
rm -rf "${DEPS:?}/geographiclib/share/man" "${DEPS:?}/geographiclib/share/doc"
install_licenses "$DEPS/geographiclib" geographiclib "$DEPS/src/geographiclib/LICENSE.txt"
license_info "$DEPS/geographiclib" geographiclib "2.3" "MIT"
