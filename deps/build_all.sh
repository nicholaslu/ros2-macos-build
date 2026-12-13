#!/usr/bin/env bash
# Build every third-party prefix in .deps/, in dependency order. Each step can
# also be run on its own (deps/<name>/build.sh).
#
#   deps/build_all.sh [name...]     # default: all
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# pyside6 last: it builds against qt6.
ALL=(tinyxml2 eigen pybind11 orocos_kdl bullet openssl lz4 zstd libyaml yaml-cpp googletest freetype assimp opencv icons graphviz qt6 pyside6)
for d in "${@:-${ALL[@]}}"; do
  echo "=== $d"
  start=$SECONDS
  "$HERE/$d/build.sh"
  echo "=== $d done in $((SECONDS - start)) s"
done
