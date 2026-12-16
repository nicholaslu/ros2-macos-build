#!/usr/bin/env bash
# Unpack the core archive the way a user does, into a path with a space: the prefix an
# add-on is built on (and from which its third-party libraries find Boost and Eigen).
#
#   ci/addon-core.sh <core archive .tar.xz>      # prints the unpacked prefix
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"
archive="${1:?usage: ci/addon-core.sh <core archive>}"
rm -rf "$ADDON_SCRATCH"
mkdir -p "$ADDON_SCRATCH"
start=$SECONDS
/usr/bin/tar -xf "$archive" -C "$ADDON_SCRATCH"
echo "unpacked $(basename "$archive") in $((SECONDS - start)) s" >&2
ls -d "$ADDON_SCRATCH"/*/
