#!/usr/bin/env bash
# LLVM's OpenMP runtime 21.1.8, the release of the Apple Clang that builds this (Xcode 27: Apple clang 21.0.0): the compiler
# emits calls into the runtime (__kmpc_dispatch_deinit, since LLVM 19) that an older libomp lacks (Ubuntu 24.04's libomp-dev is
# LLVM 18, and its PCL libraries link GCC's libgomp, which the macOS toolchain has no counterpart of): Apple Clang compiles `#pragma omp` with -Xpreprocessor -fopenmp but ships no runtime
# and no omp.h. The runtime ships as opt/pcl_openmp/lib/libomp.dylib with omp.h, for PCL's parallel classes (the *OMP
# features, VoxelGrid, ... ) and for the user's code that uses PCL's OpenMP classes. Apache-2.0 with LLVM exceptions.
#
# Only libomp: no offloading (libomptarget), no OMPT tools or OMPD debugging library, no aliases (libgomp.dylib,
# libiomp5.dylib: a program linked to libomp must not be confused with one linked to Intel's).
#
# Two OpenMP runtimes in one process (pip's PyTorch and scikit-learn each bring a libomp.dylib) can abort: the add-on's
# README says what happens and what to do.
source "$(dirname "$0")/../../../common.sh"
VERSION=21.1.8
base=https://github.com/llvm/llvm-project/releases/download/llvmorg-$VERSION
txz="$(fetch $base/openmp-$VERSION.src.tar.xz 856b023748b41ac7b2c83fd8e9f765ff48a4df2fe6777d2811ef7c7ed8f2f977)"
cmk="$(fetch $base/cmake-$VERSION.src.tar.xz 85735f20fd8c81ecb0a09abb0c267018475420e93b65050cc5b7634eab744de9)"
# The runtime's CMake files expect LLVM's shared CMake modules at ../cmake of the openmp directory, as in the monorepo.
rm -rf "$DEPS/src/llvm"
unpack "$txz" "$DEPS/src/llvm/openmp"
unpack "$cmk" "$DEPS/src/llvm/cmake"
prefix="$DEPS/pcl_openmp"
cmake_install "$DEPS/src/llvm/openmp" "$prefix" -DOPENMP_STANDALONE_BUILD=ON \
  -DLIBOMP_ENABLE_SHARED=ON -DLIBOMP_INSTALL_ALIASES=OFF -DLIBOMP_OMPT_SUPPORT=OFF -DLIBOMP_OMPD_SUPPORT=OFF \
  -DLIBOMP_USE_HWLOC=OFF -DLIBOMP_FORTRAN_MODULES=OFF \
  -DOPENMP_ENABLE_LIBOMPTARGET=OFF -DOPENMP_ENABLE_OMPT_TOOLS=OFF -DOPENMP_ENABLE_LIBOMP_PROFILING=OFF \
  -DOPENMP_LIBDIR_SUFFIX="" -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ -DCMAKE_POLICY_VERSION_MINIMUM=3.5
fix_install_names "$prefix"
# The runtime bundles Intel's ITT notify stubs (BSD-3-Clause or GPL-2.0, at the recipient's choice; its own LICENSE.txt).
install_licenses "$prefix" pcl_openmp "$DEPS/src/llvm/openmp/LICENSE.TXT" "$DEPS/src/llvm/openmp/CREDITS.txt" \
  "ittnotify-LICENSE.txt=$DEPS/src/llvm/openmp/runtime/src/thirdparty/ittnotify/LICENSE.txt"
license_info "$prefix" pcl_openmp "$VERSION" "Apache-2.0 WITH LLVM-exception (the runtime's bundled ITT notify code: BSD-3-Clause OR GPL-2.0-only, see the texts)"
