#!/usr/bin/env bash
# VTK 9.1.0 (Ubuntu 24.04: libvtk9-dev 9.1.0+really9.1.0), which PCL's visualization, io and the ROS packages that depend
# on libpcl-dev bring in (Ubuntu's libpcl-dev depends on libvtk9-dev and libvtk9-qt-dev). Rendering through Cocoa and
# OpenGL (VTK's OpenGL2 backend; macOS has OpenGL 4.1 as a deprecated framework), with Qt support (QVTKOpenGLNativeWidget,
# like Ubuntu's libvtk9.1t64-qt) against the core's Qt 5.
#
# VTK's default modules plus the Qt group; no MPI, Java, Python wrappers (`pip install vtk` is the way to Python: it
# brings its own VTK), Tcl/Tk, databases (the SQL modules' drivers), or tests. Its bundled third-party libraries stay
# (their symbols are mangled: vtkjpeg, vtkpng, vtkhdf5, ...), with their licence texts, except zlib, which is the SDK's:
# VTK 9.1's copy defines fdopen() away on Apple platforms (zutil.h), which the current SDK's <stdio.h> does not allow.
# VTK 9.1's bundled HDF5, NetCDF and CGNS (C code of 2021) pass callbacks whose types differ from the declared ones, an
# error in Clang 16 and later (-Wincompatible-function-pointer-types): downgraded to the warning it was. Those are the readers
# of HDF5-based files (CGNS, Exodus, NetCDF, MINC), which PCL and the ROS packages do not use and the smoke test does not
# exercise. Two source typos Clang now refuses are fixed by patches/ (libpng's <fp.h> include on Apple, octree_node).
# Nothing is taken from Homebrew (addons/toolchain.cmake ignores it), and the build is offline (no remote modules).
#
# Big: Ninja with a bounded number of jobs (VTK_JOBS, default: at most 6 and the number of cores), and the build tree
# (several GB) is deleted right after the install. The time, the size and the peak disk use are printed at the end.
source "$(dirname "$0")/../../../common.sh"
VERSION=9.1.0
tgz="$(fetch https://www.vtk.org/files/release/9.1/VTK-$VERSION.tar.gz \
  8fed42f4f8f1eb8083107b68eaa9ad71da07110161a3116ad807f43e5ca5ce96 VTK-$VERSION.tar.gz)"
src="$DEPS/src/vtk" prefix="$DEPS/vtk" build="$DEPS/build/vtk"
unpack "$tgz" "$src"
for patch in "$(dirname "$0")"/patches/*.patch; do
  [[ -e "$patch" ]] || continue
  patch -p1 -d "$src" -s < "$patch" || { echo "patch $(basename "$patch") does not apply" >&2; exit 1; }
done
rm -rf "$build" "$prefix"
JOBS_VTK="${VTK_JOBS:-$(( JOBS > 6 ? 6 : JOBS ))}"
start=$SECONDS
cmake -S "$src" -B "$build" -G Ninja -Wno-dev -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON \
  -DCMAKE_INSTALL_PREFIX="$prefix" -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_NAME_DIR=@rpath \
  -DCMAKE_INSTALL_RPATH="@loader_path;@loader_path/../lib" \
  -DCMAKE_OSX_ARCHITECTURES="$ARCH" -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOSX_DEPLOYMENT_TARGET" \
  -DCMAKE_FIND_FRAMEWORK=LAST -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DVTK_BUILD_TESTING=OFF -DVTK_BUILD_EXAMPLES=OFF -DVTK_BUILD_DOCUMENTATION=OFF -DVTK_ENABLE_REMOTE_MODULES=OFF \
  -DVTK_ENABLE_WRAPPING=OFF -DVTK_WRAP_PYTHON=OFF -DVTK_WRAP_JAVA=OFF -DVTK_USE_TK=OFF \
  -DVTK_USE_MPI=OFF -DVTK_SMP_IMPLEMENTATION_TYPE=STDThread \
  -DVTK_USE_COCOA=ON -DVTK_USE_X=OFF -DVTK_OPENGL_HAS_OSMESA=OFF -DVTK_OPENGL_HAS_EGL=OFF \
  -DVTK_GROUP_ENABLE_Qt=YES -DVTK_QT_VERSION=5 -DVTK_MODULE_ENABLE_VTK_GUISupportQtQuick=NO \
  -DVTK_MODULE_USE_EXTERNAL_VTK_zlib=ON -DCMAKE_C_FLAGS=-Wno-error=incompatible-function-pointer-types \
  -DVTK_VERSIONED_INSTALL=ON \
  > "$DEPS/build/vtk-configure.log" 2>&1 || { tail -40 "$DEPS/build/vtk-configure.log" >&2; exit 1; }
conf=$((SECONDS - start))
cmake --build "$build" --parallel "$JOBS_VTK" > "$DEPS/build/vtk-build.log" 2>&1 \
  || { grep -E "error:|FAILED" "$DEPS/build/vtk-build.log" | head -20 >&2; echo "VTK build failed: $DEPS/build/vtk-build.log" >&2; exit 1; }
built=$((SECONDS - start))
peak_mb=$(( $(du -sk "$DEPS" | cut -f1) / 1024 )) build_mb=$(du -sm "$build" | cut -f1)
cmake --install "$build" > /dev/null
rm -rf "$build"
# Text files of the prefix that name what it was built with (the check of addons/build_deps.sh refuses them):
#  - VTK-targets.cmake: the OpenGL framework as an absolute path into the SDK (the include path of its headers and the link
#    item); on another machine the SDK is somewhere else: `-framework OpenGL`, and no include directory (the SDK finds
#    <OpenGL/gl.h> itself);
#  - vtkConfigureDeprecated.h: VTK_CXX_COMPILER, the path of the compiler (a deprecated macro nothing uses);
#  - vtkChemistryConfigure.h: VTK_BODR_DATA_PATH_BUILD, a path into the source tree, which only a test generator reads.
python3 - "$prefix" "$SDKROOT" <<'PY'
import re, sys
prefix, sdk = sys.argv[1:]
def edit(path, fn):
    text = open(path).read()
    new = fn(text)
    open(path, "w").write(new)
def targets(t):
    t = re.sub(r'^ *INTERFACE_(SYSTEM_)?INCLUDE_DIRECTORIES "' + re.escape(sdk) + r'/System/Library/Frameworks/[A-Za-z]+\.framework"\n', "", t, flags=re.M)
    t = re.sub(re.escape(sdk) + r'/System/Library/Frameworks/([A-Za-z]+)\.framework(;|")',
               lambda m: "-framework " + m.group(1) + m.group(2), t)
    return t
edit(prefix + "/lib/cmake/vtk-9.1/VTK-targets.cmake", targets)
edit(prefix + "/include/vtk-9.1/vtkConfigureDeprecated.h",
     lambda t: re.sub(r'(#define VTK_CXX_COMPILER )"[^"]*"', r'\1"c++"', t))
edit(prefix + "/include/vtk-9.1/vtkChemistryConfigure.h",
     lambda t: re.sub(r'(#define VTK_BODR_DATA_PATH_BUILD )"[^"]*"', r'\1""', t))
PY
grep -rIl -e "$SDKROOT" -e "$ROOT" "$prefix" && { echo "VTK's prefix still names the SDK or the build tree" >&2; exit 1; }
# Licences: VTK's own (BSD-3-Clause) and those of the bundled third-party libraries that are built into the libraries (the ones the
# module list of the configure log has; the SDK's zlib is used, not VTK's copy). A library offered under two licences ships both
# texts; the choice is said in the README of the add-on.
t="$src/ThirdParty"
# VTK installs its own licence into share/licenses/VTK; on a case-insensitive file system that is the directory of the texts below, and the
# archive would list it with the upper-case name. One directory, named like the library, with everything in it.
rm -rf "$prefix/share/licenses/VTK" "$prefix/share/licenses/vtk"
install_licenses "$prefix" vtk \
  vtk-Copyright.txt="$src/Copyright.txt" \
  kwsys-Copyright.txt="$src/Utilities/KWSys/vtksys/Copyright.txt" \
  kwiml-Copyright.txt="$src/Utilities/KWIML/vtkkwiml/Copyright.txt" \
  dicomparser-Copyright.txt="$src/Utilities/DICOMParser/Copyright.txt" \
  metaio-License.txt="$src/Utilities/MetaIO/vtkmetaio/License.txt" \
  cgns-license.txt="$t/cgns/vtkcgns/license.txt" diy2-LICENSE.txt="$t/diy2/vtkdiy2/LICENSE.txt" \
  doubleconversion-LICENSE="$t/doubleconversion/vtkdoubleconversion/LICENSE" \
  eigen-COPYING.MPL2="$t/eigen/vtkeigen/COPYING.MPL2" eigen-COPYING.BSD="$t/eigen/vtkeigen/COPYING.BSD" \
  eigen-COPYING.MINPACK="$t/eigen/vtkeigen/COPYING.MINPACK" \
  exodusII-COPYRIGHT="$t/exodusII/vtkexodusII/COPYRIGHT" expat-COPYING="$t/expat/vtkexpat/COPYING" \
  exprtk-License.txt="$t/exprtk/vtkexprtk/License.txt" fmt-LICENSE.rst="$t/fmt/vtkfmt/LICENSE.rst" \
  freetype-LICENSE.TXT="$t/freetype/vtkfreetype/LICENSE.TXT" freetype-FTL.TXT="$t/freetype/vtkfreetype/docs/FTL.TXT" \
  gl2ps-COPYING.GL2PS="$t/gl2ps/vtkgl2ps/COPYING.GL2PS" gl2ps-COPYING.LGPL="$t/gl2ps/vtkgl2ps/COPYING.LGPL" \
  glew-LICENSE.txt="$t/glew/vtkglew/LICENSE.txt" hdf5-COPYING="$t/hdf5/vtkhdf5/COPYING" \
  hdf5-COPYING_LBNL_HDF5="$t/hdf5/vtkhdf5/COPYING_LBNL_HDF5" ioss-COPYRIGHT="$t/ioss/vtkioss/COPYRIGHT" \
  jpeg-LICENSE.md="$t/jpeg/vtkjpeg/LICENSE.md" jpeg-README.ijg="$t/jpeg/vtkjpeg/README.ijg" \
  jsoncpp-LICENSE="$t/jsoncpp/vtkjsoncpp/LICENSE" kissfft-COPYING="$t/kissfft/vtkkissfft/COPYING" \
  libharu-LICENCE="$t/libharu/vtklibharu/LICENCE" libproj-COPYING="$t/libproj/vtklibproj/COPYING" \
  libxml2-Copyright="$t/libxml2/vtklibxml2/Copyright" loguru-LICENSE="$t/loguru/vtkloguru/LICENSE" \
  lz4-LICENSE="$t/lz4/vtklz4/lib/LICENSE" lzma-COPYING="$t/lzma/vtklzma/COPYING" \
  netcdf-COPYRIGHT="$t/netcdf/vtknetcdf/COPYRIGHT" ogg-COPYING="$t/ogg/vtkogg/COPYING" \
  pegtl-LICENSE="$t/pegtl/vtkpegtl/LICENSE" png-LICENSE="$t/png/vtkpng/LICENSE" \
  pugixml-LICENSE.md="$t/pugixml/vtkpugixml/LICENSE.md" theora-COPYING="$t/theora/vtktheora/COPYING" \
  tiff-COPYRIGHT="$t/tiff/vtktiff/COPYRIGHT" utf8-LICENSE="$t/utf8/vtkutf8/LICENSE" \
  verdict-README="$t/verdict/vtkverdict/README"
# Verdict has no licence file: each of its sources says "Copyright (c) 2006 Sandia Corporation ... See Copyright.txt or
# http://www.kitware.com/Copyright.htm", that is VTK's own Copyright.txt (BSD-3-Clause), shipped above. One header, as the proof.
sed -n 1,13p "$t/verdict/vtkverdict/V_HexMetric.cpp" > "$prefix/share/licenses/vtk/verdict-header.txt"
# Eigen (MPL-2.0) and gl2ps (LGPL-2.0-or-later, or its own licence) ask for where the source is: the tarball is all of it, with the patches next to the script.
record_source "$prefix" vtk https://www.vtk.org/files/release/9.1/VTK-$VERSION.tar.gz 8fed42f4f8f1eb8083107b68eaa9ad71da07110161a3116ad807f43e5ca5ce96 addons/perception/deps/vtk/build.sh \
  "contains Eigen (MPL-2.0) and gl2ps (LGPL-2.0-or-later or the GL2PS licence) in ThirdParty/; patches in addons/perception/deps/vtk/patches/"
license_info "$prefix" vtk "9.1.0" "BSD-3-Clause; bundled libraries under their own licences (texts in share/licenses/vtk), among them Eigen MPL-2.0, FreeType FTL or GPL-2.0-only, gl2ps LGPL-2.0-or-later or the GL2PS licence, HDF5 and NetCDF BSD-style, SQLite public domain, Verdict (Sandia; its sources point to VTK's Copyright.txt, see verdict-header.txt)"
echo "vtk: configure $conf s, configure+build $built s with $JOBS_VTK jobs, peak disk of .deps $peak_mb MB, build tree $build_mb MB (removed), installed $(du -sm "$prefix" | cut -f1) MB"
