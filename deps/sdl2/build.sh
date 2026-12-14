#!/usr/bin/env bash
# SDL2 2.0.20 (Ubuntu 22.04: libsdl2-dev 2.0.20), for joy (joystick_drivers).
#
# Built here rather than through sdl2_vendor's own ExternalProject: that downloads the same
# 2.0.20 while colcon runs (a network access in the middle of the build) and leaves a copy in
# the package's install space. With this prefix on CMAKE_PREFIX_PATH sdl2_vendor finds SDL2
# and installs nothing (colcon.meta), as on Ubuntu. Joystick, haptic, events and timers (what
# joy uses) are part of the default build; audio, the GPU backends and the tests are not needed.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/libsdl-org/SDL/releases/download/release-2.0.20/SDL2-2.0.20.tar.gz \
  c56aba1d7b5b0e7e999e4a7698c70b63a3394ff9704b5f6e1c57e0c16f04dd06)"
unpack "$tgz" "$DEPS/src/sdl2"
# 2.0.20 compiles with -Werror=declaration-after-statement, which current clang trips over
# in its own Cocoa sources.
sed -i '' 's/-Werror=declaration-after-statement/-Wno-declaration-after-statement/' "$DEPS/src/sdl2/CMakeLists.txt"
# The sdl2-config script has the install prefix written into it (the .pc and CMake files
# are relocated by make_relocatable); nothing here uses it.
sed -i '' '/install(PROGRAMS ${SDL2_BINARY_DIR}\/sdl2-config/d' "$DEPS/src/sdl2/CMakeLists.txt"
cmake_install "$DEPS/src/sdl2" "$DEPS/sdl2" \
  -DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_TEST=OFF -DSDL_TESTS=OFF -DSDL_INSTALL_TESTS=OFF \
  -DSDL_AUDIO=OFF -DSDL_OPENGLES=OFF -DSDL_VULKAN=OFF
# SDL's zlib licence, and those of the code it carries that is built into joystick and video support:
# HIDAPI (BSD or the original HIDAPI licence; its GPL-3 text is not shipped, the BSD one is chosen)
# and the yuv2rgb converters.
install_licenses "$DEPS/sdl2" sdl2 "$DEPS/src/sdl2/LICENSE.txt" "$DEPS/src/sdl2/src/hidapi/LICENSE.txt" \
  "$DEPS/src/sdl2/src/hidapi/LICENSE-bsd.txt" "$DEPS/src/sdl2/src/hidapi/LICENSE-orig.txt" \
  "$DEPS/src/sdl2/src/video/yuv2rgb/LICENSE"
license_info "$DEPS/sdl2" sdl2 2.0.20 "Zlib (HIDAPI: BSD-3-Clause or the original HIDAPI licence)"
