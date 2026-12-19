#!/usr/bin/env bash
# GDAL 3.8.4 (Ubuntu 24.04: libgdal-dev 3.8.4), for gz-common's geospatial component (heightmaps from
# DEM files), which gz-rendering requires. Minimal: no optional raster/vector drivers beyond the
# always-built ones plus GTiff (bundled libtiff and libgeotiff), on PROJ and the core's SQLite. No Python
# bindings or apps.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/OSGeo/gdal/releases/download/v3.8.4/gdal-3.8.4.tar.gz \
  c435a2ec08eca3d4c2bfe774081f8c433c00e56ee2f0f2f4f6494c2d078fcfb9 gdal-3.8.4.tar.gz)"
unpack "$tgz" "$DEPS/src/gdal"
sq="$ADDON_CORE/opt/sqlite3_vendor"
# cmake_install's steps, minus gdal-config (it names the install path). No PNG driver: its bundled libpng
# includes <fp.h>, which current SDKs lack, and DEMs do not come as PNG.
b="$DEPS/build/gdal"; rm -rf "$b" "$DEPS/gdal"
cmake -S "$DEPS/src/gdal" -B "$b" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$DEPS/gdal" \
  -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_NAME_DIR=@rpath -DCMAKE_OSX_ARCHITECTURES="$ARCH" \
  -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOSX_DEPLOYMENT_TARGET" -Wno-dev \
  -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF -DBUILD_APPS=OFF \
  -DBUILD_PYTHON_BINDINGS=OFF -DBUILD_JAVA_BINDINGS=OFF -DBUILD_CSHARP_BINDINGS=OFF \
  -DGDAL_BUILD_OPTIONAL_DRIVERS=OFF -DOGR_BUILD_OPTIONAL_DRIVERS=OFF -DGDAL_ENABLE_DRIVER_GTIFF=ON \
  -DGDAL_ENABLE_DRIVER_PNG=OFF -DGDAL_USE_PNG=OFF -DGDAL_USE_PNG_INTERNAL=OFF \
  -DGDAL_USE_EXTERNAL_LIBS=OFF -DGDAL_USE_INTERNAL_LIBS=ON -DGDAL_USE_ZLIB=ON -DGDAL_USE_ZLIB_INTERNAL=OFF \
  -DGDAL_USE_SQLITE3=OFF -DGDAL_USE_ICONV=ON \
  -DPROJ_DIR="$DEPS/proj/lib/cmake/proj" -DCMAKE_PREFIX_PATH="$DEPS/proj" > "$b.log" 2>&1 \
  || { tail -20 "$b.log"; exit 1; }
cmake --build "$b" --parallel "$JOBS" >> "$b.log" 2>&1 || { grep -E "error:" "$b.log" | head; exit 1; }
cmake --install "$b" > /dev/null && rm -rf "$b"
rm -rf "$DEPS/gdal/bin"
# GDAL_PREFIX is only GDAL's last-resort place for its data files; the header names the install path (and
# make_relocatable refuses that). GDAL finds its data (share/gdal: coordinate system and format tables) through
# GDAL_DATA, which the prefix's environment hook sets relative to the install prefix (share/macos_dep.dsv, read by
# tools/package.py).
sed -i '' 's|^#define GDAL_PREFIX ".*"|#define GDAL_PREFIX ""|' "$DEPS/gdal/include/cpl_config.h"
mkdir -p "$DEPS/gdal/share"
echo 'prepend-non-duplicate-if-exists;GDAL_DATA;share/gdal' > "$DEPS/gdal/share/macos_dep.dsv"
# Libs.private names the build's PROJ prefix and the SDK (static linking only): not wanted in a shipped .pc file.
sed -i '' '/^Libs\.private:/d' "$DEPS/gdal/lib/pkgconfig/gdal.pc"
strip_sdk_paths "$DEPS/gdal"
make_relocatable "$DEPS/gdal"
# GDAL builds its own copies of libtiff, libgeotiff, json-c, shapelib, minizip, giflib and others (GDAL_USE_INTERNAL_LIBS) into
# libgdal.dylib: the licence files of every directory of the source tree that has one (some of that code belongs to drivers
# not built here; PROVENANCE.TXT says where each piece comes from), under the path they have there.
lic=("$DEPS/src/gdal/LICENSE.TXT" "gdal-PROVENANCE.TXT=$DEPS/src/gdal/PROVENANCE.TXT")
while IFS= read -r f; do
  rel="${f#"$DEPS/src/gdal/"}"
  lic+=("bundled-${rel//\//_}=$f")
done < <(find "$DEPS/src/gdal" -mindepth 2 \( -iname 'COPYING*' -o -iname 'LICEN[CS]E*' -o -iname 'COPYRIGHT*' \) -type f \
          -not -path '*/autotest/*' -not -path '*/doc/*' -not -path '*/swig/*' -not -path '*/cmake/*' | LC_ALL=C sort)
install_licenses "$DEPS/gdal" gdal "${lic[@]}"
record_source "$DEPS/gdal" gdal https://github.com/OSGeo/gdal/releases/download/v3.8.4/gdal-3.8.4.tar.gz "$(shasum -a 256 "$tgz" | cut -d' ' -f1)" addons/gazebo/deps/gdal/build.sh
license_info "$DEPS/gdal" gdal "3.8.4" "MIT (with its bundled libtiff, libgeotiff and other third-party code under their own licences, see the texts)"
