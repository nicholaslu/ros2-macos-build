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
PYSIDE6_PREFIX="${PYSIDE6_PREFIX:-$ROOT/.deps/pyside6}"   # deps/pyside6/build.sh
# Third-party C/C++ libraries built from source by deps/<name>/build.sh and
# shipped in the package as opt/<name> (see package.sh). Keep in sync there.
# (icons, rqt's icon themes, is data only: package.sh ships it, nothing builds against it.)
DEPS=(tinyxml2 eigen pybind11 orocos_kdl bullet openssl lz4 zstd libyaml yaml-cpp googletest freetype assimp opencv qt6)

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

export CMAKE_PREFIX_PATH="$dep_prefixes$PYSIDE6_PREFIX${CMAKE_PREFIX_PATH:+:$CMAKE_PREFIX_PATH}"
export PATH="$PYSIDE6_PREFIX/bin:$PATH"   # shiboken6 generator
# The shiboken6 generator links @rpath/libclang.dylib. deps/pyside6/build.sh gave it an
# rpath into .deps/pyside6-build, a scratch directory that CI removes and the .deps cache
# does not hold, so point it at the active Xcode's libclang (the one it was built with).
LIBCLANG="${LIBCLANG:-$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain/usr/lib/libclang.dylib}"
[[ -f "$LIBCLANG" ]] || { echo "missing $LIBCLANG (set LIBCLANG)" >&2; exit 1; }
gen="$PYSIDE6_PREFIX/bin/shiboken6"
if ! otool -l "$gen" | grep -q "path $(dirname "$LIBCLANG") "; then
  install_name_tool -add_rpath "$(dirname "$LIBCLANG")" "$gen"
  codesign --force --sign - "$gen" 2> /dev/null
fi
"$gen" --version > /dev/null || { echo "shiboken6 does not run" >&2; exit 1; }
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

cd "$WS"
python3 -m colcon build \
  --metas "$ROOT/colcon.meta" \
  --merge-install \
  --install-base install \
  --parallel-workers "${PARALLEL_WORKERS:-6}" \
  --event-handlers console_cohesion+ summary+ \
  --cmake-args \
    --no-warn-unused-cli -Wno-dev \
    -DBUILD_TESTING=OFF \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_CXX_STANDARD=17 \
    -DCMAKE_OSX_ARCHITECTURES="$(uname -m)" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOSX_DEPLOYMENT_TARGET" \
    -DPython3_EXECUTABLE="$PYTHON_VENV/bin/python3" \
    `# Projects using FindPython (not FindPython3), e.g. PyKDL, read this one;` \
    `# without it they take whichever python3 is first in PATH.` \
    -DPython_EXECUTABLE="$PYTHON_VENV/bin/python3" \
    `# Build every *_vendor package from source instead of taking the library` \
    `# from Homebrew, so the install carries it.` \
    -DFORCE_BUILD_VENDOR_PKG=ON \
    `# cv_bridge's Boost.Python module: Homebrew's boost-python targets another` \
    `# Python. The pure-Python fallback (patches/) is installed instead.` \
    -DCV_BRIDGE_DISABLE_PYTHON=ON \
  "$@"
