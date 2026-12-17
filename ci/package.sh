#!/usr/bin/env bash
# Package ws/install into out/<name>.tar.xz (desktop) and out/<ros-base name>.tar.xz, check both, and
# write out/SHA256SUMS.txt (desktop) and out/SHA256SUMS-ros-base-<release>.txt.
#
#   ci/package.sh [name [ros-base name]]   # defaults: ci/meta.sh
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"

name="${1:-$(ci/meta.sh | sed -n 's/^archive=//p')}"
rosbase="${2:-$(ci/meta.sh | sed -n 's/^rosbase_archive=//p')}"
rosbase_sums="$(ci/meta.sh | sed -n 's/^rosbase_sums=//p')"
[[ -n "$name" && -n "$rosbase" ]] || { echo "no archive name" >&2; exit 1; }
rm -rf out

# package.sh checks the prefix itself (tools/check_relocatable.py): every Mach-O
# depends only on macOS or on files inside the prefix, and no text file used at run
# time names $HOME or Homebrew's prefix.
./package.sh "$name" "$rosbase"

# CI runs in /Users/runner/work/...: forbid the workspace and the other places the runner
# keeps tools, in addition to what package.sh forbids ($HOME, the Homebrew prefix).
group "second relocatability check (runner paths)"
for prefix in "$name" "$rosbase"; do
  .venv/bin/python3 tools/check_relocatable.py "out/$prefix" \
    --forbid "$CI_ROOT" --forbid "${RUNNER_TEMP:-/Users/runner/work/_temp}" \
    --forbid /opt/homebrew --forbid /usr/local/Cellar --forbid /usr/local/opt
done
endgroup

(cd out && shasum -a 256 "$name.tar.xz" > SHA256SUMS.txt && shasum -a 256 "$rosbase.tar.xz" > "$rosbase_sums" && cat SHA256SUMS.txt "$rosbase_sums")
