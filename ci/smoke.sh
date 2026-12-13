#!/usr/bin/env bash
# Run tools/smoke_test.sh on the packaged prefix, with the overlay build.
#
#   ci/smoke.sh [name] [--gui]
#
# --gui also starts rviz2 (needs a window server and OpenGL: not known to work on
# GitHub's runners, so the workflow only passes it when asked to).
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"

name=""
args=(--overlay)
for arg in "$@"; do
  case "$arg" in
    --gui) args+=(--gui) ;;
    *) name="$arg" ;;
  esac
done
[[ -n "$name" ]] || name="$(ci/meta.sh | sed -n 's/^archive=//p')"

# Start from the archive, as a user would, not from the directory package.sh left
# next to it: unpacked somewhere else, so the prefix has to be relocatable.
work="$(mktemp -d "${TMPDIR:-/tmp}/ros2-smoke.XXXXXX")"
trap 'rm -rf "$work"' EXIT
zstd -dc "out/$name.tar.zst" | tar -xf - -C "$work"

# A venv of its own, as a user would make (README, "Using the prefix"), with the build
# tools too for --overlay: the smoke test's sandbox denies reading .venv, the build
# environment, so that the prefix cannot lean on it.
minor="$(python_minor)"
"$(brew --prefix "python@$minor")/bin/python$minor" -m venv "$work/venv"
"$work/venv/bin/python" -m pip install -q --upgrade pip
"$work/venv/bin/python" -m pip install -q -r requirements-build.txt

tools/smoke_test.sh "$work/$name" "$work/venv" "${args[@]}"
