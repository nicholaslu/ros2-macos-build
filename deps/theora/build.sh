#!/usr/bin/env bash
# libtheora 1.2.0 (Ubuntu 26.04: libtheora-dev 1.2.0+dfsg-6), for theora_image_transport.
# Needs deps/ogg.
#
# The release is autotools only. No assembly, examples or documentation; only the three
# libraries (theora, theoraenc, theoradec).
source "$(dirname "$0")/../common.sh"
txz="$(fetch https://downloads.xiph.org/releases/theora/libtheora-1.2.0.tar.xz \
  ebdf77a8f5c0a8f7a9e42323844fa09502b34eb1d1fece7b5f54da41fe2122ec)"
src="$DEPS/src/theora" build="$DEPS/build/theora" prefix="$DEPS/theora"
unpack "$txz" "$src"
rm -rf "$build" "$prefix" && mkdir -p "$build"
cd "$build"
export PKG_CONFIG_LIBDIR="$DEPS/ogg/lib/pkgconfig"
export CFLAGS="-O2 -arch $ARCH -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET -I$DEPS/ogg/include"
export LDFLAGS="-arch $ARCH -L$DEPS/ogg/lib"
"$src/configure" --prefix="$prefix" \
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
rm -rf "$prefix/share/doc"   # RFC drafts and format notes that are installed despite --disable-doc
make_relocatable "$prefix"
# BSD-3-Clause (COPYING); LICENSE adds On2's statement about its patents.
install_licenses "$prefix" theora "$src/COPYING" "$src/LICENSE"
license_info "$prefix" theora 1.2.0 BSD-3-Clause
