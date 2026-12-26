#!/usr/bin/env bash
# Package the overlay as out/<archive>.tar.xz, check it, and write out/SHA256SUMS-<addon>-<slug>.txt (names from ci/meta.sh --addon).
#
#   ci/addon-package.sh <addon> <core archive .tar.xz>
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

# The commit the archive is built from (as ci/meta.sh); a tree with uncommitted changes to tracked files says so in the SOURCE files.
dirty=""; [[ -z "$(git status --porcelain --untracked-files=no)" ]] || dirty=1
dep_args=()
require_args=()
while read -r r; do [[ -z "$r" ]] || require_args+=(--require "$r=$CI_ROOT/out/$(addon_archive "$r").tar.xz"); done < <(addon_requires "$addon")
while read -r dep; do dep_args+=(--dep "$dep=$CI_ROOT/.deps/$dep"); done < <(addon_deps "$addon")

.venv/bin/python3 tools/package_addon.py --name "$addon" --version "$version" \
  --core-archive "$core_archive" --overlay "ws-addon-$addon/install" --out "$work" \
  --commit "${GITHUB_SHA:-$(git rev-parse HEAD)}" ${dirty:+--dirty} --requirements "addons/$addon/requirements.txt" --archive "$CI_ROOT/out/$name.tar.xz" --alias "${core%/}" --build-python "$CI_ROOT/.venv/bin/python3" \
  ${require_args[@]+"${require_args[@]}"} \
  ${dep_args[@]+"${dep_args[@]}"}
prefix="$(ls -d "$work"/*/ | head -1)"

group "check_relocatable (core + add-on)"
.venv/bin/python3 tools/check_relocatable.py "$prefix" \
  --forbid "$HOME" --forbid "$(brew --prefix)" --forbid "$CI_ROOT" --forbid "$ADDON_SCRATCH" \
  --forbid "${RUNNER_TEMP:-/Users/runner/work/_temp}" --forbid /opt/homebrew --forbid /usr/local/Cellar --forbid /usr/local/opt
endgroup
sums="$(addon_sums "$addon")"
(cd out && shasum -a 256 "$name.tar.xz" > "$sums" && cat "$sums")

# What the archive was made of is not needed any more (a runner is a clean machine for one job, and a smaller disk use is cheap): the smoke test unpacks the
# archives, and the failure upload wants only ws-addon-<name>/log. Locally (no GITHUB_ACTIONS, CI_CLEAN unset) all of it stays.
if [[ -n "${GITHUB_ACTIONS:-}" || "${CI_CLEAN:-}" == 1 ]]; then
  group "free disk space"
  df -h "$CI_ROOT" | tail -1
  rm -rf "ws-addon-$addon/build" "ws-addon-$addon/install" "ws-addon-$addon/src" "$work" "$ADDON_SCRATCH" .deps
  df -h "$CI_ROOT" | tail -1
  endgroup
fi
