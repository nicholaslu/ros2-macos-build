#!/usr/bin/env bash
# FreeType 2.14.2 (Ubuntu 26.04: libfreetype-dev 2.14.2). OGRE's overlay (RViz)
# renders text with it. Lyrical's rviz_ogre_vendor no longer builds FreeType itself
# (it is a system package on Ubuntu), and macOS ships none.
#
# zlib comes from the SDK; no brotli, bzip2, libpng or HarfBuzz (nothing from Homebrew).
# The source is the repository's tag archive: download.savannah.gnu.org redirects to
# rotating mirrors, some of which are unreachable.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/freetype/freetype/archive/refs/tags/VER-2-14-2.tar.gz \
  bfb1eabd7833ee0b559f450a9a9de33337e89b7f2d6a03a556c08a5fb9f0607e freetype-2.14.2.tar.gz)"
unpack "$tgz" "$DEPS/src/freetype"
cmake_install "$DEPS/src/freetype" "$DEPS/freetype" \
  -DBUILD_SHARED_LIBS=ON \
  -DFT_REQUIRE_ZLIB=ON -DFT_DISABLE_BZIP2=ON -DFT_DISABLE_PNG=ON \
  -DFT_DISABLE_HARFBUZZ=ON -DFT_DISABLE_BROTLI=ON
# Offered under the FreeType License (FTL) or GPL-2.0; LICENSE.TXT explains the choice.
install_licenses "$DEPS/freetype" freetype "$DEPS/src/freetype/LICENSE.TXT" "$DEPS/src/freetype/docs/FTL.TXT" \
  "$DEPS/src/freetype/docs/GPLv2.TXT"
license_info "$DEPS/freetype" freetype 2.14.2 "FTL OR GPL-2.0-only"
