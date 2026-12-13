#!/usr/bin/env bash
# Build an add-on's workspace as a colcon overlay on an unpacked core archive: what a user
# with the core's .tar.zst unpacked somewhere (a path with spaces, say) would do. The
# overlay's install space holds only the add-on's packages; nothing of the build tree of the
# core is used.
#
#   addons/build.sh <addon> <unpacked core prefix> [colcon args]
#
# Needs addons/prepare.sh <addon> and addons/build_deps.sh <addon> first.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
addon=${1:?usage: addons/build.sh <addon> <unpacked core prefix> [colcon args]}
CORE="$(cd "${2:?usage: addons/build.sh <addon> <unpacked core prefix>}" && pwd -P)"
shift 2
PYTHON_VENV="${PYTHON_VENV:-$ROOT/.venv}"
AWS="${ADDON_WS:-$ROOT/ws-addon-$addon}"
[ -d "$AWS/src" ] || { echo "no $AWS/src: run addons/prepare.sh $addon" >&2; exit 1; }

# The add-on's own third-party prefixes (the core's are found through its setup script).
dep_prefixes="" dep_includes=""
while read -r d; do
  [ -n "$d" ] && [ "${d#\#}" = "$d" ] || continue
  [ -d "$ROOT/.deps/$d/include" ] || { echo "missing .deps/$d: run addons/build_deps.sh $addon" >&2; exit 1; }
  dep_prefixes+="$ROOT/.deps/$d:"
  dep_includes+="$ROOT/.deps/$d/include:"
done < "$ROOT/addons/$addon/deps.txt"

# shellcheck disable=SC1091
source "$PYTHON_VENV/bin/activate"
SDKROOT="$(xcrun --show-sdk-path)"
export SDKROOT
export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-14.0}"
export CMAKE_TOOLCHAIN_FILE="$ROOT/deps/no-homebrew.cmake"
# The core, as a user has it: its own setup script (no DYLD_LIBRARY_PATH is set by hand).
set +u
# shellcheck disable=SC1091
source "$CORE/setup.bash"
set -u
export CMAKE_PREFIX_PATH="${dep_prefixes}${CMAKE_PREFIX_PATH:-}"
# Some packages include a third-party header without finding the library through CMake
# (nav2_route: <nanoflann.hpp>, <nlohmann/json.hpp>), relying on /usr/include as on Ubuntu,
# where the -dev packages put them. The add-on's prefixes play that part here, for the build.
export CPATH="${dep_includes%:}"

# shellcheck source=tools/colcon_args.sh
source "$ROOT/tools/colcon_args.sh"
meta=()
[ -f "$ROOT/addons/$addon/colcon.meta" ] && meta=(--metas "$ROOT/addons/$addon/colcon.meta")

cd "$AWS"
python3 -m colcon build \
  "${meta[@]}" \
  --merge-install \
  --install-base install \
  --parallel-workers "${PARALLEL_WORKERS:-$(sysctl -n hw.ncpu)}" \
  --event-handlers console_cohesion+ summary+ \
  --cmake-args "${COLCON_CMAKE_ARGS[@]}" \
  "$@"
