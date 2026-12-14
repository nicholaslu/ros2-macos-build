#!/usr/bin/env bash
# Open Asset Import Library 6.0.4 (Ubuntu 26.04: libassimp-dev 6.0.4). RViz loads
# meshes with it. Lyrical's rviz repository no longer carries rviz_assimp_vendor (it is
# a system package on Ubuntu), and macOS ships none.
#
# zlib comes from the SDK (assimp's bundled one breaks on current SDKs); no -Werror, which
# newer Apple clang trips over; no tools, tests or samples.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/assimp/assimp/archive/refs/tags/v6.0.4.tar.gz \
  afa5487efdd285661afa842c85187cd8c541edad92e8d4aa85be4fca7476eccc assimp-6.0.4.tar.gz)"
unpack "$tgz" "$DEPS/src/assimp"
cmake_install "$DEPS/src/assimp" "$DEPS/assimp" \
  -DBUILD_SHARED_LIBS=ON -DASSIMP_BUILD_ZLIB=OFF -DASSIMP_WARNINGS_AS_ERRORS=OFF \
  -DASSIMP_BUILD_TESTS=OFF -DASSIMP_BUILD_ASSIMP_TOOLS=OFF -DASSIMP_BUILD_SAMPLES=OFF \
  -DASSIMP_INSTALL_PDB=OFF
# Assimp's own licence (3-clause BSD; it lists the bundled code), and the files of the bundled libraries
# that are compiled (contrib/: clipper, earcut-hpp, openddlparser, poly2tri, pugixml, rapidjson, zip; utf8cpp, unzip
# and stb carry their licence in their headers; draco and the USD importer are off).
c="$DEPS/src/assimp/contrib"
install_licenses "$DEPS/assimp" assimp "$DEPS/src/assimp/LICENSE" "$c/clipper/License.txt" "$c/earcut-hpp/LICENSE" \
  "$c/openddlparser/LICENSE" "$c/poly2tri/LICENSE" "$c/pugixml/LICENSE.md" "$c/rapidjson/license.txt" "$c/zip/UNLICENSE"
license_info "$DEPS/assimp" assimp 6.0.4 "BSD-3-Clause (bundled libraries: see LICENSE and the files here)"
