#!/usr/bin/env bash
# Build an add-on's third-party prefixes into .deps/, in the order of addons/<name>/deps.txt,
# against an unpacked core archive (ADDON_CORE, see addons/common.sh).
#
#   ADDON_CORE=<unpacked core prefix> addons/build_deps.sh <addon> [dep...]
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
addon=${1:?usage: addons/build_deps.sh <addon> [dep...]}; shift
# The add-on's build tools (meson, pkgconf, ...), pinned, from the build venv: its deps/<lib>/build.sh and addons/build.sh run them from there.
if [ -f "$HERE/$addon/requirements-build.txt" ]; then
  "$HERE/../.venv/bin/python3" -m pip install -q -r "$HERE/$addon/requirements-build.txt"
fi
ALL=()
# where the library scripts put their logs and build trees: a clean checkout has none yet
mkdir -p "$HERE/../.deps/build"
while read -r line; do ALL+=("$line"); done < <(grep -v -E '^[[:space:]]*(#|$)' "$HERE/$addon/deps.txt")
for d in "${@:-${ALL[@]}}"; do
  echo "=== $addon: $d"
  start=$SECONDS
  "$HERE/$addon/deps/$d/build.sh"
  # A text file of a shipped prefix that names what it was built with would be wrong on the user's machine: Xcode,
  # Homebrew. Or where: the build tree (.pc and CMake files may: tools/package.py makes them relative to the prefix).
  # (A script's first line `#!<build venv>/bin/python` is rewritten by tools/package.py.)
  root="$(cd "$HERE/.." && pwd -P)"
  bad="$( { grep -rIlE -e "/Applications/Xcode|/opt/homebrew|/usr/local/Cellar" "$HERE/../.deps/$d" || true
            grep -rIn --exclude='*.pc' --exclude='*.cmake' -e "$root/" "$HERE/../.deps/$d" | grep -v ':1:#!' | cut -d: -f1 || true; } | sort -u | head -5)"
  if [ -n "$bad" ]; then echo "error: .deps/$d names the build tree, Xcode or Homebrew in:" >&2; echo "$bad" >&2; exit 1; fi
  echo "=== $addon: $d done in $((SECONDS - start)) s"
done
