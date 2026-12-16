#!/usr/bin/env bash
# GraphicsMagick 1.3.42 with Magick++ (Ubuntu 24.04: libgraphicsmagick++1-dev 1.4+really1.3.42),
# for nav2_map_server's map_io. Formats: those GraphicsMagick has built in (PGM/PBM/PPM, BMP,
# TGA, ...) and PNG (opt/png). No JPEG, TIFF, lcms, FreeType, X11, no modules (one library),
# no OpenMP, quantum depth 16 as Ubuntu's.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://downloads.sourceforge.net/project/graphicsmagick/graphicsmagick/1.3.42/GraphicsMagick-1.3.42.tar.xz \
  484fccfd2b2faf6c2ba9151469ece5072bcb91ba4ed73e75ed3d8e46c759d557)"
png="$DEPS/png"
[[ -d "$png/include" ]] || { echo "build png first (addons/build_deps.sh nav2 png graphicsmagick)" >&2; exit 1; }
src="$DEPS/src/graphicsmagick" prefix="$DEPS/graphicsmagick"
unpack "$tgz" "$src"
rm -rf "${prefix:?}"
cd "$src" || exit 1
export CFLAGS="-O2 -arch $ARCH" CXXFLAGS="-O2 -arch $ARCH" CPPFLAGS="-I$png/include -I$png/include/libpng16" \
       LDFLAGS="-L$png/lib"
./configure --prefix="$prefix" --enable-shared --disable-static --disable-openmp --with-magick-plus-plus=yes \
  --with-quantum-depth=16 --without-modules --with-png=yes --with-zlib=yes --without-bzlib --without-jpeg \
  --without-jp2 --without-jbig --without-lcms --without-lcms2 --without-lzma --without-tiff --without-ttf \
  --without-webp --without-xml --without-x --without-zstd --without-wmf --without-dps --without-fpx \
  --without-gslib --without-perl --disable-dependency-tracking > "$DEPS/gm-configure.log" 2>&1 \
  || { tail -30 "$DEPS/gm-configure.log" >&2; exit 1; }
make -j"$JOBS" > "$DEPS/gm-make.log" 2>&1 || { tail -30 "$DEPS/gm-make.log" >&2; exit 1; }
make install > /dev/null
cd "$ROOT" || exit 1
fix_install_names "$prefix"
# libGraphicsMagick++ links libGraphicsMagick (same prefix), both link libpng (another one).
for lib in "$prefix"/lib/lib*.dylib; do
  [[ -L "$lib" ]] && continue
  while read -r dep; do install_name_tool -change "$dep" "@rpath/$(basename "$dep")" "$lib"; done \
    < <(otool -L "$lib" | awk -v p="$png/" 'NR>1 && index($1, p) == 1 {print $1}')
  codesign --force --sign - "$lib" > /dev/null 2>&1
done
# Libtool files and *-config scripts have the install path baked in; nothing uses them.
rm -f "${prefix:?}"/lib/*.la "${prefix:?}"/bin/*-config
rm -rf "${prefix:?}/share/man" "${prefix:?}/share/doc" "${prefix:?}/bin"
make_relocatable "$prefix"
rm -f "$DEPS/gm-configure.log" "$DEPS/gm-make.log"
install_licenses "$prefix" graphicsmagick "$src/Copyright.txt"
license_info "$prefix" graphicsmagick "1.3.42" "MIT (parts under other permissive licences, see Copyright.txt)"
