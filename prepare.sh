#!/usr/bin/env bash
# Fetch the sources pinned in ros2_macos.repos into ws/src and apply patches/.
#
#   ./prepare.sh          # fresh checkout; refuses if ws/src exists
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHON_VENV="${PYTHON_VENV:-$ROOT/.venv}"   # ./setup_venv.sh
SRC="$ROOT/ws/src"
if [ -e "$SRC" ]; then
  echo "$SRC exists; remove it first for a fresh checkout" >&2
  exit 1
fi
mkdir -p "$SRC"
"$PYTHON_VENV/bin/vcs" import --shallow --workers 8 --input "$ROOT/ros2_macos.repos" "$SRC"
# Fast-DDS takes Asio (header-only) from its pinned submodule: -DTHIRDPARTY_Asio=FORCE
# in colcon.meta. vcs import does not fetch submodules.
git -C "$SRC/eProsima/Fast-DDS" submodule update --init --depth 1 thirdparty/asio
cd "$ROOT/ws"
for patch in "$ROOT"/patches/*.patch; do
  # GIT_DIR: ws/ lies inside this repository, and a `git apply` run inside a
  # repository silently skips paths outside it.
  applied=$(GIT_DIR=/nonexistent git apply --verbose "$patch" 2>&1 | grep -c '^Applied patch' || true)
  files=$(grep -c '^diff --git' "$patch")
  if [ "$applied" != "$files" ]; then
    echo "error: $(basename "$patch"): applied $applied of $files files" >&2
    exit 1
  fi
  echo "applied $(basename "$patch") ($files files)"
done
# Packages of repositories we build only in part: joystick_drivers also holds a Linux
# joystick driver (joy_linux), a PS3 pad driver over Bluetooth (ps3joy), a SpaceNav
# driver, a Wiimote driver (wiimote, wiimote_msgs) and the metapackage for them; none is
# in Ubuntu's desktop, and the first four need Linux interfaces.
for pkg in joy_linux ps3joy spacenav wiimote wiimote_msgs joystick_drivers; do
  touch "$SRC/ros-drivers/joystick_drivers/$pkg/COLCON_IGNORE"
done
ln -s ../../packages "$SRC/ros2_macos_packages"
