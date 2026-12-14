#!/usr/bin/env bash
# Package the overlay as out/<archive>.tar.zst, check it, and write out/SHA256SUMS-<addon>-<slug>.txt (names from ci/meta.sh --addon).
#
#   ci/addon-package.sh <addon> <core archive .tar.zst>
#
# tools/package_addon.py fails when a file would overwrite one of the core, then the
# combined prefix (core + add-on) goes through tools/check_relocatable.py, as the core does.
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"
addon="${1:?usage: ci/addon-package.sh <addon> <core archive>}"
core_archive="${2:?usage: ci/addon-package.sh <addon> <core archive>}"
core="$(ls -d "$ADDON_SCRATCH"/*/ | head -1)"
name="$(addon_archive "$addon")"
version="$("addons/$addon/version.sh")"
mkdir -p out
work="$CI_ROOT/.addon-scratch/package-$addon"

dep_args=()
while read -r dep; do dep_args+=(--dep "$dep=$CI_ROOT/.deps/$dep"); done < <(addon_deps "$addon")

.venv/bin/python3 tools/package_addon.py --name "$addon" --version "$version" \
  --core-archive "$core_archive" --overlay "ws-addon-$addon/install" --out "$work" \
  --archive "$CI_ROOT/out/$name.tar.zst" --alias "${core%/}" --build-python "$CI_ROOT/.venv/bin/python3" \
  "${dep_args[@]}"
prefix="$(ls -d "$work"/*/ | head -1)"

group "check_relocatable (core + add-on)"
.venv/bin/python3 tools/check_relocatable.py "$prefix" \
  --forbid "$HOME" --forbid "$(brew --prefix)" --forbid "$CI_ROOT" --forbid "$ADDON_SCRATCH" \
  --forbid "${RUNNER_TEMP:-/Users/runner/work/_temp}" --forbid /opt/homebrew --forbid /usr/local/Cellar --forbid /usr/local/opt
endgroup
sums="$(addon_sums "$addon")"
(cd out && shasum -a 256 "$name.tar.zst" > "$sums" && cat "$sums")
