#!/usr/bin/env bash
# The add-on's version as `ros2-macos-addon list` shows it: PCL's and perception_pcl's, from addon.repos and the PCL build script.
set -euo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
pcl="$(sed -n 's/^PCL_VERSION=//p' "$dir/deps/pcl/build.sh")"
echo "PCL $pcl (perception_pcl $(awk '/ros-perception\/perception_pcl:/ {f=1} f && /version:/ {print $2; exit}' "$dir/addon.repos"))"
