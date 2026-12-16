#!/usr/bin/env bash
# Ceres Solver 2.2.0 (Ubuntu 24.04: libceres-dev 2.2.0), for nav2_constrained_smoother and
# slam_toolbox. Sparse algebra: Apple's Accelerate (ACCELERATE_SPARSE) and Eigen's own sparse solvers
# (EIGEN_SPARSE); no SuiteSparse (CHOLMOD's supernodal code is GPL, and nothing GPL is shipped), no
# CXSparse. LAPACK is Accelerate's. Logging through Ceres' bundled miniglog (Ubuntu builds with glog
# and gflags, which nothing else here needs). No OpenMP, no CUDA.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/ceres-solver/ceres-solver/archive/refs/tags/2.2.0.tar.gz \
  12efacfadbfdc1bbfa203c236e96f4d3c210bed96994288b3ff0c8e7c6f350d4 ceres-solver-2.2.0.tar.gz)"
unpack "$tgz" "$DEPS/src/ceres"
cmake_install "$DEPS/src/ceres" "$DEPS/ceres" \
  -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF -DBUILD_EXAMPLES=OFF -DBUILD_BENCHMARKS=OFF -DMINIGLOG=ON \
  -DGFLAGS=OFF -DUSE_CUDA=OFF -DCERES_THREADING_MODEL=CXX_THREADS -DSUITESPARSE=OFF -DLAPACK=ON \
  -DEIGENSPARSE=ON -DCXSPARSE=OFF -DACCELERATESPARSE=ON
install_licenses "$DEPS/ceres" ceres "$DEPS/src/ceres/LICENSE"
license_info "$DEPS/ceres" ceres "2.2.0" "BSD-3-Clause"
