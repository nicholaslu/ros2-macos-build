#!/usr/bin/env bash
# Boost 1.83.0 (Ubuntu 24.04: libboost1.83-dev), headers plus the compiled libraries the
# prefix and its add-ons link. Used by `filters` (boost::circular_buffer, header-only) in
# the core; OMPL, slam_toolbox and later MoveIt (add-ons) link the libraries.
#
# Compiled libraries, shared, unversioned names (b2's --layout=system): atomic, chrono,
# date_time, filesystem, program_options, regex, serialization (with wserialization), system, thread. Not
# built: python (nothing links Boost.Python here), mpi, graph_parallel, iostreams
# (needs zlib/bzip2 builds), locale, log, test, stacktrace, fiber, context, coroutine,
# contract, json, nowide, wave, timer, cobalt. Add a name to LIBS when a package
# needs it; the core then ships it and add-ons must not ship a second copy.
source "$(dirname "$0")/../common.sh"
VERSION=1.83.0
LIBS=(atomic chrono date_time filesystem program_options regex serialization system thread)
tbz="$(fetch https://archives.boost.io/release/$VERSION/source/boost_${VERSION//./_}.tar.bz2 \
  6478edfe2f3305127cffe8caf73ea0176c53769f4bf1585be237eb30798c3b8e)"
src="$DEPS/src/boost" prefix="$DEPS/boost"
unpack "$tbz" "$src"
rm -rf "$prefix"
cd "$src" || exit 1
with="$(IFS=,; echo "${LIBS[*]}")"
./bootstrap.sh --with-toolset=clang --with-libraries="$with" --prefix="$prefix" > "$DEPS/boost-bootstrap.log" 2>&1 \
  || { tail -30 "$DEPS/boost-bootstrap.log" >&2; exit 1; }
./b2 -j"$JOBS" toolset=clang link=shared runtime-link=shared threading=multi variant=release \
  address-model=64 architecture=arm --layout=system --prefix="$prefix" \
  cxxflags="-std=c++17 -arch $ARCH -isysroot $SDKROOT -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" \
  linkflags="-arch $ARCH -isysroot $SDKROOT -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" \
  install > "$DEPS/boost-b2.log" 2>&1 || { tail -40 "$DEPS/boost-b2.log" >&2; exit 1; }
cd "$ROOT" || exit 1

# b2 gives its dylibs absolute install names; make them @rpath, with the libraries that
# depend on each other (thread -> atomic, chrono -> system...) finding one another.
for lib in "$prefix"/lib/libboost_*.dylib; do
  [[ -L "$lib" ]] && continue
  install_name_tool -id "@rpath/$(basename "$lib")" "$lib"
  while read -r dep; do
    install_name_tool -change "$dep" "@rpath/$(basename "$dep")" "$lib"
  done < <(otool -L "$lib" | awk 'NR>1 && $1 ~ /\/libboost_/ && $1 !~ /^@rpath/ {print $1}')
  install_name_tool -add_rpath @loader_path "$lib"
  codesign --force --sign - "$lib" > /dev/null 2>&1
done
mkdir -p "$prefix/share/licenses/boost"
cp "$src/LICENSE_1_0.txt" "$prefix/share/licenses/boost/"
license_info "$prefix" boost "$VERSION" BSL-1.0
make_relocatable "$prefix"

# Prove it: a program using a header-only library and three compiled ones, built against
# the prefix through its CMake package, run from where nothing sets DYLD_*.
chk="$DEPS/boost-check"; rm -rf "$chk"; mkdir -p "$chk"
cat > "$chk/main.cpp" <<'CPP'
#include <boost/circular_buffer.hpp>
#include <boost/filesystem.hpp>
#include <boost/serialization/vector.hpp>
#include <boost/archive/text_oarchive.hpp>
#include <boost/thread.hpp>
#include <sstream>
#include <cstdio>
int main() {
  boost::circular_buffer<int> b(2); b.push_back(1); b.push_back(2); b.push_back(3);
  std::ostringstream os; { boost::archive::text_oarchive oa(os); std::vector<int> v{1, 2}; oa << v; }
  int n = 0; boost::thread t([&] { n = 1; }); t.join();
  std::printf("%d %d %s %zu %d\n", b[0], b[1], boost::filesystem::current_path().c_str(), os.str().size(), n);
  return b[0] == 2 && b[1] == 3 && n == 1 ? 0 : 1;
}
CPP
cat > "$chk/CMakeLists.txt" <<'CM'
cmake_minimum_required(VERSION 3.16)
project(boost_check CXX)
set(CMAKE_CXX_STANDARD 17)
find_package(Boost 1.83 REQUIRED CONFIG COMPONENTS filesystem serialization thread)
add_executable(check main.cpp)
target_link_libraries(check Boost::filesystem Boost::serialization Boost::thread)
set_target_properties(check PROPERTIES BUILD_RPATH "$ENV{BOOST_PREFIX}/lib")
CM
BOOST_PREFIX="$prefix" cmake -S "$chk" -B "$chk/b" -DCMAKE_PREFIX_PATH="$prefix" -DCMAKE_BUILD_TYPE=Release > /dev/null
cmake --build "$chk/b" > /dev/null && "$chk/b/check" > /dev/null
rm -rf "$chk" "$DEPS/boost-bootstrap.log" "$DEPS/boost-b2.log"
du -sh "$prefix" "$prefix"/lib | sed 's/^/boost: /'
