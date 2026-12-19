#!/usr/bin/env bash
# FFmpeg 6.1.1 (Ubuntu 24.04: 6.1.1), for gz-common's av component (gz-sim's video recorder), which gz-sim
# requires. LGPL-2.1+ only (no --enable-gpl/nonfree): FFmpeg's own codecs plus Apple's VideoToolbox
# (hardware H.264/HEVC). Nothing autodetected (it would find Homebrew's libraries), no programs or docs.
source "$(dirname "$0")/../../../common.sh"
txz="$(fetch https://ffmpeg.org/releases/ffmpeg-6.1.1.tar.xz \
  8684f4b00f94b85461884c3719382f1261f0d9eb3d59640a1f4ac0873616f968 ffmpeg-6.1.1.tar.xz)"
unpack "$txz" "$DEPS/src/ffmpeg"
prefix="$DEPS/ffmpeg"; rm -rf "$prefix"
cd "$DEPS/src/ffmpeg"
./configure --prefix="$prefix" --enable-shared --disable-static --disable-programs --disable-doc \
  --disable-autodetect --enable-videotoolbox --enable-audiotoolbox --enable-zlib \
  --install-name-dir=@rpath --cc=clang --cxx=clang++ \
  --extra-cflags="-mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" \
  --extra-ldflags="-mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" > "$DEPS/build/ffmpeg-configure.log" 2>&1 \
  || { tail -20 "$DEPS/build/ffmpeg-configure.log"; exit 1; }
# configure names the licence it ended up with: anything but plain LGPL (--enable-gpl, --enable-nonfree, a GPL
# library it found) is a failure here.
grep -q '^License: LGPL version 2.1 or later$' "$DEPS/build/ffmpeg-configure.log" \
  || { grep '^License:' "$DEPS/build/ffmpeg-configure.log" >&2; echo "FFmpeg is not configured as LGPL-2.1-or-later" >&2; exit 1; }
make -j"$JOBS" > "$DEPS/build/ffmpeg-build.log" 2>&1 || { grep -E "error" "$DEPS/build/ffmpeg-build.log" | head; exit 1; }
make install > /dev/null
# The examples name the install path in their Makefile; not needed.
rm -rf "$prefix/share/ffmpeg/examples"
make_relocatable "$prefix"
install_licenses "$prefix" ffmpeg "$DEPS/src/ffmpeg/COPYING.LGPLv2.1" "$DEPS/src/ffmpeg/LICENSE.md"
license_info "$prefix" ffmpeg "6.1.1" "LGPL-2.1-or-later (configured without GPL and nonfree parts; a shared library here)"
record_source "$prefix" ffmpeg https://ffmpeg.org/releases/ffmpeg-6.1.1.tar.xz 8684f4b00f94b85461884c3719382f1261f0d9eb3d59640a1f4ac0873616f968 addons/gazebo/deps/ffmpeg/build.sh "configure options in the script (LGPL build)"
