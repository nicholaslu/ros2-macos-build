#!/usr/bin/env bash
# libyaml 0.2.5 (Ubuntu 26.04: libyaml-dev 0.2.5). rcl_yaml_param_parser and the other
# YAML readers find it through libyaml_vendor's Findyaml.cmake, which in Lyrical no
# longer builds libyaml itself (it is a system package on Ubuntu); macOS has none.
# (The source is the repository's tag archive: the release tarball lacks the CMake files.)
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/yaml/libyaml/archive/refs/tags/0.2.5.tar.gz \
  fa240dbf262be053f3898006d502d514936c818e422afdcf33921c63bed9bf2e libyaml-0.2.5.tar.gz)"
unpack "$tgz" "$DEPS/src/libyaml"
cmake_install "$DEPS/src/libyaml" "$DEPS/libyaml" \
  -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5
install_licenses "$DEPS/libyaml" libyaml "$DEPS/src/libyaml/License"
license_info "$DEPS/libyaml" libyaml 0.2.5 MIT
