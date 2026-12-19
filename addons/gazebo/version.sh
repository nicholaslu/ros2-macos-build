#!/usr/bin/env bash
# The add-on's version as `ros2-macos-addon list` shows it: Gazebo Harmonic's, with the ros_gz release, from addon.repos.
set -euo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
echo "Gazebo Harmonic (ros_gz $(awk '/gazebosim\/ros_gz:/ {f=1} f && /version:/ {print $2; exit}' "$dir/addon.repos"))"
