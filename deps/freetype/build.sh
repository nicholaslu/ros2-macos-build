#!/usr/bin/env bash
# FreeType 2.14.2 (Ubuntu 26.04: libfreetype-dev 2.14.2). OGRE's overlay (RViz)
# renders text with it. Lyrical's rviz_ogre_vendor no longer builds FreeType itself
# (it is a system package on Ubuntu), and macOS ships none.
#
# zlib comes from the SDK; no brotli, bzip2, libpng or HarfBuzz (nothing from Homebrew).
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://download.savannah.gnu.org/releases/freetype/freetype-2.14.2.tar.xz \
  4b62dcab4c920a1a860369933221814362e699e26f55792516d671e6ff55b5e1)"
unpack "$tgz" "$DEPS/src/freetype"
cmake_install "$DEPS/src/freetype" "$DEPS/freetype" \
  -DBUILD_SHARED_LIBS=ON \
  -DFT_REQUIRE_ZLIB=ON -DFT_DISABLE_BZIP2=ON -DFT_DISABLE_PNG=ON \
  -DFT_DISABLE_HARFBUZZ=ON -DFT_DISABLE_BROTLI=ON
