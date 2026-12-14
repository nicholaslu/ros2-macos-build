#!/usr/bin/env bash
# libtheora 1.1.1 (Ubuntu 22.04 and 24.04: libtheora-dev 1.1.1+dfsg.1), for
# theora_image_transport. Needs deps/ogg.
#
# The release is autotools only, and its 2009 config.guess does not know arm64 macOS
# (Debian runs autoreconf for the same reason): --build names the host as
# `arm-apple-darwin`, which that config.sub accepts. No assembly, examples or
# documentation; only the three libraries (theora, theoraenc, theoradec).
source "$(dirname "$0")/../common.sh"
txz="$(fetch https://downloads.xiph.org/releases/theora/libtheora-1.1.1.tar.xz \
  f36da409947aa2b3dcc6af0a8c2e3144bc19db2ed547d64e9171c59c66561c61)"
src="$DEPS/src/theora" build="$DEPS/build/theora" prefix="$DEPS/theora"
unpack "$txz" "$src"
rm -rf "$build" "$prefix" && mkdir -p "$build"
cd "$build"
export PKG_CONFIG_LIBDIR="$DEPS/ogg/lib/pkgconfig"
export CFLAGS="-O2 -arch $ARCH -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET -I$DEPS/ogg/include"
export LDFLAGS="-arch $ARCH -L$DEPS/ogg/lib"
"$src/configure" --build=arm-apple-darwin --prefix="$prefix" \
  --enable-shared --disable-static --disable-asm --disable-examples --disable-spec \
  --disable-doc --disable-oggtest --disable-vorbistest --disable-sdltest --with-ogg="$DEPS/ogg"
# libtheoraenc uses symbols of libtheoradec (th_comment_*, th_info_*), which an ELF linker
# leaves undefined in a shared library but Mach-O does not: link it against libtheoradec.
make -j"$JOBS" libtheoraenc_la_LIBADD=libtheoradec.la libtheoraenc_la_DEPENDENCIES=libtheoradec.la
make install
cd "$ROOT" && rm -rf "$build"
# libtool records the absolute install name; make it relocatable, and find libogg
# next to it in the package (opt/theora and opt/ogg are siblings).
for lib in "$prefix"/lib/lib*.dylib; do
  [[ -L "$lib" ]] && continue
  install_name_tool -id "@rpath/$(basename "$lib")" "$lib"
  for dep in $(otool -L "$lib" | awk 'NR>1 {print $1}' | grep "^$prefix/"); do
    install_name_tool -change "$dep" "@rpath/$(basename "$dep")" "$lib"
  done
  codesign -f -s - "$lib"
done
rm -f "$prefix"/lib/*.la
make_relocatable "$prefix"
install_licenses "$prefix" theora "$src/COPYING" "$src/LICENSE" "$src/AUTHORS"   # BSD-3-Clause (Xiph.Org)
license_info "$prefix" theora 1.1.1 BSD-3-Clause
