#!/usr/bin/env bash
# Make relocatable prefixes from ws/install in out/<name>, check them, and archive each as
# out/<name>.tar.xz: the desktop prefix (everything the build has: Ubuntu's desktop) and the
# ros-base prefix (the packages of ros2/variants' ros_base and what they need: Ubuntu's ros-base;
# tools/rosbase.py), cut from the same build.
#
#   ./package.sh [name [ros-base name]]
#   # defaults: ros2-<distro>-macos-<arch>, ros2-<distro>-ros-base-<date>-macos-<arch>
#   # (the slug of the first name, <distro>-<date>, with ros-base after the distro)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHON_VENV="${PYTHON_VENV:-$ROOT/.venv}"   # ./setup_venv.sh
PY="$PYTHON_VENV/bin/python3"
distro="$(sed -n 's/^# ros2-release:[[:space:]]*release-\([a-z]*\)-.*/\1/p' "$ROOT/ros2_macos.repos")"
NAME="${1:-ros2-$distro-macos-$(uname -m)}"
slug="${NAME#ros2-}"; slug="${slug%-macos-*}"
if [[ "$slug" == "$distro" ]]; then rest=""; else rest="-${slug#"$distro"-}"; fi
RB_NAME="${2:-ros2-$distro-ros-base$rest-macos-$(uname -m)}"
OUT="$ROOT/out/$NAME"
RB_OUT="$ROOT/out/$RB_NAME"
SITE="$("$PY" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

# deps/list.sh: the libraries build.sh built against, plus data (icons) and programs put on PATH
# (Graphviz's dot, which rqt_graph runs).
source "$ROOT/deps/list.sh"
dep_args=()
for d in "${DEPS_LIBS[@]}" "${DEPS_DATA[@]}"; do dep_args+=(--dep "$d=$ROOT/.deps/$d"); done
for d in "${DEPS_PROGRAMS[@]}"; do dep_args+=(--path-dep "$d=$ROOT/.deps/$d"); done

# The *_vendor packages' bundled libraries: their licence texts from the sources the build fetched.
"$ROOT/tools/vendor_licenses.sh" "$ROOT/ws"
# The licence texts of PySide2 and shiboken2 (deps/pyside2/build.sh); the other prefixes carry theirs.
"$PY" "$ROOT/tools/package.py" "$ROOT/ws/install" "$OUT" \
  --python-site "$SITE" --build-python "$PY" \
  --licenses "pyside2=$ROOT/.deps/pyside2/share/licenses/pyside2" \
  --distro "$distro" --requirements "$ROOT/requirements-runtime.txt" --dev-tools "$ROOT/requirements-dev-tools.txt" \
  "${dep_args[@]}"
# The ros-base prefix: the same install, cut to the closure of ros_base (no Qt, OpenCV, PySide2,
# RViz, rqt); the third-party prefixes it needs are picked from the same --dep list, and
# package.py fails if a file of it needs something that was left out.
"$PY" "$ROOT/tools/package.py" "$ROOT/ws/install" "$RB_OUT" --build-python "$PY" \
  --variant ros-base --build-dir "$ROOT/ws/build" --variants-dir "$ROOT/variants" \
  --distro "$distro" --requirements "$ROOT/requirements-ros-base.txt" --dev-tools "$ROOT/requirements-dev-tools.txt" \
  "${dep_args[@]}"
# Who this core is, for the add-ons built on it (tools/addon.py, README "Add-ons"): the
# release slug from the archive name, and a hash of the file list.
# The variant is part of it: add-ons are built on desktop and refuse ros-base by name.
"$PY" "$ROOT/tools/addon.py" core-info "$OUT" "$slug" desktop
"$PY" "$ROOT/tools/addon.py" core-info "$RB_OUT" "$slug" ros-base
for prefix in "$OUT" "$RB_OUT"; do
  "$PY" "$ROOT/tools/check_relocatable.py" "$prefix" \
    --forbid "$HOME" --forbid "$(brew --prefix)"
done

# The release archive: <name>.tar.xz with <name>/ as its single top directory. xz, not zstd: macOS's
# own tar and the Finder open it (they need a zstd program for .tar.zst, which only Homebrew has).
for archive in "$NAME" "$RB_NAME"; do
  rm -f "$ROOT/out/$archive.tar.xz"
  /usr/bin/tar -C "$ROOT/out" -cJf "$ROOT/out/$archive.tar.xz" --options xz:compression-level=9,xz:threads=0 "$archive"
  echo "archive: $ROOT/out/$archive.tar.xz ($(du -h "$ROOT/out/$archive.tar.xz" | cut -f1))"
done
