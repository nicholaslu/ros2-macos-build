#!/usr/bin/env bash
# GLib 2.80.0 (Ubuntu 24.04: libglib2.0-dev 2.80.0), only because GTS is written on it. meson and ninja
# are build tools from the venv (requirements-build.txt, pinned). Nothing is fetched by meson: it runs with
# --wrap-mode=nodownload, and the three things GLib's wraps would download are
#   - libffi: macOS's own (usr/include/ffi and usr/lib/libffi.tbd of the SDK, through a build-time libffi.pc), not shipped;
#   - libintl: GLib's proxy-libintl subproject (macOS has no gettext and NLS is off), from the tarball of the commit
#     the wrap's tag 0.4 names (c03e1a74b17fa7ec467e110130775409e4828a4c), by sha256;
#   - gvdb: the commit its wrap names (0854af0f...), by sha256 (compiled into libgio).
source "$(dirname "$0")/../../../common.sh"
txz="$(fetch https://download.gnome.org/sources/glib/2.80/glib-2.80.0.tar.xz \
  8228a92f92a412160b139ae68b6345bd28f24434a7b5af150ebe21ff587a561d glib-2.80.0.tar.xz)"
unpack "$txz" "$DEPS/src/glib"
prefix="$DEPS/glib"; rm -rf "$prefix" "$DEPS/build/glib"
sub="$DEPS/src/glib/subprojects"
libintl_commit=c03e1a74b17fa7ec467e110130775409e4828a4c
libintl_sha=b2be1569c4e6b0131a446d857665a192674d36185e2fa534614eece0b0ea70c3
gvdb_commit=0854af0fdb6d527a8d1999835ac2c5059976c210
gvdb_sha=08352e54e8216d9001820c627c62858585465b51dc557cc22f0f4770ed182ebd
unpack "$(fetch "https://github.com/frida/proxy-libintl/archive/$libintl_commit.tar.gz" "$libintl_sha" "proxy-libintl-$libintl_commit.tar.gz")" "$sub/proxy-libintl"
unpack "$(fetch "https://gitlab.gnome.org/GNOME/gvdb/-/archive/$gvdb_commit/gvdb-$gvdb_commit.tar.gz" "$gvdb_sha" "gvdb-$gvdb_commit.tar.gz")" "$sub/gvdb"
# libffi of the SDK, for pkg-config (the .pc is a build tool of this script, not shipped).
[[ -f "$SDKROOT/usr/include/ffi/ffi.h" && -f "$SDKROOT/usr/lib/libffi.tbd" ]] || { echo "the SDK has no libffi" >&2; exit 1; }
mkdir -p "$DEPS/build/glib-pc"
cat > "$DEPS/build/glib-pc/libffi.pc" <<PC
prefix=$SDKROOT/usr
Name: libffi
Description: libffi of macOS (the SDK's, /usr/lib/libffi.dylib at run time)
Version: 3.4
Libs: -L\${prefix}/lib -lffi
Cflags: -I\${prefix}/include/ffi
PC
export PKG_CONFIG_LIBDIR="$DEPS/pcre2/lib/pkgconfig:$DEPS/build/glib-pc"
"$VENV/bin/meson" setup --wrap-mode=nodownload "$DEPS/build/glib" "$DEPS/src/glib" --prefix="$prefix" --libdir=lib --buildtype=release \
  -Ddefault_library=shared -Dtests=false -Dintrospection=disabled -Dnls=disabled -Dman-pages=disabled \
  -Ddocumentation=false -Dlibmount=disabled -Dselinux=disabled -Dxattr=false -Dsysprof=disabled \
  -Dglib_debug=disabled -Ddtrace=false -Dsystemtap=false -Dlibelf=disabled -Doss_fuzz=disabled \
  -Dc_args="-mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" -Dobjc_args="-mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" \
  > "$DEPS/build/glib-setup.log" 2>&1 || { tail -30 "$DEPS/build/glib-setup.log"; exit 1; }
"$VENV/bin/ninja" -C "$DEPS/build/glib" -j"$JOBS" install > "$DEPS/build/glib-build.log" 2>&1 \
  || { grep -E "error|FAILED" "$DEPS/build/glib-build.log" | head -20; exit 1; }
# libgirepository is built whatever -Dintrospection says; nothing here uses it (checked below).
rm -f "$prefix"/lib/libgirepository-2.0* "$prefix/lib/pkgconfig/girepository-2.0.pc"
rm -rf "$prefix/include/girepository-2.0" "$prefix/include/glib-2.0/girepository" "$prefix/lib/girepository-1.0"
! grep -rl "girepository" "$prefix/lib/pkgconfig" || { echo "a .pc file of GLib still names girepository" >&2; exit 1; }
for f in "$prefix"/lib/*.dylib; do ! otool -L "$f" | grep -q girepository || { echo "$f links girepository" >&2; exit 1; }; done
# The tools (gdbus-codegen, glib-mkenums, ...) and the gdb helpers name the install path; only the libraries are needed.
rm -rf "$prefix/bin" "$prefix/share/gdb" "$prefix/share/glib-2.0/codegen" "$prefix/libexec"
fix_install_names "$prefix"
strip_sdk_paths "$prefix"
make_relocatable "$prefix"
# GLib itself, and what is inside its libraries: gvdb (in libgio), proxy-libintl (libintl.8.dylib, LGPL-2+ per its source
# files; COPYING is the LGPL-2). libffi is the system's and not shipped.
head -30 "$sub/proxy-libintl/libintl.c" | grep -qi "gnu lesser general public\|gnu library general public" || { echo "proxy-libintl: licence header changed, check it" >&2; exit 1; }
install_licenses "$prefix" glib "$DEPS/src/glib/LICENSES/LGPL-2.1-or-later.txt"
cp "$sub/proxy-libintl/COPYING" "$prefix/share/licenses/glib/proxy-libintl-COPYING.txt"
cp "$sub/gvdb/COPYING" "$prefix/share/licenses/glib/gvdb-COPYING.txt"
record_source "$prefix" glib https://download.gnome.org/sources/glib/2.80/glib-2.80.0.tar.xz 8228a92f92a412160b139ae68b6345bd28f24434a7b5af150ebe21ff587a561d addons/gazebo/deps/glib/build.sh
record_source "$prefix" glib "https://github.com/frida/proxy-libintl/archive/$libintl_commit.tar.gz" "$libintl_sha" addons/gazebo/deps/glib/build.sh "libintl.8.dylib (tag 0.4)"
record_source "$prefix" glib "https://gitlab.gnome.org/GNOME/gvdb/-/archive/$gvdb_commit/gvdb-$gvdb_commit.tar.gz" "$gvdb_sha" addons/gazebo/deps/glib/build.sh "gvdb, compiled into libgio"
license_info "$prefix" glib "2.80.0" "LGPL-2.1-or-later (a shared library here); libintl.8.dylib is proxy-libintl (LGPL-2.0-or-later), libgio contains gvdb (LGPL-2.1-or-later)"
