#!/usr/bin/env bash
# Gazebo add-on: finish the workspace install tree before packaging (addons/build.sh runs it after colcon and
# after tools/vendor_licenses.sh, which has given every *_vendor package its licence texts).
#   addons/gazebo/post_build.sh <workspace dir>
set -euo pipefail
AWS="$(cd "$1" && pwd)"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# gz command-line tool: relative config and library paths.
"${ADDON_PYTHON:-python3}" -I "$HERE/relocate_gz_tools.py" "$AWS/install"
