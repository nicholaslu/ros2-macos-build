#!/usr/bin/env bash
# Before the overlay is built (addons/build.sh): FLANN's CMake files name the core's lz4 as ../liblz4_vendor next to their own prefix,
# which is where it is in the unpacked archive (opt/flann, opt/liblz4_vendor) and not in .deps/. The sibling is a symlink to the core's.
#   addons/perception/pre_build.sh <unpacked core>
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CORE="$(cd "${1:?usage: pre_build.sh <unpacked core>}" && pwd -P)"
[ -d "$CORE/opt/liblz4_vendor" ] || { echo "the core has no opt/liblz4_vendor" >&2; exit 1; }
ln -sfn "$CORE/opt/liblz4_vendor" "$ROOT/.deps/liblz4_vendor"
