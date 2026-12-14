#!/usr/bin/env bash
# pybind11 3.0.1 (Ubuntu 26.04: pybind11-dev 3.0.1). Header-only; installs the CMake
# config (pybind11Config.cmake, pybind11NewTools) that rclpy, image_transport_py,
# rosbag2_py, ... find. Lyrical's ros2.repos no longer carries pybind11_vendor: on
# Ubuntu they use the system package, which is what this is.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/pybind/pybind11/archive/refs/tags/v3.0.1.tar.gz \
  741633da746b7c738bb71f1854f957b9da660bcd2dce68d71949037f0969d0ca pybind11-3.0.1.tar.gz)"
unpack "$tgz" "$DEPS/src/pybind11"
# Headers and CMake files only: no tests, and no Python lookup at configure time.
cmake_install "$DEPS/src/pybind11" "$DEPS/pybind11" \
  -DPYBIND11_TEST=OFF -DPYBIND11_FINDPYTHON=OFF -DPYBIND11_INSTALL=ON \
  -DCMAKE_INSTALL_DATADIR=share
install_licenses "$DEPS/pybind11" pybind11 "$DEPS/src/pybind11/LICENSE"
license_info "$DEPS/pybind11" pybind11 3.0.1 BSD-3-Clause
