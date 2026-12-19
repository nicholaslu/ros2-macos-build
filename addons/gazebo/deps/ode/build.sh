#!/usr/bin/env bash
# ODE 0.16.2 (Ubuntu 24.04: libode-dev 0.16.2), for DART's collision-ode component, which gz-physics'
# dartsim plugin requires. Double precision, as Ubuntu builds it. Dual-licensed LGPL-2.1+ or BSD-3-Clause;
# used here under the BSD licence.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://bitbucket.org/odedevs/ode/downloads/ode-0.16.2.tar.gz \
  b26aebdcb015e2d89720ef48e0cb2e8a3ca77915f89d853893e7cc861f810f22 ode-0.16.2.tar.gz)"
unpack "$tgz" "$DEPS/src/ode"
# cmake_install's steps, minus the ode-config script (it names the install path).
b="$DEPS/build/ode"; rm -rf "$b" "$DEPS/ode"
cmake -S "$DEPS/src/ode" -B "$b" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$DEPS/ode" \
  -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_NAME_DIR=@rpath -DCMAKE_OSX_ARCHITECTURES="$ARCH" \
  -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOSX_DEPLOYMENT_TARGET" -Wno-dev -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DBUILD_SHARED_LIBS=ON -DODE_DOUBLE_PRECISION=ON -DODE_WITH_DEMOS=OFF -DODE_WITH_TESTS=OFF -DODE_WITH_OU=ON \
  -DCMAKE_SHARED_LINKER_FLAGS="-framework CoreServices" > /dev/null  # timer.cpp: Microseconds() on Apple
cmake --build "$b" --parallel "$JOBS" > /dev/null && cmake --install "$b" > /dev/null && rm -rf "$b"
rm -rf "$DEPS/ode/bin"
make_relocatable "$DEPS/ode"
install_licenses "$DEPS/ode" ode "$DEPS/src/ode/LICENSE-BSD.TXT" "$DEPS/src/ode/LICENSE.TXT" "$DEPS/src/ode/COPYING" \
  "$DEPS/src/ode/ou/LICENSE-LESSER.TXT" "$DEPS/src/ode/ou/LICENSE.TXT" "$DEPS/src/ode/ou/LICENSE-BSD.TXT" "$DEPS/src/ode/ou/LICENSE-ZLIB.TXT" \
  "$DEPS/src/ode/OPCODE/COPYING"
license_info "$DEPS/ode" ode "0.16.2" "LGPL-2.1-or-later OR BSD-3-Clause, at the recipient's choice (both texts ship); bundled in libode: OPCODE (the same terms) and ODER's Utilities Library (LGPL-3.0-or-later OR BSD OR zlib, at the recipient's choice; texts in ou-*)"
