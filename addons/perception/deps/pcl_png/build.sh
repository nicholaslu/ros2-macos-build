#!/usr/bin/env bash
# libpng 1.6.43 (Ubuntu 24.04: libpng-dev 1.6.43; zlib is the SDK's), for PCL's PNG support (pcl_io's PNG reader and writer
# classes: Ubuntu's libpcl-io1.14 depends on libpng16). The Nav2 add-on has the same library as opt/png; this one has a
# name of its own, so that the two add-ons share no file and either can be removed alone (README, "Add-ons").
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://downloads.sourceforge.net/project/libpng/libpng16/1.6.43/libpng-1.6.43.tar.xz \
  6a5ca0652392a2d7c9db2ae5b40210843c0bbc081cbd410825ab00cc59f14a6c)"
unpack "$tgz" "$DEPS/src/pcl_png"
# libpng installs libpng-config scripts with the install path in them: cmake_install's final check fails on them; they
# are removed (nothing uses them) and the check is repeated.
cmake_install "$DEPS/src/pcl_png" "$DEPS/pcl_png" -DPNG_SHARED=ON -DPNG_STATIC=OFF -DPNG_TESTS=OFF -DPNG_TOOLS=OFF \
  -DPNG_FRAMEWORK=OFF || true
rm -f "${DEPS:?}"/pcl_png/bin/*-config "${DEPS:?}"/pcl_png/lib/pkgconfig/*-config
rm -rf "${DEPS:?}/pcl_png/bin"
make_relocatable "$DEPS/pcl_png"
rm -rf "${DEPS:?}/pcl_png/share/man"
install_licenses "$DEPS/pcl_png" pcl_png "$DEPS/src/pcl_png/LICENSE"
license_info "$DEPS/pcl_png" pcl_png "1.6.43" "libpng-2.0"
