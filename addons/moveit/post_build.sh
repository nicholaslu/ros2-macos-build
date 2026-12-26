#!/usr/bin/env bash
# MoveIt add-on: finish the workspace install tree before packaging (addons/build.sh runs it after colcon).
#   addons/moveit/post_build.sh <workspace dir>
# Ships what is not BSD, MIT or Apache-2.0 (and where a package.xml and its files differ) as share/licenses/moveit/NOTES.md.
set -euo pipefail
AWS="$(cd "$1" && pwd)"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$AWS/install/share/licenses/moveit"
cp "$HERE/LICENSE-NOTES.md" "$AWS/install/share/licenses/moveit/NOTES.md"
# ruckig (MIT) installs no licence file: its notice must go with the library.
mkdir -p "$AWS/install/share/ruckig"
cp "$AWS/src/pantor/ruckig/LICENSE" "$AWS/install/share/ruckig/LICENSE"
