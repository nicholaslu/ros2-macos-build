#!/usr/bin/env bash
# yaml-cpp 0.8.0 (Ubuntu 26.04: libyaml-cpp-dev 0.8.0). rosbag2, camera_info_manager,
# ... link it; Lyrical's yaml_cpp_vendor no longer builds yaml-cpp itself (it is a system
# package on Ubuntu) and macOS has none.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/jbeder/yaml-cpp/archive/refs/tags/0.8.0.tar.gz \
  fbe74bbdcee21d656715688706da3c8becfd946d92cd44705cc6098bb23b3a16 yaml-cpp-0.8.0.tar.gz)"
unpack "$tgz" "$DEPS/src/yaml-cpp"
cmake_install "$DEPS/src/yaml-cpp" "$DEPS/yaml-cpp" \
  -DYAML_BUILD_SHARED_LIBS=ON -DYAML_CPP_BUILD_TESTS=OFF -DYAML_CPP_BUILD_TOOLS=OFF \
  -DYAML_CPP_BUILD_CONTRIB=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5
install_licenses "$DEPS/yaml-cpp" yaml-cpp "$DEPS/src/yaml-cpp/LICENSE"
license_info "$DEPS/yaml-cpp" yaml-cpp 0.8.0 MIT
