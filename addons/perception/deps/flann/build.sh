#!/usr/bin/env bash
# FLANN 1.9.2 (Ubuntu 24.04: libflann-dev 1.9.2+dfsg), for PCL's kd-trees (pcl_kdtree, pcl_search, pcl_features and
# everything that links them) and for the users of PCLConfig.cmake. The C++ library and its C binding, shared and
# static, no Python or MATLAB bindings, tests, examples or documentation. LZ4 is the core's (opt/liblz4_vendor),
# found through pkg-config. OpenMP is off (as in the 1.9.2 sources' own default for a build without a runtime): a
# FLANN that needed libomp would tie every FLANN user to the add-on's OpenMP runtime.
source "$(dirname "$0")/../../../common.sh"
tgz="$(fetch https://github.com/flann-lib/flann/archive/refs/tags/1.9.2.tar.gz \
  e26829bb0017f317d9cc45ab83ddcb8b16d75ada1ae07157006c1e7d601c8824 flann-1.9.2.tar.gz)"
unpack "$tgz" "$DEPS/src/flann"
# Only the core's LZ4, never Homebrew's.
export PKG_CONFIG_LIBDIR="$ADDON_CORE/opt/liblz4_vendor/lib/pkgconfig"
cmake_install "$DEPS/src/flann" "$DEPS/flann" -DBUILD_C_BINDINGS=ON -DBUILD_PYTHON_BINDINGS=OFF \
  -DBUILD_MATLAB_BINDINGS=OFF -DBUILD_CUDA_LIB=OFF -DBUILD_EXAMPLES=OFF -DBUILD_TESTS=OFF -DBUILD_DOC=OFF \
  -DUSE_OPENMP=OFF -DUSE_MPI=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5
# The core's LZ4 is named in the CMake targets and the .pc file by the path of the core this was built on (the unpacked
# core of the build, with a space in it): the sibling prefix of the combined prefix instead, which is where it is for a
# user (opt/flann and opt/liblz4_vendor next to each other).
grep -rIl --include='*.cmake' "$ADDON_CORE/opt/liblz4_vendor" "$DEPS/flann" | while IFS= read -r f; do
  python3 - "$f" "$ADDON_CORE/opt/liblz4_vendor" <<'PY'
import sys
p, core = sys.argv[1:]
text = open(p).read().replace(core, "${_IMPORT_PREFIX}/../liblz4_vendor")
open(p, "w").write(text)
PY
done
# flann's own headers include <lz4.h>: a user of the targets (PCL's kdtree) needs the core's include directory too.
sed -i '' 's#INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"#INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include;${_IMPORT_PREFIX}/../liblz4_vendor/include"#' "$DEPS/flann/lib/cmake/flann/flann-targets.cmake"
sed -i '' -E 's#^Cflags: .*#Cflags: -I${includedir} -I${libdir}/../../liblz4_vendor/include#' "$DEPS/flann/lib/pkgconfig/flann.pc"
sed -i '' -E 's#^Libs: .*#Libs: -L${libdir} -lflann -lflann_cpp#' "$DEPS/flann/lib/pkgconfig/flann.pc"
fix_install_names "$DEPS/flann"
if grep -rIl "$ADDON_CORE" "$DEPS/flann" > /dev/null; then echo "flann names the core it was built on" >&2; exit 1; fi
install_licenses "$DEPS/flann" flann "$DEPS/src/flann/COPYING"
license_info "$DEPS/flann" flann "1.9.2" "BSD-3-Clause"
