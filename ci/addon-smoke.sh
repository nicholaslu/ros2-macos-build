#!/usr/bin/env bash
# Install the add-on the way a user does and run the core's smoke test plus the add-on's.
#
#   ci/addon-smoke.sh <addon>[,<addon>...] <core archive> [--gui]
#
# The archives (the core's, those of the add-ons this one requires, then the add-on's) are unpacked into one directory (an add-on's
# top directory is the core's: its files land in the core's prefix), in a path with a space, then a fresh venv.
# A comma-separated list unpacks all of them into the one prefix (each after the add-ons it requires) and runs the core's checks once
# and then the smoke test of every add-on in it: the add-ons living together.
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"
addons_arg="${1:?usage: ci/addon-smoke.sh <addon>[,<addon>...] <core archive> [--gui]}"
core_archive="${2:?usage: ci/addon-smoke.sh <addon>[,<addon>...] <core archive>}"
# the add-ons to unpack, each after those it requires, once
order=()
for a in ${addons_arg//,/ }; do
  for r in $(addon_requires "$a") "$a"; do
    case " ${order[*]:-} " in *" $r "*) ;; *) order+=("$r") ;; esac
  done
done
args=(--overlay)
for a in ${addons_arg//,/ }; do args+=(--addon "$a"); done
[[ "${3:-}" == --gui ]] && args+=(--gui)

# The prefix is in a path with a space; the venv is not (colcon's setup scripts run the venv's
# python unquoted, so a space in *its* path breaks them, with or without an add-on).
base="$(mktemp -d "${TMPDIR:-/tmp}/ros2-addon-smoke.XXXXXX")"
work="$base/dir with space"
mkdir -p "$work"
trap 'rm -rf "$base"' EXIT
/usr/bin/tar -xf "$core_archive" -C "$work"
prefix="$(ls -d "$work"/*/ | head -1)"
# what a user has to build a workspace with (install.sh --dev-tools), not requirements-build.txt, which would hide a tool the dev tools lack
requirements=(-r requirements-runtime.txt -r requirements-dev-tools.txt)
for r in "${order[@]}"; do
  /usr/bin/tar -xf "out/$(addon_archive "$r").tar.xz" -C "$work"
  # (an archive built before add-ons shipped their Python requirements has no list: nothing to install for it)
  [[ ! -f "${prefix}share/ros2_macos_addons/$r.requirements.txt" ]] || requirements+=(-r "${prefix}share/ros2_macos_addons/$r.requirements.txt")
done
# Only for testing this branch against a core archive built before it: the helpers rosdep needs (ros2-macos-rosdep-init, ros2-macos-addon)
# are core files, taken from the source tree instead of the archive. CI never sets it: its core archive is built from this commit.
if [[ -n "${ADDON_SMOKE_CORE_HELPERS_FROM_SOURCE:-}" ]]; then
  echo "NOTE: bin/ros2-macos-rosdep-init and bin/ros2-macos-addon of the unpacked core replaced by the source tree's (ADDON_SMOKE_CORE_HELPERS_FROM_SOURCE)"
  cp packages/ros2_macos_runtime/bin/ros2-macos-rosdep-init packages/ros2_macos_runtime/bin/ros2-macos-addon "${prefix}bin/"
fi
[[ "$(ls "$work" | wc -l)" -eq 1 ]] || { echo "the add-on archive has another top directory than the core's" >&2; exit 1; }

minor="$(python_minor)"
"$(brew --prefix "python@$minor")/bin/python$minor" -m venv "$base/venv"
"$base/venv/bin/python" -m pip install -q --upgrade pip
# The add-on's Python packages (and those of the add-ons it requires) from the lists the archives ship, as a user installs them.
"$base/venv/bin/python" -m pip install -q "${requirements[@]}"

tools/smoke_test.sh "${prefix%/}" "$base/venv" "${args[@]}"

# rosdep knows what the add-on provides (tools/rosdep_test.sh --addon). It removes the add-on at its end,
# so it comes last (the prefix is deleted afterwards).
# rosdep_test.sh removes the add-ons one after the other, in this order: those that require others first (reverse of the unpack order)
rosdep_args=()
for ((i = ${#order[@]} - 1; i >= 0; i--)); do rosdep_args+=(--addon "${order[i]}"); done
tools/rosdep_test.sh "${prefix%/}" "$base/venv" desktop "${rosdep_args[@]}"
