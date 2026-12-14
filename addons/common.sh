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

# install_licenses <prefix> <name> <licence file>...: the licence texts of a library, as
# <prefix>/share/licenses/<name>/<file> (what the core's opt/<name>/share/... carries). Files from
# different source trees with the same name are told apart by the directory they came from
# (xtl-LICENSE, xsimd-LICENSE). Fails if a file is missing: a licence must not be dropped silently.
install_licenses() {
  local prefix=$1 name=$2; shift 2
  local dest="$prefix/share/licenses/$name" f
  mkdir -p "$dest"
  for f in "$@"; do
    [[ -f "$f" ]] || { echo "install_licenses: no $f" >&2; return 1; }
    cp "$f" "$dest/$(basename "$(dirname "$f")")-$(basename "$f")"
  done
}
