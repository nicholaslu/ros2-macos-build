#!/usr/bin/env bash
# Build an add-on's third-party prefixes into .deps/, in the order of addons/<name>/deps.txt,
# against an unpacked core archive (ADDON_CORE, see addons/common.sh).
#
#   ADDON_CORE=<unpacked core prefix> addons/build_deps.sh <addon> [dep...]
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
addon=${1:?usage: addons/build_deps.sh <addon> [dep...]}; shift
ALL=()
while read -r line; do ALL+=("$line"); done < <(grep -v -E '^[[:space:]]*(#|$)' "$HERE/$addon/deps.txt")
for d in "${@:-${ALL[@]}}"; do
  echo "=== $addon: $d"
  start=$SECONDS
  "$HERE/$addon/deps/$d/build.sh"
  echo "=== $addon: $d done in $((SECONDS - start)) s"
done
