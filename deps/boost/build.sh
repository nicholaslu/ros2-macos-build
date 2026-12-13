#!/usr/bin/env bash
# Boost 1.83.0 headers (Ubuntu 24.04: libboost-dev 1.83.0), only the part ROS needs:
# `filters` (hence laser_filters) uses boost::circular_buffer, a header-only library.
# Everything the prefix links is built without Boost (cv_bridge's Python API does not
# use Boost.Python here), so this is not the whole of Boost: the headers
# circular_buffer.hpp includes, directly or through any #include or "boost/..." path
# in them (a superset of what the preprocessor reaches on one platform), about 5 MB
# instead of 170 MB. The result is compiled once to prove it is complete.
source "$(dirname "$0")/../common.sh"
VERSION=1.83.0
tbz="$(fetch https://archives.boost.io/release/$VERSION/source/boost_${VERSION//./_}.tar.bz2 \
  6478edfe2f3305127cffe8caf73ea0176c53769f4bf1585be237eb30798c3b8e)"
src="$DEPS/src/boost" prefix="$DEPS/boost"
unpack "$tbz" "$src"
rm -rf "$prefix" && mkdir -p "$prefix/include" "$prefix/share/boost"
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
shutil.copy(os.path.join(src, "LICENSE_1_0.txt"), os.path.join(prefix, "share/boost/LICENSE_1_0.txt"))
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
