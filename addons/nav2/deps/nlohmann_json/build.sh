#!/usr/bin/env bash
# nlohmann/json 3.11.3 (Ubuntu 24.04: nlohmann-json3-dev 3.11.3), header-only, for nav2_route
# and nav2_smac_planner.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/nlohmann/json/archive/refs/tags/v3.11.3.tar.gz \
  0d8ef5af7f9794e3263480193c491549b2ba6cc74bb018906202ada498a79406 nlohmann-json-3.11.3.tar.gz)"
unpack "$tgz" "$DEPS/src/nlohmann_json"
cmake_install "$DEPS/src/nlohmann_json" "$DEPS/nlohmann_json" -DJSON_BuildTests=OFF -DJSON_Install=ON
install_licenses "$DEPS/nlohmann_json" nlohmann_json "$DEPS/src/nlohmann_json/LICENSE.MIT"
license_info "$DEPS/nlohmann_json" nlohmann_json "3.11.3" "MIT"
