#!/usr/bin/env bash
# Build an add-on's workspace as a colcon overlay on an unpacked core archive: what a user
# with the core's .tar.xz unpacked somewhere (a path with spaces, say) would do. The
# overlay's install space holds only the add-on's packages; nothing of the build tree of the
# core is used.
#
#   addons/build.sh <addon> <unpacked core prefix> [colcon args]
#
# Needs addons/prepare.sh <addon> and addons/build_deps.sh <addon> first. An add-on this one requires (addons/<addon>/requires.txt)
# must already be unpacked into <unpacked core prefix> (ci/addon-core.sh does it).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
addon=${1:?usage: addons/build.sh <addon> <unpacked core prefix> [colcon args]}
CORE="$(cd "${2:?usage: addons/build.sh <addon> <unpacked core prefix>}" && pwd -P)"
shift 2
PYTHON_VENV="${PYTHON_VENV:-$ROOT/.venv}"
AWS="${ADDON_WS:-$ROOT/ws-addon-$addon}"
[ -d "$AWS/src" ] || { echo "no $AWS/src: run addons/prepare.sh $addon" >&2; exit 1; }
# The add-ons this one requires must be in the unpacked core already.
for r in $(python3 "$ROOT/tools/addon.py" requires "$addon"); do
  [ -f "$CORE/share/ros2_macos_addons/$r.files" ] || { echo "add-on $addon requires $r, which is not unpacked into $CORE (ci/addon-core.sh <core archive> $addon)" >&2; exit 1; }
done

# The add-on's own third-party prefixes (the core's are found through its setup script).
dep_prefixes="" dep_includes=""
# A prefix with a .merge-into-core marker (Qt Quick's modules, say) holds files that belong into a prefix of the
# core, here opt/qt5, not an opt/<name> of their own: they are added to the unpacked core, only ever as new files,
# and are not a prefix of their own for the build.
merge_deps=()
while read -r d; do
  [ -n "$d" ] && [ "${d#\#}" = "$d" ] || continue
  [ -d "$ROOT/.deps/$d" ] || { echo "missing .deps/$d: run addons/build_deps.sh $addon" >&2; exit 1; }
  if [ -f "$ROOT/.deps/$d/.merge-into-core" ]; then merge_deps+=("$d"); continue; fi
  # (a prefix without headers, such as a library built for the core's headers, has lib/ only)
  [ -d "$ROOT/.deps/$d/include" ] || [ -d "$ROOT/.deps/$d/lib" ] || { echo "missing .deps/$d: run addons/build_deps.sh $addon" >&2; exit 1; }
  dep_prefixes+="$ROOT/.deps/$d:"
  [ ! -d "$ROOT/.deps/$d/include" ] || dep_includes+="$ROOT/.deps/$d/include:"
done < "$ROOT/addons/$addon/deps.txt"
for d in ${merge_deps[@]+"${merge_deps[@]}"}; do
  target="$CORE/$(cat "$ROOT/.deps/$d/.merge-into-core")"
  [ -d "$target" ] || { echo ".deps/$d is for $target, which the core does not have" >&2; exit 1; }
  # --ignore-existing: a file of the core is never replaced (tools/package_addon.py fails on one at packaging).
  rsync -a --ignore-existing --exclude '.*' "$ROOT/.deps/$d/" "$target/"
done

# An add-on's own preparation of .deps for the build (addons/<name>/pre_build.sh <unpacked core>): what its prefixes name next to
# themselves in the packaged layout, and that .deps does not have.
if [ -f "$ROOT/addons/$addon/pre_build.sh" ]; then bash "$ROOT/addons/$addon/pre_build.sh" "$CORE"; fi

# shellcheck disable=SC1091
source "$PYTHON_VENV/bin/activate"
# Build-time Python packages of this add-on (addons/<name>/requirements-build.txt).
# Those of the add-ons it requires too (ros2_control's generate_parameter_library generator, used by packages that build on it).
for a in $(python3 "$ROOT/tools/addon.py" requires "$addon") "$addon"; do
  if [ -f "$ROOT/addons/$a/requirements-build.txt" ]; then
    python3 -m pip install -q -r "$ROOT/addons/$a/requirements-build.txt"
  fi
done
SDKROOT="$(xcrun --show-sdk-path)"
export SDKROOT
export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-14.0}"
export CMAKE_TOOLCHAIN_FILE="$ROOT/addons/toolchain.cmake"
if [ -f "$ROOT/addons/$addon/toolchain.cmake" ]; then export ADDON_TOOLCHAIN_EXTRA="$ROOT/addons/$addon/toolchain.cmake"; fi
export ADDON_PYTHON="$PYTHON_VENV/bin/python3"
# Build-time rpaths for executables the build runs (addons/toolchain.cmake).
ADDON_BUILD_RPATH="$AWS/install/lib"
for d in "$AWS"/src/*/*/; do ADDON_BUILD_RPATH+=":$AWS/install/opt/$(basename "$d")/lib"; done
while read -r d; do
  if [ -n "$d" ] && [ "${d#\#}" = "$d" ] && [ ! -f "$ROOT/.deps/$d/.merge-into-core" ]; then ADDON_BUILD_RPATH+=":$ROOT/.deps/$d/lib"; fi
done < "$ROOT/addons/$addon/deps.txt"
for d in "$CORE"/opt/*/; do ADDON_BUILD_RPATH+=":${d%/}/lib"; done
export ADDON_BUILD_RPATH
# The core, as a user has it: its own setup script (no DYLD_LIBRARY_PATH is set by hand).
set +u
# shellcheck disable=SC1091
source "$CORE/setup.bash"
set -u
# The core's bundled third-party prefixes (opt/<name>: assimp, Eigen, Boost, ...) are not all on the core's
# CMAKE_PREFIX_PATH (only vendor packages with a global hook put themselves there).
core_prefixes=""
for d in "$CORE"/opt/*/; do core_prefixes+="${d%/}:"; done
export CMAKE_PREFIX_PATH="${dep_prefixes}${CMAKE_PREFIX_PATH:-}:${core_prefixes%:}"
# Only the .pc files of the add-on's and the core's libraries, never Homebrew's (as build.sh does for the
# core; CMAKE_TOOLCHAIN_FILE does not reach pkg-config's own search path).
PKG_CONFIG_LIBDIR=""
IFS=: read -r -a pc_prefixes <<< "${dep_prefixes}${core_prefixes%:}"
for d in "${pc_prefixes[@]}"; do
  for s in lib share; do
    if [ -d "$d/$s/pkgconfig" ]; then PKG_CONFIG_LIBDIR+="$d/$s/pkgconfig:"; fi
  done
done
# The core ships SQLite (sqlite3_vendor) without a .pc file; gz-transport's log component finds it through
# pkg-config. A build-time one, pointing at the core.
if [ -f "$CORE/opt/sqlite3_vendor/include/sqlite3.h" ]; then
  mkdir -p "$AWS/build/pkgconfig"
  # Through a link: -I and -L flags of a .pc file are split at the space of an unpacked core's path.
  ln -sfn "$CORE/opt/sqlite3_vendor" "$AWS/build/sqlite3_vendor"
  printf 'prefix=%s\nName: SQLite\nDescription: SQLite (core sqlite3_vendor)\nVersion: %s\nLibs: -L${prefix}/lib -lsqlite3\nCflags: -I${prefix}/include\n' \
    "$AWS/build/sqlite3_vendor" "$(sed -n 's/^#define SQLITE_VERSION *"\(.*\)"/\1/p' "$CORE/opt/sqlite3_vendor/include/sqlite3.h")" \
    > "$AWS/build/pkgconfig/sqlite3.pc"
  PKG_CONFIG_LIBDIR+="$AWS/build/pkgconfig:"
fi
export PKG_CONFIG_LIBDIR="${PKG_CONFIG_LIBDIR%:}"
# Some packages include a third-party header without finding the library through CMake
# (nav2_route: <nanoflann.hpp>, <nlohmann/json.hpp>), relying on /usr/include as on Ubuntu,
# where the -dev packages put them. The add-on's prefixes play that part here, for the build.
# The core's Eigen likewise (gz-sensors: <eigen3/Eigen/Core>, Ubuntu's /usr/include/eigen3 layout).
export CPATH="${dep_includes}$CORE/opt/eigen/include"

# shellcheck source=tools/colcon_args.sh
source "$ROOT/tools/colcon_args.sh"
# Apple's linker keeps every dylib it is given, however little it uses; GNU's (Ubuntu's gcc passes
# --as-needed) drops the unused ones. Nav2 packages link all of nav2_costmap_2d's exported libraries, `layers`
# (a plugin library) among them, so there it is loaded at start-up, as a dependency, and pluginlib cannot load
# it again as a plugin ("no factory exists for VoxelLayer") in a composed container. -dead_strip_dylibs is
# --as-needed. (A workspace built on the prefix that loads Nav2 plugins into containers needs the same.)
COLCON_CMAKE_ARGS+=(
  "-DCMAKE_SHARED_LINKER_FLAGS=-Wl,-dead_strip_dylibs"
  "-DCMAKE_MODULE_LINKER_FLAGS=-Wl,-dead_strip_dylibs"
  "-DCMAKE_EXE_LINKER_FLAGS=-Wl,-dead_strip_dylibs"
)
meta=()
[ -f "$ROOT/addons/$addon/colcon.meta" ] && meta=(--metas "$ROOT/addons/$addon/colcon.meta")

cd "$AWS"
python3 -m colcon build \
  ${meta[@]+"${meta[@]}"} \
  --merge-install \
  --install-base install \
  --parallel-workers "${PARALLEL_WORKERS:-$(sysctl -n hw.ncpu)}" \
  --event-handlers console_cohesion+ summary+ \
  --cmake-args "${COLCON_CMAKE_ARGS[@]}" \
  "$@"

# The add-on's *_vendor packages' bundled libraries: their licence texts (as for the core, package.sh).
bundled=(); [ -f "$ROOT/addons/$addon/vendor_bundled.txt" ] && bundled=("$ROOT/addons/$addon/vendor_bundled.txt")
"$ROOT/tools/vendor_licenses.sh" "$AWS" ${bundled[@]+"${bundled[@]}"}
# An add-on's own finishing step for the install tree (addons/<name>/post_build.sh), if any.
if [ -x "$ROOT/addons/$addon/post_build.sh" ]; then
  "$ROOT/addons/$addon/post_build.sh" "$AWS"
fi
