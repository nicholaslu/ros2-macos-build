#!/usr/bin/env bash
# Qt 5.15.19 (same version as Homebrew's qt@5), built from the official
# open-source submodule tarballs: qtbase, qtsvg, and QtUiTools from qttools
# (PySide2's QtUiTools module links it). Homebrew disables qt@5 on 2027-05-19.
#
# Qt's own bundled copies of zlib, libpng, libjpeg, FreeType, HarfBuzz and PCRE2
# are used; no D-Bus, ICU, glib or OpenSSL (QtNetwork uses SecureTransport).
source "$(dirname "$0")/../common.sh"
VER=5.15.19
URL="https://download.qt.io/archive/qt/5.15/$VER/submodules"
SRC="$DEPS/src/qt5"
BUILD="$DEPS/build/qt5"
PREFIX="$DEPS/qt5"

# Qt publishes only MD5 sums for the submodule tarballs (md5sums.txt next to
# them); these SHA-256 pins were recorded from downloads that matched those.
sha() {
  case $1 in
    qtbase) echo 51e91c73abacab81e64efd01bf95794e79c0e605ad80947a024769f0dd620a32 ;;
    qtsvg) echo cabc95fc12fa84c92e95f08660742a0ce297e6db3deadbefbe7fbec4769b8c13 ;;
    qttools) echo 2694af886130d63b8a42bcd138f4035fd8108273ebd16781f87300da352f1aa6 ;;
  esac
}
rm -rf "$SRC" "$BUILD" "$PREFIX"
mkdir -p "$SRC" "$BUILD"
for m in qtbase qtsvg qttools; do
  tgz="$(fetch "$URL/$m-everywhere-opensource-src-$VER.tar.xz" "$(sha $m)")"
  unpack "$tgz" "$SRC/$m"
done

# The macOS 27 SDK no longer has AGL.framework (deprecated since 10.9), and
# Qt's OpenGL configure test fails on its missing Headers directory. Qt 5.15
# does not use AGL; drop it from the mkspec.
perl -0pi -e 's# \\\n\s*/System/Library/Frameworks/AGL.framework/Headers/##; s/ -framework AGL//' \
  "$SRC/qtbase/mkspecs/common/mac.conf"
! grep -q AGL "$SRC/qtbase/mkspecs/common/mac.conf" || { echo "AGL patch did not apply" >&2; exit 1; }

mkdir -p "$BUILD/qtbase" && cd "$BUILD/qtbase"
# -no-pkg-config: never read .pc files (Homebrew's or anyone's).
# -qt-*: Qt's bundled third-party libraries instead of system/Homebrew ones.
# The default framework build is kept: QtCore.framework etc., as PySide2 and
# Homebrew's qt@5 have them.
"$SRC/qtbase/configure" -prefix "$PREFIX" \
  -opensource -confirm-license -release -shared -platform macx-clang -sdk macosx \
  -nomake examples -nomake tests -no-pkg-config \
  -qt-zlib -qt-libpng -qt-libjpeg -qt-freetype -qt-harfbuzz -qt-pcre \
  -no-glib -no-icu -no-dbus -no-openssl \
  QMAKE_APPLE_DEVICE_ARCHS="$ARCH" QMAKE_MACOSX_DEPLOYMENT_TARGET="$MACOSX_DEPLOYMENT_TARGET"
make -j"$JOBS"
make install
QMAKE="$PREFIX/bin/qmake"

mkdir -p "$BUILD/qtsvg" && cd "$BUILD/qtsvg"
"$QMAKE" "$SRC/qtsvg"
make -j"$JOBS" && make install

# From qttools only QtUiTools (a static library in Qt 5) and the header-only
# QtUiPlugin it needs. qmake runs at the top level first so module paths resolve
# and its stash file stays in the build tree, not in $HOME.
mkdir -p "$BUILD/qttools" && cd "$BUILD/qttools"
"$QMAKE" "$SRC/qttools"
for d in uiplugin uitools; do
  mkdir -p "src/designer/src/$d"
  (cd "src/designer/src/$d" && "$QMAKE" "$SRC/qttools/src/designer/src/$d" && make -j"$JOBS" && make install)
done

# .prl/.la files record build-time paths and are only read by qmake/libtool.
find "$PREFIX" \( -name "*.la" -o -name "*.prl" \) -delete
rm -rf "$BUILD"
make_relocatable "$PREFIX"

# Licence texts. Qt 5.15 is offered under LGPL-3.0, GPL-2.0 and GPL-3.0 (the LGPL text refers to the
# GPL-3 one, so both ship; LICENSE.GPL3-EXCEPT is the Qt GPL exception); not the commercial agreement
# or the documentation licence. Then, for the third-party code bundled in qtbase that is compiled on
# macOS with the -qt-* options above (and the other bundled code that is always built), the licence
# files and qt_attribution.json (which names the project, version, licence and copyright holder) of
# each directory of src/3rdparty.
for m in qtbase qtsvg qttools; do
  install_licenses "$PREFIX" qt5 "$SRC/$m"/LICENSE.{LGPL3,GPL3,GPL2,GPL3-EXCEPT}
done
install_licenses_in "$PREFIX" qt5 "$SRC/qtsvg/src/svg"
third=()
for d in double-conversion easing forkfd freebsd freetype harfbuzz-ng icc libjpeg libpng md4 md4c md5 pcre2 \
    rfc6234 sha1 sha3 sqlite tinycbor zlib; do
  third+=("$SRC/qtbase/src/3rdparty/$d")
done
install_licenses_in "$PREFIX" qt5 "${third[@]}"
license_info "$PREFIX" qt5 "$VER" "LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only (Qt; bundled third-party code: its own licences, see qt_attribution.json)"
"$QMAKE" -query QT_VERSION
