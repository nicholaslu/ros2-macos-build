#!/usr/bin/env bash
# Fetch the pinned sources into ws/src, patch them, and build ws/install.
#
#   ci/workspace.sh
#
# Always from scratch (ws/ is removed first). Runs in the clean environment of
# ci/lib.sh (no Homebrew on PATH), with one colcon worker per core.
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"

for name in "${DEPS[@]}"; do
  [[ -d ".deps/$name" ]] || { echo "missing .deps/$name: run ci/deps.sh first" >&2; exit 1; }
done

rm -rf ws
clean_build_env
export PARALLEL_WORKERS="${PARALLEL_WORKERS:-$(cpu_count)}"

group "prepare.sh"
./prepare.sh
endgroup

group "build.sh ($PARALLEL_WORKERS workers)"
start=$SECONDS
./build.sh
echo "colcon build: $((SECONDS - start)) s"
endgroup
df -h "$CI_ROOT" | tail -1
