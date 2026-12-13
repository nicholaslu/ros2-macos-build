#!/usr/bin/env bash
# The whole CI build in one command, as the workflow runs it step by step.
#
#   ci/build.sh [--gui]
#
# Run it from a fresh clone to see what a cold CI run does; a second run in the same
# directory takes the same path as a run with a cache hit (.deps/ is current).
# Needs Homebrew, Xcode and network access. Installs python@3.x, llvm and zstd with brew.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

ci/setup.sh
ci/deps.sh
ci/workspace.sh
ci/package.sh
ci/smoke.sh "$@"
