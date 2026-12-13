# shellcheck shell=bash
# The CMake arguments every colcon build of this repository passes (build.sh for the core,
# addons/build.sh for add-ons): sourced after PYTHON_VENV and MACOSX_DEPLOYMENT_TARGET are set.
# shellcheck disable=SC2034  # used by the scripts that source this file
COLCON_CMAKE_ARGS=(
  --no-warn-unused-cli -Wno-dev
  -DBUILD_TESTING=OFF
  -DCMAKE_BUILD_TYPE=Release
  -DCMAKE_CXX_STANDARD=17
  -DCMAKE_OSX_ARCHITECTURES="$(uname -m)"
  -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOSX_DEPLOYMENT_TARGET"
  -DPython3_EXECUTABLE="$PYTHON_VENV/bin/python3"
  # Projects using FindPython (not FindPython3), e.g. PyKDL, read this one;
  # without it they take whichever python3 is first in PATH.
  -DPython_EXECUTABLE="$PYTHON_VENV/bin/python3"
  # Build every *_vendor package from source instead of taking the library
  # from Homebrew, so the install carries it.
  -DFORCE_BUILD_VENDOR_PKG=ON
  # cv_bridge's Boost.Python module: Homebrew's boost-python targets another
  # Python. The pure-Python fallback (patches/) is installed instead.
  -DCV_BRIDGE_DISABLE_PYTHON=ON
)
