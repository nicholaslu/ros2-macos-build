#!/usr/bin/env bash
# OMPL 1.7.0 (ROS jazzy's `ompl` package, ros-jazzy-ompl 1.7.0; Ubuntu 24.04's own libompl-dev is 1.5.2), for moveit_planners_ompl. MoveIt's
# own copy: the Nav2 add-on's OMPL (opt/ompl, the same version) is not shared, so the two add-ons stay independent. No Python bindings,
# demos, tests or optional libraries (Flann, ODE, Spot): ROS's package builds the same way. Boost and Eigen come from the core
# (opt/boost, opt/eigen): libompl links the core's libboost_*.dylib through @rpath.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/ompl/ompl/archive/refs/tags/1.7.0.tar.gz \
  e2e2700dfb0b4c2d86e216736754dd1b316bd6a46cc8818e1ffcbce4a388aca9 ompl-1.7.0.tar.gz)"
unpack "$tgz" "$DEPS/src/moveit_ompl"
cmake_install "$DEPS/src/moveit_ompl" "$DEPS/moveit_ompl" -DOMPL_BUILD_DEMOS=OFF -DOMPL_BUILD_TESTS=OFF \
  -DOMPL_BUILD_PYBINDINGS=OFF -DOMPL_REGISTRATION=OFF -DOMPL_BUILD_PYTESTS=OFF \
  -DCMAKE_DISABLE_FIND_PACKAGE_Doxygen=ON -DCMAKE_DISABLE_FIND_PACKAGE_flann=ON \
  -DCMAKE_DISABLE_FIND_PACKAGE_ODE=ON -DCMAKE_DISABLE_FIND_PACKAGE_Spot=ON
install_licenses "$DEPS/moveit_ompl" moveit_ompl "$DEPS/src/moveit_ompl/LICENSE"
license_info "$DEPS/moveit_ompl" moveit_ompl "1.7.0" "BSD-3-Clause"
