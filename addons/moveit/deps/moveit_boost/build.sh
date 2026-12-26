#!/usr/bin/env bash
# Boost.Iostreams and Boost.Random 1.83.0, the compiled Boost libraries MoveIt needs that the core's Boost (opt/boost, a subset) does not have:
# moveit_core's distance field writes its zlib-compressed dumps through Iostreams (Ubuntu's ros-jazzy-moveit-core depends on libboost-iostreams1.83.0),
# and random_numbers links Boost::random (Ubuntu's ros-jazzy-random-numbers depends on libboost-random1.83.0).
# The perception add-on has its own, as opt/pcl_boost (the two add-ons are independent).
#
# The core is not changed and its Boost headers are used as they are. The library ships as opt/moveit_boost/lib/
# libmoveit_boost_<component>.dylib, names of their own: if a later core has libboost_iostreams.dylib, the two never collide
# (no file in common, no install name in common). Boost's CMake package finds a component through
# find_package(boost_<component>), so opt/moveit_boost has one for each (lib/cmake/boost_iostreams-1.83.0 ...), which defines Boost::<component>
# for this file, and which a user's find_package(Boost COMPONENTS iostreams) finds through CMAKE_PREFIX_PATH (the prefix's
# pseudo-package puts opt/moveit_boost there). zlib and bzip2 are the SDK's (/usr/lib/libz, libbz2); no lzma, zstd.
source "$(dirname "$0")/../../../common.sh"
VERSION=1.83.0
tbz="$(fetch https://archives.boost.io/release/$VERSION/source/boost_${VERSION//./_}.tar.bz2 \
  6478edfe2f3305127cffe8caf73ea0176c53769f4bf1585be237eb30798c3b8e)"
core_boost="$ADDON_CORE/opt/boost"
[[ "$(sed -n 's/^#define BOOST_LIB_VERSION "\(.*\)"/\1/p' "$core_boost/include/boost/version.hpp")" == 1_83 ]] \
  || { echo "the core's Boost is not 1.83: this library must be built from its version" >&2; exit 1; }
src="$DEPS/src/moveit_boost" prefix="$DEPS/moveit_boost"
unpack "$tbz" "$src"
rm -rf "$prefix"
cd "$src" || exit 1
./bootstrap.sh --with-toolset=clang --with-libraries=iostreams,random --prefix="$DEPS/build/moveit_boost-stage" > "$DEPS/build/moveit_boost-bootstrap.log" 2>&1 \
  || { tail -30 "$DEPS/build/moveit_boost-bootstrap.log" >&2; exit 1; }
./b2 -j"$JOBS" toolset=clang link=shared runtime-link=shared threading=multi variant=release \
  address-model=64 architecture=arm --layout=system --with-iostreams --with-random -sNO_LZMA=1 -sNO_ZSTD=1 \
  --stagedir="$DEPS/build/moveit_boost-stage" \
  cxxflags="-std=c++17 -arch $ARCH -isysroot $SDKROOT -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" \
  linkflags="-arch $ARCH -isysroot $SDKROOT -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" \
  stage > "$DEPS/build/moveit_boost-b2.log" 2>&1 || { tail -40 "$DEPS/build/moveit_boost-b2.log" >&2; exit 1; }
cd "$ROOT" || exit 1
for comp in iostreams random; do
  upper="$(echo "$comp" | tr a-z A-Z)"
  cmakedir="$prefix/lib/cmake/boost_$comp-$VERSION"
  mkdir -p "$cmakedir"
  lib="$prefix/lib/libmoveit_boost_$comp.dylib"
  cp "$DEPS/build/moveit_boost-stage/lib/libboost_$comp.dylib" "$lib"
  install_name_tool -id "@rpath/libmoveit_boost_$comp.dylib" "$lib"
  install_name_tool -add_rpath @loader_path "$lib"
  codesign --force --sign - "$lib" > /dev/null 2>&1
  # It links the SDK's libraries (zlib and bzip2 for iostreams) and nothing else of ours.
  otool -L "$lib" | awk 'NR>1 {print $1}' | grep -v -E "^(/usr/lib/|@rpath/libmoveit_boost_$comp)" && { echo "unexpected link in $lib" >&2; exit 1; }
  # The version file of a Boost component package is the same text for every component.
  cp "$core_boost/lib/cmake/boost_serialization-$VERSION/boost_serialization-config-version.cmake" "$cmakedir/boost_$comp-config-version.cmake"
  cat > "$cmakedir/boost_$comp-config.cmake" <<CM
# Boost.$comp $VERSION as the MoveIt add-on ships it (addons/moveit/deps/moveit_boost/build.sh): the library has
# a name of its own, libmoveit_boost_$comp.dylib. Defines the target Boost::$comp of Boost's CMake package.
if(TARGET Boost::$comp)
  return()
endif()
get_filename_component(_moveit_boost_prefix "\${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
add_library(Boost::$comp SHARED IMPORTED)
set_target_properties(Boost::$comp PROPERTIES
  IMPORTED_LOCATION "\${_moveit_boost_prefix}/lib/libmoveit_boost_$comp.dylib"
  IMPORTED_LINK_INTERFACE_LANGUAGES CXX
  INTERFACE_COMPILE_DEFINITIONS "BOOST_${upper}_NO_LIB;BOOST_${upper}_DYN_LINK")
unset(_moveit_boost_prefix)
list(APPEND _BOOST_${upper}_DEPS headers)
CM
done
install_licenses "$prefix" moveit_boost "$src/LICENSE_1_0.txt"
license_info "$prefix" moveit_boost "$VERSION" "BSL-1.0"
