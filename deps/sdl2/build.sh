#!/usr/bin/env bash
# SDL2 2.30.0 (Ubuntu 24.04: libsdl2-dev 2.30.0), for joy (joystick_drivers).
#
# Built here rather than through sdl2_vendor's own ExternalProject: that downloads SDL
# 2.0.20 while colcon runs (a network access in the middle of the build, and a release
# older than the current SDKs), and leaves a copy in the package's install space. With
# this prefix on CMAKE_PREFIX_PATH sdl2_vendor finds SDL2 and installs nothing
# (colcon.meta), as on Ubuntu. Joystick, haptic, events and timers (what joy uses) are
# part of the default build; audio, the GPU backends and the test programs are not needed.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/libsdl-org/SDL/releases/download/release-2.30.0/SDL2-2.30.0.tar.gz \
  36e2e41557e0fa4a1519315c0f5958a87ccb27e25c51776beb6f1239526447b0)"
unpack "$tgz" "$DEPS/src/sdl2"
cmake_install "$DEPS/src/sdl2" "$DEPS/sdl2" \
  -DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_TEST=OFF -DSDL_TESTS=OFF -DSDL_INSTALL_TESTS=OFF \
  -DSDL_AUDIO=OFF -DSDL_OPENGLES=OFF -DSDL_VULKAN=OFF
# SDL's zlib licence, and those of the code it carries that is built into joystick and video support:
# HIDAPI (BSD or the original HIDAPI licence; its GPL-3 text is not shipped, the BSD one is chosen)
# and the yuv2rgb converters.
install_licenses "$DEPS/sdl2" sdl2 "$DEPS/src/sdl2/LICENSE.txt" "$DEPS/src/sdl2/src/hidapi/LICENSE.txt" \
  "$DEPS/src/sdl2/src/hidapi/LICENSE-bsd.txt" "$DEPS/src/sdl2/src/hidapi/LICENSE-orig.txt" \
  "$DEPS/src/sdl2/src/video/yuv2rgb/LICENSE"
license_info "$DEPS/sdl2" sdl2 2.30.0 "Zlib (HIDAPI: BSD-3-Clause or the original HIDAPI licence)"
