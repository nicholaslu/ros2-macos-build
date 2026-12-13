#!/usr/bin/env bash
# Fetch the add-on's sources, patch them, and build the overlay on the unpacked core.
#
#   ci/addon-workspace.sh <addon>
#
# Always from scratch (ws-addon-<addon>/ is removed first), in the clean environment of
# ci/lib.sh, one colcon worker per core.
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"
addon="${1:?usage: ci/addon-workspace.sh <addon>}"
core="$(ls -d "$ADDON_SCRATCH"/*/ | head -1)"
while read -r name; do
  [[ -d ".deps/$name" ]] || { echo "missing .deps/$name: run ci/addon-deps.sh $addon first" >&2; exit 1; }
done < <(addon_deps "$addon")

rm -rf "ws-addon-$addon"
clean_build_env
export PARALLEL_WORKERS="${PARALLEL_WORKERS:-$(cpu_count)}"

group "addons/prepare.sh $addon"
addons/prepare.sh "$addon"
endgroup

group "addons/build.sh $addon ($PARALLEL_WORKERS workers)"
start=$SECONDS
addons/build.sh "$addon" "$core"
echo "colcon build: $((SECONDS - start)) s"
endgroup
df -h "$CI_ROOT" | tail -1
