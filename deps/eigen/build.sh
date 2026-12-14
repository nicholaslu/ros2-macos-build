#!/usr/bin/env bash
# Eigen 3.4.0 (Ubuntu 24.04: libeigen3-dev 3.4.0). Header-only; installs the
# Eigen3 CMake config used through eigen3_cmake_module.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://gitlab.com/libeigen/eigen/-/archive/3.4.0/eigen-3.4.0.tar.gz \
  8586084f71f9bde545ee7fa6d00288b264a2b7ac3607b974e54d13e7162c1c72)"
unpack "$tgz" "$DEPS/src/eigen"
# Only the headers and the CMake/pkg-config files: no tests, docs, BLAS/LAPACK
# or the Fortran probe that would otherwise run.
cmake_install "$DEPS/src/eigen" "$DEPS/eigen" \
  -DBUILD_TESTING=OFF -DEIGEN_BUILD_DOC=OFF -DEIGEN_BUILD_PKGCONFIG=ON \
  -DCMAKE_Fortran_COMPILER=NOTFOUND -DEIGEN_TEST_NOQT=ON
# Mostly MPL-2.0; COPYING.README says which headers carry BSD, MINPACK or other terms.
install_licenses "$DEPS/eigen" eigen "$DEPS/src/eigen"/COPYING.*
# COPYING.README: "primarily MPL2"; some headers are BSD or LGPL-2.1 (-DEIGEN_MPL2_ONLY turns the latter into an error).
license_info "$DEPS/eigen" eigen 3.4.0 "MPL-2.0; some headers BSD-3-Clause, Apache-2.0, MINPACK or LGPL-2.1 (COPYING.README)"
