#!/usr/bin/env bash
# Orocos KDL (liborocos-kdl-dev, kdl_parser, tf2_kdl, robot_state_publisher) and its
# Python binding PyKDL (python3-pykdl, tf2_kdl).
#
# Lyrical's ros2.repos no longer carries orocos_kdl_vendor and python_orocos_kdl_vendor:
# on Ubuntu 26.04 these are liborocos-kdl-dev and python3-pykdl 1.5.2 (a snapshot of
# upstream's 1.5.x branch). The same upstream commit that orocos_kdl_vendor 0.8.0 pins
# is built here, with the vendor package's own patch for PyKDL (find Python 3 rather
# than "Python", no .so suffix forced), against .deps/eigen and .deps/pybind11.
#
#   .deps/orocos_kdl/                      liborocos-kdl, headers, CMake config
#   .deps/orocos_kdl/lib/pythonX.Y/site-packages/PyKDL.*.so
source "$(dirname "$0")/../common.sh"
HERE="$ROOT/deps/orocos_kdl"
COMMIT=ce4bcb65a050615b6d7f21bc60fbb2656515791b
tgz="$(fetch "https://github.com/orocos/orocos_kinematics_dynamics/archive/$COMMIT.tar.gz" \
  8acf1dc9c2f7ae37d747f16ce1e8e3cb40eb9187b8950aa2871f944b55520816 "orocos_kdl-$COMMIT.tar.gz")"
SRC="$DEPS/src/orocos_kdl"
unpack "$tgz" "$SRC"
for d in eigen pybind11; do
  [[ -d "$DEPS/$d" ]] || { echo "missing .deps/$d: run deps/$d/build.sh first" >&2; exit 1; }
done
export CMAKE_PREFIX_PATH="$DEPS/eigen:$DEPS/pybind11"
# KDL itself, as orocos_kdl_vendor builds it (C++11: it uses APIs removed in C++17).
cmake_install "$SRC/orocos_kdl" "$DEPS/orocos_kdl" \
  -DCMAKE_CXX_STANDARD=11 -DENABLE_TESTS=OFF -DENABLE_EXAMPLES=OFF \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5

# PyKDL. The patch is orocos_kdl_vendor's python_orocos_kdl_vendor/patches/
# 0001-use-python3.patch; the module goes to site-packages (not Debian's dist-packages).
patch -d "$SRC" -p1 -s < "$HERE/use-python3.patch"
# (The patch finds Python3 but still reads Python_VERSION_*, which is then empty.)
perl -pi -e 's|/dist-packages"|/site-packages"|; s|\$\{Python_VERSION_(MAJOR\|MINOR)\}|\${Python3_VERSION_$1}|g' \
  "$SRC/python_orocos_kdl/CMakeLists.txt"
# shellcheck disable=SC2016  # a literal CMake variable reference, not a shell expansion
grep -qF 'python${Python3_VERSION_MAJOR}.${Python3_VERSION_MINOR}/site-packages"' "$SRC/python_orocos_kdl/CMakeLists.txt" \
  || { echo "site-packages edit did not apply" >&2; exit 1; }
export CMAKE_PREFIX_PATH="$DEPS/orocos_kdl:$DEPS/eigen:$DEPS/pybind11"
build="$DEPS/build/pykdl"
rm -rf "$build"
cmake -S "$SRC/python_orocos_kdl" -B "$build" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$DEPS/orocos_kdl" \
  -DCMAKE_OSX_ARCHITECTURES="$ARCH" -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOSX_DEPLOYMENT_TARGET" \
  -DPython3_EXECUTABLE="$VENV/bin/python3" -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -Wno-dev
cmake --build "$build" --parallel "$JOBS"
cmake --install "$build"
rm -rf "$build"
# The module finds liborocos-kdl through @rpath: install_name of the library is @rpath/...
# and the module needs an rpath to it (tools/package.py makes it relative in the prefix).
for so in "$DEPS"/orocos_kdl/lib/python*/site-packages/PyKDL*.so; do
  otool -l "$so" | grep -q "path @loader_path/../../ " || install_name_tool -add_rpath "@loader_path/../.." "$so"
  codesign --force --sign - "$so" 2> /dev/null
done
make_relocatable "$DEPS/orocos_kdl"
# KDL's COPYING is the LGPL-2.1 text, its headers say "version 2.1 or (at your option) any later version".
install_licenses "$DEPS/orocos_kdl" orocos_kdl "$SRC/orocos_kdl/COPYING"
license_info "$DEPS/orocos_kdl" orocos_kdl "1.5.1 (${COMMIT:0:7})" "LGPL-2.1-or-later (COPYING; PyKDL: see the files)"
"$VENV/bin/python" -c "
import sys, glob
sys.path.insert(0, glob.glob('$DEPS/orocos_kdl/lib/python*/site-packages')[0])
import PyKDL
print('PyKDL', PyKDL.Vector(1, 2, 3))"
