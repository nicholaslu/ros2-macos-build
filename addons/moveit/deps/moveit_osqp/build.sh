#!/usr/bin/env bash
# OSQP 0.6.2 (the version ROS jazzy's osqp_vendor 0.2.0 builds; it clones this tag at build time, which this recipe does not: pinned tarballs), the
# QP solver of moveit_core's online signal smoothing. With its submodule QDLDL at the commit v0.6.2 names. Built as a prefix of its own;
# the osqp_vendor package (addons/moveit/patches/osqp_vendor_find_osqp.patch) only exports it, as Ubuntu's does. Shared library; no
# Python or MATLAB interfaces, no MKL/CUDA backends.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/osqp/osqp/archive/refs/tags/v0.6.2.tar.gz \
  d973c33c3164caa381ed7387375347a46f7522523350a4e51989479b9d3b59c7 osqp-0.6.2.tar.gz)"
qdldl="$(fetch https://github.com/oxfordcontrol/qdldl/archive/7d16b70a10a152682204d745d814b6eb63dc5cd2.tar.gz \
  d623b341960152951d67c76637b18af728c636ab120beb06f88442ff896a681d qdldl-7d16b70.tar.gz)"
unpack "$tgz" "$DEPS/src/moveit_osqp"
unpack "$qdldl" "$DEPS/src/moveit_osqp/lin_sys/direct/qdldl/qdldl_sources"
cmake_install "$DEPS/src/moveit_osqp" "$DEPS/moveit_osqp" -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DUNITTESTS=OFF -DPRINTING=ON -DPROFILING=ON -DDLONG=ON
strip_sdk_paths "$DEPS/moveit_osqp"
install_licenses "$DEPS/moveit_osqp" moveit_osqp "$DEPS/src/moveit_osqp/LICENSE" "$DEPS/src/moveit_osqp/lin_sys/direct/qdldl/qdldl_sources/LICENSE"
license_info "$DEPS/moveit_osqp" moveit_osqp "0.6.2" "Apache-2.0 (OSQP; its QDLDL is Apache-2.0 too)"
