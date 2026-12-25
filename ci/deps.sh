#!/usr/bin/env bash
# Build the third-party prefixes in .deps/ that are missing or stale.
#
#   ci/deps.sh
#
# A prefix is current if .deps/<name>/.ci-key holds the key of ci/key.sh. The workflow
# restores .deps from the cache under that key, so on a cache hit this builds nothing;
# on a miss (or a partial restore) it builds exactly what is missing, in the order of
# deps/build_all.sh. pyside2 is built again whenever qt5 is.
#
# On GitHub Actions (or with CI_CLEAN=1) the scratch directories (.deps/src, .deps/build,
# .deps/downloads, .deps/pyside2-build: ~1.8 GB) are removed afterwards: the runner has
# free space (documented as 14 GB; about 90 GB were seen), and only the prefixes are cached or used.
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"

# deps/ and the DEPS list in ci/lib.sh must name the same prefixes.
for dir in deps/*/; do
  name="$(basename "$dir")"
  [[ -f "$dir/build.sh" ]] || continue
  [[ " ${DEPS[*]} " == *" $name "* ]] || { echo "deps/$name has a build.sh but is not in DEPS (ci/lib.sh)" >&2; exit 1; }
done

key="$(ci/key.sh --key)"
echo "cache key: $key"

missing=()
for name in "${DEPS[@]}"; do
  if [[ "$(cat ".deps/$name/.ci-key" 2> /dev/null || true)" == "$key" ]]; then
    echo "current: $name"
  else
    missing+=("$name")
  fi
done
if [[ " ${missing[*]:-} " == *" qt5 "* && " ${missing[*]:-} " != *" pyside2 "* ]]; then
  missing+=(pyside2)
fi

clean_build_env
for name in "${DEPS[@]}"; do
  [[ " ${missing[*]:-} " == *" $name "* ]] || continue
  group "build $name"
  rm -rf ".deps/$name"
  start=$SECONDS
  deps/build_all.sh "$name"
  echo "$key" > ".deps/$name/.ci-key"
  echo "$name: $((SECONDS - start)) s"
  endgroup
done
[[ ${#missing[@]} -gt 0 ]] || echo "all prefixes current: nothing to build"

# PySide2 and shiboken2 are Python packages in .venv, which a fresh checkout does not
# have even when the cached .deps/pyside2 is current: deps/pyside2/build.sh keeps a copy.
site="$(.venv/bin/python -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
for pkg in PySide2 shiboken2; do
  [[ -d "$site/$pkg" ]] || { echo "restoring $pkg into .venv"; cp -R ".deps/pyside2/site-packages/$pkg" "$site/"; }
done

if [[ -n "${GITHUB_ACTIONS:-}" || "${CI_CLEAN:-}" == 1 ]]; then
  rm -rf .deps/src .deps/build .deps/downloads .deps/pyside2-build
fi
du -sh .deps
df -h "$CI_ROOT" | tail -1
