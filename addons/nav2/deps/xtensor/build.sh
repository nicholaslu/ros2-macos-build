#!/usr/bin/env bash
# xtl 0.7.7, xsimd 12.1.1 and xtensor 0.25.0 (Ubuntu 24.04: libxtensor-dev 0.25.0,
# libxsimd-dev 12.1.1, xtl 0.7.7), header-only, for nav2_mppi_controller. One prefix, as
# `apt install libxtensor-dev` puts them all in /usr. xtensor 0.25.0 asks for xsimd 11 when built
# with it; Ubuntu pairs it with xsimd 12.1.1, so it is configured without (XTENSOR_USE_XSIMD=OFF),
# and nav2_mppi_controller finds xsimd on its own.
source "$(dirname "$0")/../../../common.sh"
prefix="$DEPS/xtensor"
rm -rf "${prefix:?}"
for spec in "xtl 0.7.7 44fb99fbf5e56af5c43619fc8c29aa58e5fad18f3ba6e7d9c55c111b62df1fbb" \
            "xsimd 12.1.1 73f94a051278ef3da4533b691d31244d12074d5d71107473a9fd8d7be15f0110" \
            "xtensor 0.25.0 32d5d9fd23998c57e746c375a544edf544b74f0a18ad6bc3c38cbba968d5e6c7"; do
  read -r name ver sha <<< "$spec"
  tgz="$(fetch "https://github.com/xtensor-stack/$name/archive/refs/tags/$ver.tar.gz" "$sha" "$name-$ver.tar.gz")"
  unpack "$tgz" "$DEPS/src/$name"
  # Each finds the previous ones through the prefix being filled (cmake_install would wipe it).
  cmake -S "$DEPS/src/$name" -B "$DEPS/build/$name" -DCMAKE_INSTALL_PREFIX="$prefix" -DCMAKE_PREFIX_PATH="$prefix" \
    -DBUILD_TESTS=OFF -DCMAKE_INSTALL_LIBDIR=lib -DXTENSOR_USE_XSIMD=OFF -Wno-dev > /dev/null
  cmake --install "$DEPS/build/$name" > /dev/null
  rm -rf "${DEPS:?}/build/$name"
done
make_relocatable "$prefix"
install_licenses "$prefix" xtensor "$DEPS/src/xtl/LICENSE" "$DEPS/src/xsimd/LICENSE" "$DEPS/src/xtensor/LICENSE"
license_info "$prefix" xtensor "0.25.0 (xtl 0.7.7, xsimd 12.1.1)" "BSD-3-Clause"
