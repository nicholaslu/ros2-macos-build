#!/usr/bin/env bash
# Qhull 2020.2 (Ubuntu 24.04: libqhull-dev 2020.2), for geometric_shapes (convex hulls of meshes: bodies, shape_operations). MoveIt's own copy: the perception add-on's is opt/qhull.
# The shared libraries (libqhull_r, libqhull; libqhullcpp is static by design) and the programs, which link them shared.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/qhull/qhull/archive/refs/tags/2020.2.tar.gz \
  59356b229b768e6e2b09a701448bfa222c37b797a84f87f864f97462d8dbc7c5 qhull-2020.2.tar.gz)"
unpack "$tgz" "$DEPS/src/moveit_qhull"
cmake_install "$DEPS/src/moveit_qhull" "$DEPS/moveit_qhull" -DBUILD_STATIC_LIBS=OFF -DBUILD_SHARED_LIBS=ON -DLINK_APPS_SHARED=ON \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5
rm -rf "$DEPS/moveit_qhull/share/doc" "$DEPS/moveit_qhull/share/man" "$DEPS/moveit_qhull/doc" "$DEPS/moveit_qhull/man"
# Qhull gives its libraries the install name `lib/<name>`; @rpath like every library of the add-on (and the programs).
fix_install_names "$DEPS/moveit_qhull"
# The exported target says the library's install name is lib/libqhull_r.8.0.dylib (what Qhull's build had); it is @rpath/<file name> now.
# With a relative name CMake adds no rpath for the library's directory to what links it, and the program does not start.
python3 - "$DEPS/moveit_qhull/lib/cmake/Qhull/QhullTargets-release.cmake" <<'PY'
import os, re, sys
p = sys.argv[1]
t = open(p).read()
t = re.sub(r'(IMPORTED_LOCATION_RELEASE "[^"]*/)([^/"]+\.dylib)"(\s+IMPORTED_SONAME_RELEASE )"[^"]*"',
           lambda m: m.group(1) + m.group(2) + '"' + m.group(3) + '"@rpath/' + m.group(2) + '"', t)
open(p, "w").write(t)
PY
grep -q 'IMPORTED_SONAME_RELEASE "@rpath/libqhull_r.8.0.2.dylib"' "$DEPS/moveit_qhull/lib/cmake/Qhull/QhullTargets-release.cmake" || { echo "qhull: the install name in the CMake targets was not rewritten" >&2; exit 1; }
for exe in "$DEPS/moveit_qhull/bin"/*; do
  while read -r dep; do install_name_tool -change "$dep" "@rpath/$(basename "$dep")" "$exe"; done \
    < <(otool -L "$exe" | awk 'NR>1 && $1 ~ /^lib\// {print $1}')
  install_name_tool -add_rpath @loader_path/../lib "$exe"
  codesign --force --sign - "$exe" > /dev/null 2>&1
done
install_licenses "$DEPS/moveit_qhull" moveit_qhull "$DEPS/src/moveit_qhull/COPYING.txt"
license_info "$DEPS/moveit_qhull" moveit_qhull "2020.2" "Qhull licence (a permissive licence of its own: free use, copying, modification and redistribution under the conditions of COPYING.txt)"
