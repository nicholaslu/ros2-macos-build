#!/usr/bin/env bash
# Qt 6.10.2 (the version Ubuntu 26.04 "resolute" ships), built from the official
# open-source submodule tarballs: qtbase, qtsvg (Svg, SvgWidgets) and, from qttools,
# only QtUiTools (rqt's loadUi() through PySide6's QUiLoader) with the QtUiPlugin
# header it needs.
#
# qtbase provides what rviz, rqt, python_qt_binding and qt_gui_cpp use: Core, Gui,
# Widgets, OpenGL + OpenGLWidgets (RViz's render window), Network, Xml, PrintSupport,
# Concurrent, Test. PySide6 is built from this subset (deps/pyside6).
#
# Qt's own bundled copies of zlib, libpng, libjpeg, FreeType, HarfBuzz, PCRE2 and
# the other third-party libraries are used; no D-Bus, ICU, glib or OpenSSL
# (QtNetwork uses SecureTransport).
source "$(dirname "$0")/../common.sh"
VER=6.10.2
URL="https://download.qt.io/archive/qt/6.10/$VER/submodules"
SRC="$DEPS/src/qt6"
BUILD="$DEPS/build/qt6"
PREFIX="$DEPS/qt6"

# Qt publishes only MD5 sums for the submodule tarballs (md5sums.txt next to
# them); these SHA-256 pins were recorded from downloads that matched those.
sha() {
  case $1 in
    qtbase) echo aeb78d29291a2b5fd53cb55950f8f5065b4978c25fb1d77f627d695ab9adf21e ;;
    qtsvg) echo f07ff80f38caf235187200345392ca7479445ddf49a36c3694cd52a735dad6e1 ;;
    qttools) echo 1e3d2c07c1fd76d2425c6eaeeaa62ffaff5f79210c4e1a5bc2a6a9db668d5b24 ;;
  esac
}
rm -rf "$SRC" "$BUILD" "$PREFIX"
mkdir -p "$SRC" "$BUILD"
for m in qtbase qtsvg qttools; do
  tgz="$(fetch "$URL/$m-everywhere-src-$VER.tar.xz" "$(sha $m)")"
  unpack "$tgz" "$SRC/$m"
done

# Xcode 27's clang reports __has_builtin(__yield) but declares the function only in
# <arm_acle.h>, so qyieldcpu.h (included by every Qt module) fails with
# -Wimplicit-function-declaration. Include the header it needs on arm64.
perl -0pi -e 's|(#include <QtCore/qtconfigmacros.h>\n)|$1\n#if defined(__aarch64__) && defined(__has_include)\n#  if __has_include(<arm_acle.h>)\n#    include <arm_acle.h>\n#  endif\n#endif\n|' \
  "$SRC/qtbase/src/corelib/thread/qyieldcpu.h"
grep -q arm_acle "$SRC/qtbase/src/corelib/thread/qyieldcpu.h" || { echo "arm_acle patch did not apply" >&2; exit 1; }

# CMake arguments every module gets: architecture and deployment target, and no
# Homebrew (deps/no-homebrew.cmake is also CMAKE_TOOLCHAIN_FILE in the environment).
# Qt has only been tested up to the macOS 26 SDK; this builds with the newer one.
CM_ARGS=(-DCMAKE_OSX_ARCHITECTURES="$ARCH" -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOSX_DEPLOYMENT_TARGET"
         -DQT_NO_APPLE_SDK_MAX_VERSION_CHECK=ON)

mkdir -p "$BUILD/qtbase" && cd "$BUILD/qtbase"
# -no-pkg-config: never read .pc files (Homebrew's or anyone's).
# -qt-*: Qt's bundled third-party libraries instead of system/Homebrew ones.
# The default framework build is kept: QtCore.framework etc., as PySide6 and
# Homebrew's qt have them.
"$SRC/qtbase/configure" -prefix "$PREFIX" \
  -opensource -confirm-license -release -shared -nomake examples -nomake tests \
  -no-pkg-config \
  -qt-zlib -qt-libpng -qt-libjpeg -qt-freetype -qt-harfbuzz -qt-pcre \
  -no-glib -no-icu -no-dbus -no-openssl -no-sql-sqlite \
  -- "${CM_ARGS[@]}"
cmake --build . --parallel "$JOBS"
cmake --install .

# Submodules, configured with Qt's own helper against the installed qtbase.
build_module() {  # build_module <name> [cmake args...]
  local m=$1; shift
  mkdir -p "$BUILD/$m" && cd "$BUILD/$m"
  "$PREFIX/bin/qt-configure-module" "$SRC/$m" -- "${CM_ARGS[@]}" "$@"
  cmake --build . --parallel "$JOBS"
  cmake --install .
}
build_module qtsvg
# qttools: QtUiTools and QtUiPlugin only (built whenever Widgets is there); none of
# the applications (Designer, Linguist, Assistant, ...) and not qdoc (needs clang).
build_module qttools \
  -DFEATURE_assistant=OFF -DFEATURE_designer=OFF -DFEATURE_linguist=OFF \
  -DFEATURE_pixeltool=OFF -DFEATURE_distancefieldgenerator=OFF -DFEATURE_kmap2qmap=OFF \
  -DFEATURE_qdbus=OFF -DFEATURE_qtdiag=OFF -DFEATURE_qtplugininfo=OFF -DFEATURE_qev=OFF \
  -DFEATURE_qtattributionsscanner=OFF -DFEATURE_qdoc=OFF -DFEATURE_clang=OFF

# Qt's own CMake config files are already relative to their location; .prl/.la
# files record build-time paths and are only read by qmake/libtool.
find "$PREFIX" \( -name "*.la" -o -name "*.prl" \) -delete
# The SPDX SBOMs list the build directories and the install path; nothing reads them.
rm -rf "$PREFIX/sbom"
# What is only for building further Qt modules or cross-compiling with Qt's own wrappers
# records the build machine's paths (the venv's cmake, the source tree) or mentions
# Homebrew, and is not needed to build against Qt: the qt-cmake wrappers, the
# BuildInternals package and repo helpers, the toolchain file, and qmake's .pri files for
# the bundled third-party libraries.
rm -f "$PREFIX"/bin/qt-cmake "$PREFIX"/bin/qt-cmake-create "$PREFIX"/libexec/qt-cmake-private \
      "$PREFIX"/lib/cmake/Qt6/qt.toolchain.cmake "$PREFIX"/lib/cmake/Qt6/QtBuildRepoHelpers.cmake \
      "$PREFIX"/mkspecs/modules/qt_ext_*.pri
rm -rf "$PREFIX"/lib/cmake/Qt6BuildInternals
cd "$ROOT"
rm -rf "$BUILD"
make_relocatable "$PREFIX"

# Licence texts. Qt 6 keeps them in LICENSES/ (SPDX-named files, REUSE layout): all of qtbase's but the
# commercial agreement (Qt is offered under LGPL-3.0, GPL-2.0 and GPL-3.0; the others are the licences of
# the bundled third-party code and of individual files), which covers qtsvg and qttools too (their
# LICENSES/ are subsets). Then the licence files and qt_attribution.json (project, version, licence and
# copyright holder) of the bundled libraries in qtbase/src/3rdparty that this configuration compiles
# (-qt-zlib/-qt-libpng/-qt-libjpeg/-qt-freetype/-qt-harfbuzz/-qt-pcre, no SQLite) on macOS.
lic=()
for f in "$SRC/qtbase/LICENSES"/*.txt; do
  [[ $f == */LicenseRef-Qt-Commercial.txt ]] || lic+=("$f")
done
install_licenses "$PREFIX" qt6 "${lic[@]}"
third=()
for d in blake2 double-conversion easing emoji-segmenter forkfd freetype harfbuzz-ng icc libjpeg libpng libpsl \
    md4 md4c md5 pcre2 rfc6234 sha1 sha3 siphash tinycbor zlib; do
  third+=("$SRC/qtbase/src/3rdparty/$d")
done
install_licenses_in "$PREFIX" qt6 "${third[@]}"
license_info "$PREFIX" qt6 "$VER" "LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only (Qt; bundled third-party code: its own licences, see LICENSES/ and qt_attribution.json)"
"$PREFIX/bin/qtpaths6" --qt-version 2> /dev/null || ls "$PREFIX/bin"
