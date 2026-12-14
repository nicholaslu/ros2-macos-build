#!/usr/bin/env bash
# GoogleTest 1.17.0 (Ubuntu 26.04: libgtest-dev, libgmock-dev 1.17.0). Lyrical's
# ament_find_gtest() is a plain find_package(GTest), and gtest_vendor no longer ships
# sources to build: packages that call it outside BUILD_TESTING (rviz_visual_testing_
# framework) and workspaces built on the prefix need the installed library. Static
# libraries with position-independent code, as Ubuntu's.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/google/googletest/releases/download/v1.17.0/googletest-1.17.0.tar.gz \
  65fab701d9829d38cb77c14acdc431d2108bfdbf8979e40eb8ae567edf10b27c)"
unpack "$tgz" "$DEPS/src/googletest"
cmake_install "$DEPS/src/googletest" "$DEPS/googletest" \
  -DBUILD_GMOCK=ON -DINSTALL_GTEST=ON -DBUILD_SHARED_LIBS=OFF \
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DCMAKE_CXX_STANDARD=17
install_licenses "$DEPS/googletest" googletest "$DEPS/src/googletest/LICENSE"
license_info "$DEPS/googletest" googletest 1.17.0 BSD-3-Clause
