#!/usr/bin/env bash
# PROJ 9.4.0 (Ubuntu 24.04: libproj-dev 9.4.0), required by GDAL. On the core's SQLite; no libtiff
# (grid files) or curl (network grids). proj.db is generated at build time with macOS's sqlite3 tool.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://download.osgeo.org/proj/proj-9.4.0.tar.gz \
  3643b19b1622fe6b2e3113bdb623969f5117984b39f173b4e3fb19a8833bd216 proj-9.4.0.tar.gz)"
unpack "$tgz" "$DEPS/src/proj"
sq="$ADDON_CORE/opt/sqlite3_vendor"
cmake_install "$DEPS/src/proj" "$DEPS/proj" -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF -DBUILD_APPS=OFF \
  -DENABLE_TIFF=OFF -DENABLE_CURL=OFF -DBUILD_PROJSYNC=OFF -DEMBED_PROJ_DATA_PATH=OFF \
  -DSQLite3_INCLUDE_DIR="$sq/include" -DSQLite3_LIBRARY="$sq/lib/libsqlite3.dylib" -DEXE_SQLITE3=/usr/bin/sqlite3
# PROJ finds proj.db (and its grids) through PROJ_DATA (EMBED_PROJ_DATA_PATH is off: no install path in the library):
# the prefix's environment hook sets it relative to the install prefix (share/macos_dep.dsv, read by tools/package.py).
mkdir -p "$DEPS/proj/share"
echo 'prepend-non-duplicate-if-exists;PROJ_DATA;share/proj' > "$DEPS/proj/share/macos_dep.dsv"
install_licenses "$DEPS/proj" proj "$DEPS/src/proj/COPYING"
license_info "$DEPS/proj" proj "9.4.0" "MIT (with its bundled geodesic code and nlohmann/json, both MIT, named in the source files)"
