#!/usr/bin/env bash
# Make a relocatable prefix from ws/install in out/<name>, check it, and archive
# it as out/<name>.tar.zst.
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

# As in build.sh, plus icons: data only (rqt's icon themes, deps/icons), no headers.
DEPS=(tinyxml2 eigen bullet openssl opencv boost sdl2 ogg theora qt5 icons)
dep_args=()
for d in "${DEPS[@]}"; do dep_args+=(--dep "$d=$ROOT/.deps/$d"); done
# Graphviz: the dot program rqt_graph runs, put on PATH (deps/graphviz).
dep_args+=(--path-dep "graphviz=$ROOT/.deps/graphviz")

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

# The release archive: <name>.tar.zst with <name>/ as its single top directory.
ZSTD="$(command -v zstd || echo "$(brew --prefix)/bin/zstd")"
rm -f "$OUT.tar.zst"
tar -C "$(dirname "$OUT")" -cf - "$NAME" | "$ZSTD" -q -19 -T0 -o "$OUT.tar.zst"
echo "archive: $OUT.tar.zst ($(du -h "$OUT.tar.zst" | cut -f1))"
