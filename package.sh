#!/usr/bin/env bash
# Make a relocatable prefix from ws/install in out/<name>, check it, and archive
# it as out/<name>.tar.xz.
#
#   ./package.sh [name]          # default: ros2-<distro>-macos-<arch>
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHON_VENV="${PYTHON_VENV:-$ROOT/.venv}"   # ./setup_venv.sh
PY="$PYTHON_VENV/bin/python3"
distro="$(sed -n 's/^# ros2-release:[[:space:]]*release-\([a-z]*\)-.*/\1/p' "$ROOT/ros2_macos.repos")"
NAME="${1:-ros2-$distro-macos-$(uname -m)}"
OUT="$ROOT/out/$NAME"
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
  "${dep_args[@]}"
# Who this core is, for the add-ons built on it (tools/addon.py, README "Add-ons"): the
# release slug from the archive name, and a hash of the file list.
slug="${NAME#ros2-}"; slug="${slug%-macos-*}"
"$PY" "$ROOT/tools/addon.py" core-info "$OUT" "$slug"
"$PY" "$ROOT/tools/check_relocatable.py" "$OUT" \
  --forbid "$HOME" --forbid "$(brew --prefix)"

# The release archive: <name>.tar.xz with <name>/ as its single top directory. xz, not zstd: macOS's
# own tar and the Finder open it (they need a zstd program for .tar.zst, which only Homebrew has).
rm -f "$OUT.tar.xz"
/usr/bin/tar -C "$(dirname "$OUT")" -cJf "$OUT.tar.xz" --options xz:compression-level=9,xz:threads=0 "$NAME"
echo "archive: $OUT.tar.xz ($(du -h "$OUT.tar.xz" | cut -f1))"
