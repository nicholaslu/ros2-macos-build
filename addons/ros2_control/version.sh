#!/usr/bin/env bash
# The add-on's version as `ros2-macos-addon list` shows it: ros2_control's, from addon.repos.
set -euo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
echo "ros2_control $(awk '/ros-controls\/ros2_control:/ {f=1} f && /version:/ {print $2; exit}' "$dir/addon.repos")"
