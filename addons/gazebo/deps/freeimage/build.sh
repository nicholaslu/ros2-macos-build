#!/usr/bin/env bash
# FreeImage 3.18.0 (Ubuntu 24.04: libfreeimage-dev 3.18.0), for gz-common's graphics (images, heightmaps)
# and OGRE-next's image codecs. Built with its bundled codecs (as upstream ships them; Ubuntu links system
# ones), as a static archive by Makefile.gnu, then linked into one dylib here (Makefile.gnu's link line is
# GNU ld's). Fixes for current Clang as Homebrew applies them.
source "$(dirname "$0")/../../../common.sh"
zip="$(fetch https://downloads.sourceforge.net/project/freeimage/Source%20Distribution/3.18.0/FreeImage3180.zip \
  f41379682f9ada94ea7b34fe86bf9ee00935a3147be41b6569c9605a53e438fd FreeImage3180.zip)"
src="$DEPS/src/freeimage"; rm -rf "$src"; mkdir -p "$src"
unzip -q "$zip" -d "$src.tmp" && mv "$src.tmp"/FreeImage/* "$src"/ && rm -rf "$src.tmp"
cd "$src"
sed -i '' 's|<fp.h>|<math.h>|' Source/LibPNG/pngpriv.h
sed -i '' 's|#        define fdopen(fd,mode) NULL /\* No fdopen() \*/|#if !defined(__APPLE__)\n#  define fdopen(fd,mode) NULL\n#endif|' Source/ZLib/zutil.h
flags="-O3 -fPIC -fexceptions -fvisibility=hidden -DPNG_ARM_NEON_OPT=0 -DDISABLE_PERF_MEASUREMENT -D__ANSI__ \
  -Wno-implicit-function-declaration -Wno-deprecated-non-prototype -Wno-int-conversion -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET"
# Through the environment: Makefile.gnu appends its include paths to CFLAGS/CXXFLAGS (a command-line
# assignment would replace them).
CC=clang CXX=clang++ CFLAGS="$flags" CXXFLAGS="$flags -std=c++14 -Wno-register -Wno-c++11-narrowing" \
  make -f Makefile.gnu -j"$JOBS" libfreeimage.a > "$DEPS/build/freeimage.log" 2>&1 \
  || { tail -30 "$DEPS/build/freeimage.log"; exit 1; }
prefix="$DEPS/freeimage"; rm -rf "$prefix"; mkdir -p "$prefix/lib" "$prefix/include"
clang++ -dynamiclib -o "$prefix/lib/libfreeimage.3.dylib" -Wl,-all_load libfreeimage.a \
  -install_name @rpath/libfreeimage.3.dylib -compatibility_version 3 -current_version 3.18.0 \
  -mmacosx-version-min="$MACOSX_DEPLOYMENT_TARGET"
ln -sf libfreeimage.3.dylib "$prefix/lib/libfreeimage.dylib"
cp Source/FreeImage.h "$prefix/include/"
# FreeImage is offered, and passed on, under the GPL-2.0, the GPL-3.0 or the FreeImage Public License (FIPL) 1.0, at the
# recipient's choice (all three texts ship). LibRaw inside it is LGPL-2.1 or CDDL-1.0, also at the recipient's choice. The codecs below are bundled in
# the library (upstream's choice; Ubuntu links system libraries instead), each under its own licence.
install_licenses "$prefix" freeimage "$src/license-fi.txt" "$src/license-gplv2.txt" "$src/license-gplv3.txt" \
  LibJPEG-README="$src/Source/LibJPEG/README" LibPNG-LICENSE="$src/Source/LibPNG/LICENSE" \
  LibOpenJPEG-LICENSE="$src/Source/LibOpenJPEG/LICENSE" LibWebP-COPYING="$src/Source/LibWebP/COPYING" \
  LibJXR-LICENCE="$src/Source/LibJXR/LICENCE" LibRawLite-LICENSE.CDDL="$src/Source/LibRawLite/LICENSE.CDDL" \
  LibRawLite-LICENSE.LGPL="$src/Source/LibRawLite/LICENSE.LGPL" LibRawLite-COPYRIGHT="$src/Source/LibRawLite/COPYRIGHT" \
  OpenEXR-COPYING="$src/Source/OpenEXR/Copyrights/openexr/COPYING" OpenEXR-LICENSE="$src/Source/OpenEXR/Copyrights/openexr/LICENSE" \
  ilmbase-LICENSE="$src/Source/OpenEXR/Copyrights/ilmbase/LICENSE" ZLib-README="$src/Source/ZLib/README" \
  LibTIFF4-tiff.h="$src/Source/LibTIFF4/tiff.h"
license_info "$prefix" freeimage "3.18.0" "GPL-2.0-only OR GPL-3.0-only OR FreeImage Public License 1.0, at the recipient's choice; bundled codecs: libjpeg (IJG), libpng, zlib, libtiff, OpenEXR (BSD-3-Clause), OpenJPEG (BSD-2-Clause), libwebp (BSD-3-Clause), LibJXR (BSD-2-Clause), LibRaw (LGPL-2.1 OR CDDL-1.0, at the recipient's choice)"
record_source "$prefix" freeimage https://downloads.sourceforge.net/project/freeimage/Source%20Distribution/3.18.0/FreeImage3180.zip f41379682f9ada94ea7b34fe86bf9ee00935a3147be41b6569c9605a53e438fd addons/gazebo/deps/freeimage/build.sh "with the bundled LibRaw (LGPL-2.1 or CDDL-1.0) and the other codecs of that source tree"
