#!/usr/bin/env bash
# Install the add-on the way a user does and run the core's smoke test plus the add-on's.
#
#   ci/addon-smoke.sh <addon> <core archive> [--gui]
#
# Both archives are unpacked into one directory (the add-on's top directory is the core's:
# its files land in the core's prefix), in a path with a space, then a fresh venv.
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"
addon="${1:?usage: ci/addon-smoke.sh <addon> <core archive> [--gui]}"
core_archive="${2:?usage: ci/addon-smoke.sh <addon> <core archive>}"
args=(--overlay --addon "$addon")
[[ "${3:-}" == --gui ]] && args+=(--gui)

# The prefix is in a path with a space; the venv is not (colcon's setup scripts run the venv's
# python unquoted, so a space in *its* path breaks them, with or without an add-on).
base="$(mktemp -d "${TMPDIR:-/tmp}/ros2-addon-smoke.XXXXXX")"
work="$base/dir with space"
mkdir -p "$work"
trap 'rm -rf "$base"' EXIT
zstd -dc "$core_archive" | tar -xf - -C "$work"
prefix="$(ls -d "$work"/*/ | head -1)"
zstd -dc "out/$(addon_archive "$addon").tar.zst" | tar -xf - -C "$work"
[[ "$(ls "$work" | wc -l)" -eq 1 ]] || { echo "the add-on archive has another top directory than the core's" >&2; exit 1; }

minor="$(python_minor)"
"$(brew --prefix "python@$minor")/bin/python$minor" -m venv "$base/venv"
"$base/venv/bin/python" -m pip install -q --upgrade pip
"$base/venv/bin/python" -m pip install -q -r requirements-build.txt -r "addons/$addon/requirements.txt"

tools/smoke_test.sh "${prefix%/}" "$base/venv" "${args[@]}"
