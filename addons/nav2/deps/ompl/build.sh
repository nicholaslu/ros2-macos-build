#!/usr/bin/env bash
# OMPL 1.7.0 (ROS jazzy's `ompl` package, ros-jazzy-ompl 1.7.0; Ubuntu 24.04's own
# libompl-dev is 1.5.2), for nav2_smac_planner and, next, MoveIt. No Python bindings, demos,
# tests or optional libraries (Flann, ODE, Spot). Boost and Eigen come from the core
# (opt/boost, opt/eigen), which the add-on never ships again: libompl links the core's
# libboost_*.dylib through @rpath.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/ompl/ompl/archive/refs/tags/1.7.0.tar.gz \
  e2e2700dfb0b4c2d86e216736754dd1b316bd6a46cc8818e1ffcbce4a388aca9 ompl-1.7.0.tar.gz)"
unpack "$tgz" "$DEPS/src/ompl"
cmake_install "$DEPS/src/ompl" "$DEPS/ompl" -DOMPL_BUILD_DEMOS=OFF -DOMPL_BUILD_TESTS=OFF \
  -DOMPL_BUILD_PYBINDINGS=OFF -DOMPL_REGISTRATION=OFF -DOMPL_BUILD_PYTESTS=OFF \
  -DCMAKE_DISABLE_FIND_PACKAGE_Doxygen=ON -DCMAKE_DISABLE_FIND_PACKAGE_flann=ON \
  -DCMAKE_DISABLE_FIND_PACKAGE_ODE=ON -DCMAKE_DISABLE_FIND_PACKAGE_Spot=ON
install_licenses "$DEPS/ompl" ompl "$DEPS/src/ompl/LICENSE"
license_info "$DEPS/ompl" ompl "1.7.0" "BSD-3-Clause"
