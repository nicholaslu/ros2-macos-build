#!/usr/bin/env bash
# SDL2 2.32.10 (Ubuntu 26.04: libsdl2-dev 2.32.10), for joy (joystick_drivers).
#
# Built here rather than through sdl2_vendor's own ExternalProject: that downloads SDL
# while colcon runs (a network access in the middle of the build) and leaves a copy in the
# package's install space. With this prefix on CMAKE_PREFIX_PATH sdl2_vendor finds SDL2 and
# installs nothing (colcon.meta), as on Ubuntu. Joystick, haptic, events and timers (what
# joy uses) are part of the default build; audio, the GPU backends and the test programs
# are not needed.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/libsdl-org/SDL/releases/download/release-2.32.10/SDL2-2.32.10.tar.gz \
  5f5993c530f084535c65a6879e9b26ad441169b3e25d789d83287040a9ca5165)"
unpack "$tgz" "$DEPS/src/sdl2"
cmake_install "$DEPS/src/sdl2" "$DEPS/sdl2" \
  -DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_TEST=OFF -DSDL_TESTS=OFF -DSDL_INSTALL_TESTS=OFF \
  -DSDL_AUDIO=OFF -DSDL_OPENGLES=OFF -DSDL_VULKAN=OFF
install_licenses "$DEPS/sdl2" sdl2 "$DEPS/src/sdl2/LICENSE.txt"
license_info "$DEPS/sdl2" sdl2 2.32.10 Zlib
