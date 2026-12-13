#!/usr/bin/env bash
# The add-on's version as `ros2-macos-addon list` shows it: Nav2's, from addon.repos.
set -euo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
echo "Nav2 $(awk '/ros-planning\/navigation2:/ {f=1} f && /version:/ {print $2; exit}' "$dir/addon.repos")"
