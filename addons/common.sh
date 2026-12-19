# shellcheck shell=bash
# Sourced by addons/<name>/deps/*/build.sh. Like deps/common.sh (which it loads), but
# an add-on's third-party libraries are built against the *unpacked core archive*, as a
# user's machine has it, not against the core's build tree:
#
#   ADDON_CORE=<unpacked core prefix>  addons/build_deps.sh nav2
#
# They go to .deps/<name> and are shipped as opt/<name> of the add-on archive. Libraries
# the core already ships (Boost, Eigen, ...) are found in $ADDON_CORE/opt/<name> and are
# never copied: the add-on's files link them through @rpath, and the packaging step
# fails if a name would collide with a core file.
source "$(dirname "${BASH_SOURCE[0]}")/../deps/common.sh"
[[ -n "${ADDON_CORE:-}" && -d "$ADDON_CORE/opt" ]] || { echo "ADDON_CORE must name an unpacked core prefix" >&2; exit 1; }
ADDON_CORE="$(cd "$ADDON_CORE" && pwd -P)"
# The core's third-party prefixes, for find_package.
core_prefixes=""
for d in "$ADDON_CORE"/opt/*/; do core_prefixes+="${d%/}:"; done
export CMAKE_PREFIX_PATH="${core_prefixes%:}${CMAKE_PREFIX_PATH:+:$CMAKE_PREFIX_PATH}"

# fix_install_names <prefix>: give every dylib in <prefix>/lib an @rpath install name and
# make references to the other libraries of the prefix @rpath too, with @loader_path as
# its rpath (autotools install absolute install names). Re-signs what it touched.
fix_install_names() {
  local prefix=$1 lib dep
  for lib in "$prefix"/lib/*.dylib; do
    [[ -e "$lib" && ! -L "$lib" ]] || continue
    install_name_tool -id "@rpath/$(basename "$lib")" "$lib"
    while read -r dep; do
      install_name_tool -change "$dep" "@rpath/$(basename "$dep")" "$lib"
    done < <(otool -L "$lib" | awk -v p="$prefix/" 'NR>1 && index($1, p) == 1 {print $1}')
    otool -l "$lib" | grep -q "path @loader_path " || install_name_tool -add_rpath @loader_path "$lib"
    codesign --force --sign - "$lib" > /dev/null 2>&1
  done
}

# install_licenses (deps/common.sh, loaded above) puts a library's licence texts into <prefix>/share/licenses/<name>/.

# strip_sdk_paths <prefix>: the .pc and CMake files of a prefix built with CMake or autotools name the SDK's
# libraries by absolute path (<Xcode>/.../MacOSX.sdk/usr/lib/libz.tbd) in their private/static link lines; the path of
# the Xcode this was built with is not one the user has. They become -lz (pkg-config) and z (CMake).
strip_sdk_paths() {
  local f
  while IFS= read -r f; do
    sed -i '' -E "s#${SDKROOT//./\\.}/usr/lib/lib([A-Za-z0-9_+]+)\\.tbd#-l\\1#g" "$f"
  done < <(grep -rIl "$SDKROOT" "$1" --include='*.pc')
  while IFS= read -r f; do
    sed -i '' -E "s#${SDKROOT//./\\.}/usr/lib/lib([A-Za-z0-9_+]+)\\.tbd#\\1#g" "$f"
  done < <(grep -rIl "$SDKROOT" "$1" --include='*.cmake')
}

# Where the build scripts are, for the SOURCE files that ship in the archive. The commit is not known here: .deps comes
# from a cache whose key does not hold it. tools/package_addon.py writes the commit it packages from over the placeholder
# in every SOURCE file it ships, and fails if one is left.
SOURCE_REPOSITORY=https://github.com/nicholaslu/ros2-macos-build
SOURCE_COMMIT_PLACEHOLDER="@BUILD-COMMIT@"
# record_source <prefix> <name> <url> <sha256> <build script> [note]: the GPL (and the LGPL's) want the recipient to be
# told where the corresponding source is: the exact tarball, its checksum and the script that built the binaries.
# Appended to <prefix>/share/licenses/<name>/SOURCE (a library built from several tarballs calls it once for each).
record_source() {
  local d="$1/share/licenses/$2"
  mkdir -p "$d"
  {
    echo "$2: corresponding source"
    echo "  tarball:       $3"
    echo "  sha256:        $4"
    echo "  repository:    $SOURCE_REPOSITORY"
    echo "  build script:  $5 (in that repository, with the patches next to it)"
    echo "  commit:        $SOURCE_COMMIT_PLACEHOLDER"
    [[ -z "${6:-}" ]] || echo "  note:          $6"
    echo
  } >> "$d/SOURCE"
}
