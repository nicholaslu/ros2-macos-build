#!/usr/bin/env bash
# Build the workspace in ws/ (sources from ros2_macos.repos, patches applied) into
# ws/install: one merged prefix, files copied (no --symlink-install), so the result
# can be packaged and moved.
#
#   ./build.sh                       # everything
#   ./build.sh --packages-up-to rclcpp
#
# Extra arguments go to `colcon build`.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WS="$ROOT/ws"

# Build-time inputs that are not in the workspace.
PYTHON_VENV="${PYTHON_VENV:-$ROOT/.venv}"   # ./setup_venv.sh
PYSIDE2_PREFIX="${PYSIDE2_PREFIX:-$ROOT/.deps/pyside2}"   # deps/pyside2/build.sh
# Third-party C/C++ libraries built from source by deps/<name>/build.sh and
# shipped in the package as opt/<name> (see package.sh). Keep in sync there.
# (icons, rqt's icon themes, is data only: package.sh ships it, nothing builds against it.)
DEPS=(tinyxml2 eigen bullet openssl opencv boost sdl2 ogg theora qt5)

dep_prefixes=""
for d in "${DEPS[@]}"; do
  [[ -d "$ROOT/.deps/$d/include" ]] || { echo "missing .deps/$d: run deps/$d/build.sh" >&2; exit 1; }
  dep_prefixes+="$ROOT/.deps/$d:"
done

# shellcheck disable=SC1091
source "$PYTHON_VENV/bin/activate"

# Read by CMake (and by the CMake projects ament_vendor builds, which are not
# passed CMAKE_OSX_*) and by setuptools for Python extensions.
export SDKROOT="$(xcrun --show-sdk-path)"
export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-14.0}"

export CMAKE_PREFIX_PATH="$dep_prefixes$PYSIDE2_PREFIX${CMAKE_PREFIX_PATH:+:$CMAKE_PREFIX_PATH}"
export PATH="$PYSIDE2_PREFIX/bin:$PATH"   # shiboken2 generator
# Never search Homebrew (see the file); also reaches ament_vendor sub-builds.
export CMAKE_TOOLCHAIN_FILE="$ROOT/deps/no-homebrew.cmake"
# Only the .pc files of the libraries above; none of Homebrew's.
PKG_CONFIG_LIBDIR=""
for d in "${DEPS[@]}"; do
  for s in lib share; do
    if [[ -d "$ROOT/.deps/$d/$s/pkgconfig" ]]; then
      PKG_CONFIG_LIBDIR+="$ROOT/.deps/$d/$s/pkgconfig:"
    fi
  done
done
export PKG_CONFIG_LIBDIR="${PKG_CONFIG_LIBDIR%:}"

# shellcheck source=tools/colcon_args.sh
source "$ROOT/tools/colcon_args.sh"

cd "$WS"
python3 -m colcon build \
  --metas "$ROOT/colcon.meta" \
  --merge-install \
  --install-base install \
  --parallel-workers "${PARALLEL_WORKERS:-6}" \
  --event-handlers console_cohesion+ summary+ \
  --cmake-args "${COLCON_CMAKE_ARGS[@]}" \
  "$@"
