#!/usr/bin/env bash
# Ceres Solver 2.2.0 (Ubuntu 24.04: libceres-dev 2.2.0) with SuiteSparse, for
# nav2_constrained_smoother and slam_toolbox. Logging through Ceres' bundled miniglog
# (Ubuntu builds with glog and gflags, which nothing else here needs). LAPACK is Accelerate;
# no OpenMP, no CUDA.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/ceres-solver/ceres-solver/archive/refs/tags/2.2.0.tar.gz \
  12efacfadbfdc1bbfa203c236e96f4d3c210bed96994288b3ff0c8e7c6f350d4 ceres-solver-2.2.0.tar.gz)"
unpack "$tgz" "$DEPS/src/ceres"
CMAKE_PREFIX_PATH="$DEPS/suitesparse:$CMAKE_PREFIX_PATH" cmake_install "$DEPS/src/ceres" "$DEPS/ceres" \
  -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF -DBUILD_EXAMPLES=OFF -DBUILD_BENCHMARKS=OFF -DMINIGLOG=ON \
  -DGFLAGS=OFF -DUSE_CUDA=OFF -DCERES_THREADING_MODEL=CXX_THREADS -DSUITESPARSE=ON -DLAPACK=ON \
  -DEIGENSPARSE=ON -DCXSPARSE=ON -DACCELERATESPARSE=OFF
