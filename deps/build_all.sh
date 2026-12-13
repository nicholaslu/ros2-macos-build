#!/usr/bin/env bash
# Build every third-party prefix in .deps/, in dependency order. Each step can
# also be run on its own (deps/<name>/build.sh).
#
#   deps/build_all.sh [name...]     # default: all
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# pyside2 last: it builds against qt5.
ALL=(tinyxml2 eigen bullet openssl opencv boost sdl2 ogg theora icons graphviz qt5 pyside2)
for d in "${@:-${ALL[@]}}"; do
  echo "=== $d"
  start=$SECONDS
  "$HERE/$d/build.sh"
  echo "=== $d done in $((SECONDS - start)) s"
done
