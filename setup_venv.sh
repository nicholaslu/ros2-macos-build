#!/bin/bash
# Create .venv, the Python environment the workspace is built with.
#
# The prefix is tied to this interpreter's minor version (extension modules are
# built for its ABI), so it is the one Ubuntu uses for the distro, read from the
# `# ros2-release:` pin in ros2_macos.repos: Humble -> Ubuntu 22.04 -> 3.10,
# Jazzy -> Ubuntu 24.04 -> 3.12, Lyrical -> Ubuntu 26.04 -> 3.14. Override with PYTHON_MINOR=3.x, or the
# interpreter with PYTHON=/path/to/python3.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
distro="$(sed -n 's/^# ros2-release:[[:space:]]*release-\([a-z]*\)-.*/\1/p' "$ROOT/ros2_macos.repos")"
case "$distro" in
  humble) default_minor=3.10 ;;
  jazzy)  default_minor=3.12 ;;
  lyrical) default_minor=3.14 ;;
  *)      default_minor="" ;;
esac
PYTHON_MINOR="${PYTHON_MINOR:-$default_minor}"
[[ -n "$PYTHON_MINOR" ]] || { echo "no Python version known for distro '$distro': set PYTHON_MINOR" >&2; exit 1; }
PYTHON="${PYTHON:-$(brew --prefix "python@$PYTHON_MINOR")/bin/python$PYTHON_MINOR}"
VENV="$ROOT/.venv"

have="$("$PYTHON" -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
[[ "$have" == "$PYTHON_MINOR" ]] || { echo "need Python $PYTHON_MINOR, $PYTHON is $have" >&2; exit 1; }

[[ -d "$VENV" ]] || "$PYTHON" -m venv "$VENV"
"$VENV/bin/python" -m pip install -q --upgrade pip
"$VENV/bin/python" -m pip install -q -r "$ROOT/requirements-build.txt"
"$VENV/bin/python" -c 'import sys; print("venv ready:", sys.version.split()[0])'
