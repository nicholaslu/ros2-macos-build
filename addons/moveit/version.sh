#!/usr/bin/env bash
# The add-on's version as `ros2-macos-addon list` shows it: MoveIt's, from addon.repos.
set -euo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
echo "MoveIt $(awk '/ros-planning\/moveit2:/ {f=1} f && /version:/ {print $2; exit}' "$dir/addon.repos")"
