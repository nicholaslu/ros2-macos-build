#!/usr/bin/env bash
# Run tools/smoke_test.sh on the packaged prefix, with the overlay build.
#
#   ci/smoke.sh [name] [--gui]       # the desktop archive
#   ci/smoke.sh [name] --ros-base    # the ros-base archive (name defaults to its own)
#
# --gui also starts rviz2 (needs a window server and OpenGL: not known to work on
# GitHub's runners, so the workflow only passes it when asked to).
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"

name=""
args=(--overlay)
variant=desktop
requirements=requirements-runtime.txt
for arg in "$@"; do
  case "$arg" in
    --gui) args+=(--gui) ;;
    --ros-base) variant=ros-base; requirements=requirements-ros-base.txt; args+=(--variant ros-base) ;;
    *) name="$arg" ;;
  esac
done
if [[ -z "$name" ]]; then
  if [[ "$variant" == ros-base ]]; then name="$(ci/meta.sh | sed -n 's/^rosbase_archive=//p')"; else name="$(ci/meta.sh | sed -n 's/^archive=//p')"; fi
fi

# The requirements-*.txt files agree with each other (same pins, ros-base is a subset of runtime).
.venv/bin/python3 tools/check_requirements.py

# Start from the archive, as a user would, not from the directory package.sh left
# next to it: unpacked somewhere else, so the prefix has to be relocatable.
work="$(mktemp -d "${TMPDIR:-/tmp}/ros2-smoke.XXXXXX")"
trap 'rm -rf "$work"' EXIT
/usr/bin/tar -xf "out/$name.tar.xz" -C "$work"

# A venv of its own, as a user would make (README, "Using the prefix"), from the archive's
# requirements file (requirements-ros-base.txt for ros-base), with the dev tools (install.sh --dev-tools) for --overlay and rosdep: what a user has to build
# a workspace with, not requirements-build.txt, which would hide a tool the dev tools lack. The smoke test's sandbox denies reading .venv, the build
# environment, so that the prefix cannot lean on it.
minor="$(python_minor)"
"$(brew --prefix "python@$minor")/bin/python$minor" -m venv "$work/venv"
"$work/venv/bin/python" -m pip install -q --upgrade pip
"$work/venv/bin/python" -m pip install -q -r "$requirements" -r requirements-dev-tools.txt

tools/smoke_test.sh "$work/$name" "$work/venv" "${args[@]}"

# rosdep knows what the prefix provides (tools/rosdep_test.sh).
tools/rosdep_test.sh "$work/$name" "$work/venv" "$variant"
