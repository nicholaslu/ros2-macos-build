#!/usr/bin/env bash
# Unpack the core archive the way a user does, into a path with a space: the prefix an
# add-on is built on (and from which its third-party libraries find Boost and Eigen).
#
#   ci/addon-core.sh <core archive .tar.xz> [<addon>]     # prints the unpacked prefix
#
# With <addon>, the archives of the add-ons it requires (addons/<addon>/requires.txt; out/<their archive name>.tar.xz,
# which the job downloaded) are unpacked into the same prefix, required ones first: what the add-on is built on.
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"
archive="${1:?usage: ci/addon-core.sh <core archive> [<addon>]}"
addon="${2:-}"
required=()
if [[ -n "$addon" ]]; then
  while read -r r; do
    [[ -n "$r" ]] || continue
    [[ -f "out/$(addon_archive "$r").tar.xz" ]] || { echo "add-on $addon requires $r: out/$(addon_archive "$r").tar.xz is missing (build or download it first)" >&2; exit 1; }
    required+=("$r")
  done < <(addon_requires "$addon")
fi
rm -rf "$ADDON_SCRATCH"
mkdir -p "$ADDON_SCRATCH"
start=$SECONDS
/usr/bin/tar -xf "$archive" -C "$ADDON_SCRATCH"
echo "unpacked $(basename "$archive") in $((SECONDS - start)) s" >&2
for r in ${required[@]+"${required[@]}"}; do
  /usr/bin/tar -xf "out/$(addon_archive "$r").tar.xz" -C "$ADDON_SCRATCH"
  echo "unpacked the required add-on $r" >&2
done
ls -d "$ADDON_SCRATCH"/*/
