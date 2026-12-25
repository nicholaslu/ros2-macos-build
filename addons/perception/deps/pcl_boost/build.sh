#!/usr/bin/env bash
# Boost.Iostreams 1.83.0, the one compiled Boost library PCL needs that the core's Boost (opt/boost, a subset) does not have:
# pcl_io reads and writes compressed files through it (Ubuntu's libpcl-io1.14 depends on libboost-iostreams1.83.0).
#
# The core is not changed and its Boost headers are used as they are. The library ships as opt/pcl_boost/lib/
# libpcl_boost_iostreams.dylib, a name of its own: if a later core has libboost_iostreams.dylib, the two never collide
# (no file in common, no install name in common). Boost's CMake package finds a component through
# find_package(boost_iostreams), so opt/pcl_boost has one (lib/cmake/boost_iostreams-1.83.0), which defines Boost::iostreams
# for this file, and which a user's find_package(Boost COMPONENTS iostreams) finds through CMAKE_PREFIX_PATH (the prefix's
# pseudo-package puts opt/pcl_boost there). zlib and bzip2 are the SDK's (/usr/lib/libz, libbz2); no lzma, zstd.
source "$(dirname "$0")/../../../common.sh"
VERSION=1.83.0
tbz="$(fetch https://archives.boost.io/release/$VERSION/source/boost_${VERSION//./_}.tar.bz2 \
  6478edfe2f3305127cffe8caf73ea0176c53769f4bf1585be237eb30798c3b8e)"
core_boost="$ADDON_CORE/opt/boost"
[[ "$(sed -n 's/^#define BOOST_LIB_VERSION "\(.*\)"/\1/p' "$core_boost/include/boost/version.hpp")" == 1_83 ]] \
  || { echo "the core's Boost is not 1.83: this library must be built from its version" >&2; exit 1; }
src="$DEPS/src/boost_iostreams" prefix="$DEPS/pcl_boost"
unpack "$tbz" "$src"
rm -rf "$prefix"
cd "$src" || exit 1
./bootstrap.sh --with-toolset=clang --with-libraries=iostreams --prefix="$DEPS/build/pcl_boost-stage" > "$DEPS/build/pcl_boost-bootstrap.log" 2>&1 \
  || { tail -30 "$DEPS/build/pcl_boost-bootstrap.log" >&2; exit 1; }
./b2 -j"$JOBS" toolset=clang link=shared runtime-link=shared threading=multi variant=release \
  address-model=64 architecture=arm --layout=system --with-iostreams -sNO_LZMA=1 -sNO_ZSTD=1 \
  --stagedir="$DEPS/build/pcl_boost-stage" \
  cxxflags="-std=c++17 -arch $ARCH -isysroot $SDKROOT -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" \
  linkflags="-arch $ARCH -isysroot $SDKROOT -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" \
  stage > "$DEPS/build/pcl_boost-b2.log" 2>&1 || { tail -40 "$DEPS/build/pcl_boost-b2.log" >&2; exit 1; }
cd "$ROOT" || exit 1
mkdir -p "$prefix/lib/cmake/boost_iostreams-$VERSION"
lib="$prefix/lib/libpcl_boost_iostreams.dylib"
cp "$DEPS/build/pcl_boost-stage/lib/libboost_iostreams.dylib" "$lib"
install_name_tool -id "@rpath/libpcl_boost_iostreams.dylib" "$lib"
install_name_tool -add_rpath @loader_path "$lib"
codesign --force --sign - "$lib" > /dev/null 2>&1
# It links the SDK's zlib and bzip2 and nothing else of ours.
otool -L "$lib" | awk 'NR>1 {print $1}' | grep -v -E '^(/usr/lib/|@rpath/libpcl_boost_iostreams)' && { echo "unexpected link in $lib" >&2; exit 1; }
cmakedir="$prefix/lib/cmake/boost_iostreams-$VERSION"
# The version file of a Boost component package is the same text for every component.
cp "$core_boost/lib/cmake/boost_serialization-$VERSION/boost_serialization-config-version.cmake" "$cmakedir/boost_iostreams-config-version.cmake"
cat > "$cmakedir/boost_iostreams-config.cmake" <<CM
# Boost.Iostreams $VERSION as the perception add-on ships it (addons/perception/deps/pcl_boost/build.sh): the library has
# a name of its own, libpcl_boost_iostreams.dylib. Defines the target Boost::iostreams of Boost's CMake package.
if(TARGET Boost::iostreams)
  return()
endif()
get_filename_component(_pcl_boost_prefix "\${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
add_library(Boost::iostreams SHARED IMPORTED)
set_target_properties(Boost::iostreams PROPERTIES
  IMPORTED_LOCATION "\${_pcl_boost_prefix}/lib/libpcl_boost_iostreams.dylib"
  IMPORTED_LINK_INTERFACE_LANGUAGES CXX
  INTERFACE_COMPILE_DEFINITIONS "BOOST_IOSTREAMS_NO_LIB;BOOST_IOSTREAMS_DYN_LINK")
unset(_pcl_boost_prefix)
list(APPEND _BOOST_IOSTREAMS_DEPS headers)
CM
install_licenses "$prefix" pcl_boost "$src/LICENSE_1_0.txt"
license_info "$prefix" pcl_boost "$VERSION" "BSL-1.0"
