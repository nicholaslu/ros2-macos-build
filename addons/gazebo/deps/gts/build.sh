#!/usr/bin/env bash
# GTS 0.7.6 (Ubuntu 24.04: libgts-dev 0.7.6+darcs121130), GNU Triangulated Surface library, for
# gz-common's graphics (mesh CSG, triangulation of extruded polygons). Autotools, on GLib.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://downloads.sourceforge.net/project/gts/gts/0.7.6/gts-0.7.6.tar.gz \
  059c3e13e3e3b796d775ec9f96abdce8f2b3b5144df8514eda0cc12e13e8b81e gts-0.7.6.tar.gz)"
unpack "$tgz" "$DEPS/src/gts"
prefix="$DEPS/gts"; rm -rf "$prefix"
cd "$DEPS/src/gts"
# pkg-config is the build venv's (requirements-build.txt: pkgconf; the PATH here has no Homebrew); it only reads
# the GLib prefix.
[[ "$(command -v pkg-config)" == "$VENV/bin/pkg-config" ]] || { echo "pkg-config of $VENV is not first on PATH" >&2; exit 1; }
PKG_CONFIG_LIBDIR="$DEPS/glib/lib/pkgconfig:$DEPS/pcre2/lib/pkgconfig" CFLAGS="-O2 -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET -Wno-implicit-function-declaration -Wno-int-conversion" \
  ./configure --prefix="$prefix" --disable-static --enable-shared --disable-glibtest > "$DEPS/build/gts-configure.log" 2>&1 \
  || { tail -20 "$DEPS/build/gts-configure.log"; exit 1; }
# Only the library and its headers: the tools and examples are not needed.
make -C src -j"$JOBS" install > "$DEPS/build/gts-build.log" 2>&1 || { grep -E "error" "$DEPS/build/gts-build.log" | head; exit 1; }
mkdir -p "$prefix/lib/pkgconfig" && cp gts.pc "$prefix/lib/pkgconfig/"
# gts-config and the libtool archive name the install path; neither is needed.
rm -rf "${prefix:?}/bin" "${prefix:?}"/lib/*.la
fix_install_names "$prefix"
make_relocatable "$prefix"
install_licenses "$prefix" gts "$DEPS/src/gts/COPYING"
license_info "$prefix" gts "0.7.6" "LGPL-2.0-or-later (a shared library here)"
record_source "$prefix" gts https://downloads.sourceforge.net/project/gts/gts/0.7.6/gts-0.7.6.tar.gz 059c3e13e3e3b796d775ec9f96abdce8f2b3b5144df8514eda0cc12e13e8b81e addons/gazebo/deps/gts/build.sh
