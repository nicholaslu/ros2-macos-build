#!/usr/bin/env bash
# Build the add-on's third-party prefixes in .deps/ that are missing or stale, against the
# unpacked core (ci/addon-core.sh).
#
#   ci/addon-deps.sh <addon>
#
# As ci/deps.sh: a prefix is current if .deps/<name>/.ci-key holds the key of
# `ci/key.sh --addon <addon>`; the workflow restores .deps from the cache under that key.
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"
addon="${1:?usage: ci/addon-deps.sh <addon>}"

for dir in "addons/$addon"/deps/*/; do
  name="$(basename "$dir")"
  grep -qx "$name" <(addon_deps "$addon") || { echo "$dir is not in addons/$addon/deps.txt" >&2; exit 1; }
done
core="$(ls -d "$ADDON_SCRATCH"/*/ | head -1)"
[[ -d "$core/opt" ]] || { echo "no unpacked core in $ADDON_SCRATCH: run ci/addon-core.sh" >&2; exit 1; }

key="$(ci/key.sh --addon "$addon" --key)"
echo "cache key: $key"
missing=()
while read -r name; do
  if [[ "$(cat ".deps/$name/.ci-key" 2> /dev/null || true)" == "$key" ]]; then
    echo "current: $name"
  else
    missing+=("$name")
  fi
done < <(addon_deps "$addon")

clean_build_env
export ADDON_CORE="$core"
for name in "${missing[@]:-}"; do
  [[ -n "$name" ]] || continue
  group "build $name"
  rm -rf ".deps/${name:?}"
  start=$SECONDS
  addons/build_deps.sh "$addon" "$name"
  echo "$key" > ".deps/$name/.ci-key"
  echo "$name: $((SECONDS - start)) s"
  endgroup
done
[[ ${#missing[@]} -gt 0 ]] || echo "all prefixes current: nothing to build"
if [[ -n "${GITHUB_ACTIONS:-}" || "${CI_CLEAN:-}" == 1 ]]; then
  rm -rf .deps/src .deps/build .deps/downloads
fi
du -sh .deps
df -h "$CI_ROOT" | tail -1
