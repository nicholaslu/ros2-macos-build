#!/usr/bin/env bash
# Boost 1.90.0 headers (Ubuntu 26.04: libboost-dev 1.90.0), only the part ROS needs:
# `filters` (hence laser_filters) uses boost::circular_buffer, a header-only library.
# Everything the prefix links is built without Boost (cv_bridge's Python API does not
# use Boost.Python here), so this is not the whole of Boost: the headers
# circular_buffer.hpp includes, directly or through any #include or "boost/..." path
# in them (a superset of what the preprocessor reaches on one platform), about 5 MB
# instead of 170 MB. The result is compiled once to prove it is complete.
source "$(dirname "$0")/../common.sh"
VERSION=1.90.0
tbz="$(fetch https://archives.boost.io/release/$VERSION/source/boost_${VERSION//./_}.tar.bz2 \
  49551aff3b22cbc5c5a9ed3dbc92f0e23ea50a0f7325b0d198b705e8ee3fc305)"
src="$DEPS/src/boost" prefix="$DEPS/boost"
unpack "$tbz" "$src"
rm -rf "$prefix" && mkdir -p "$prefix/include"
python3 - "$src" "$prefix" <<'PY'
import os, re, shutil, sys
src, prefix = sys.argv[1:]
pat = re.compile(r'[<"](boost/[A-Za-z0-9_./+-]+\.(?:hpp|h|ipp|cpp))[>"]')
todo, seen = ["boost/circular_buffer.hpp", "boost/version.hpp"], set()
while todo:
    h = todo.pop()
    if h in seen:
        continue
    seen.add(h)
    path = os.path.join(src, h)
    if not os.path.isfile(path):
        continue   # an include for another platform or compiler that does not exist
    os.makedirs(os.path.dirname(os.path.join(prefix, "include", h)), exist_ok=True)
    shutil.copy(path, os.path.join(prefix, "include", h))
    todo += pat.findall(open(path, encoding="utf-8", errors="replace").read())
print(f"boost: {len(seen)} headers")
PY
cat > "$DEPS/boost-check.cpp" <<'CPP'
#include <boost/circular_buffer.hpp>
#include <cstdio>
int main() { boost::circular_buffer<int> b(2); b.push_back(1); b.push_back(2); b.push_back(3);
  std::printf("%d %d\n", b[0], b[1]); return b[0] == 2 && b[1] == 3 ? 0 : 1; }
CPP
clang++ -std=c++17 -I"$prefix/include" "$DEPS/boost-check.cpp" -o "$DEPS/boost-check" && "$DEPS/boost-check" > /dev/null
rm -f "$DEPS/boost-check" "$DEPS/boost-check.cpp"
install_licenses "$prefix" boost "$src/LICENSE_1_0.txt"
license_info "$prefix" boost 1.90.0 BSL-1.0
