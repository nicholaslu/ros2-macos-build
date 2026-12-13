#!/usr/bin/env bash
# Package ws/install into out/<name>.tar.zst, check it, and write out/SHA256SUMS.txt.
#
#   ci/package.sh [name]      # default: ros2-<slug>-macos-arm64, see ci/meta.sh
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"

name="${1:-$(ci/meta.sh | sed -n 's/^archive=//p')}"
[[ -n "$name" ]] || { echo "no archive name" >&2; exit 1; }
rm -rf out

# package.sh checks the prefix itself (tools/check_relocatable.py): every Mach-O
# depends only on macOS or on files inside the prefix, and no text file used at run
# time names $HOME or Homebrew's prefix.
./package.sh "$name"

# CI runs in /Users/runner/work/...: forbid the workspace and the other places the runner
# keeps tools, in addition to what package.sh forbids ($HOME, the Homebrew prefix).
group "second relocatability check (runner paths)"
.venv/bin/python3 tools/check_relocatable.py "out/$name" \
  --forbid "$CI_ROOT" --forbid "${RUNNER_TEMP:-/Users/runner/work/_temp}" \
  --forbid /opt/homebrew --forbid /usr/local/Cellar --forbid /usr/local/opt
endgroup

(cd out && shasum -a 256 "$name.tar.zst" > SHA256SUMS.txt && cat SHA256SUMS.txt)
