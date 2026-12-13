#!/usr/bin/env bash
# SuiteSparse 7.6.1 (Ubuntu 24.04: libsuitesparse-dev 7.6.1): SuiteSparse_config, AMD, CAMD,
# COLAMD, CCOLAMD, CHOLMOD, SPQR (Ceres asks for it) and CXSparse (slam_toolbox's FindCHOLMOD / FindCSparse, and Ceres'
# sparse solvers). BLAS and LAPACK are Apple's Accelerate. No CUDA, GraphBLAS or OpenMP.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/DrTimothyAldenDavis/SuiteSparse/archive/refs/tags/v7.6.1.tar.gz \
  ab1992802723b09aca3cbb0f4dc9b2415a781b9ad984ed934c7d8a0dcc31bc42 SuiteSparse-7.6.1.tar.gz)"
unpack "$tgz" "$DEPS/src/suitesparse"
cmake_install "$DEPS/src/suitesparse" "$DEPS/suitesparse" \
  -DSUITESPARSE_ENABLE_PROJECTS="suitesparse_config;amd;camd;colamd;ccolamd;cholmod;spqr;cxsparse" \
  -DBUILD_SHARED_LIBS=ON -DBUILD_STATIC_LIBS=OFF -DSUITESPARSE_USE_CUDA=OFF -DSUITESPARSE_USE_OPENMP=OFF \
  -DSUITESPARSE_DEMOS=OFF -DCHOLMOD_USE_OPENMP=OFF -DSUITESPARSE_USE_FORTRAN=OFF -DBLA_VENDOR=Apple
