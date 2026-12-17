#!/usr/bin/env bash
# Vendor the ros_core and ros_base metapackages of ros2/variants (the definition of Ubuntu's
# ros-<distro>-ros-core / -ros-base) into variants/, at the tag rosdistro releases for the pinned
# release (the `# ros2-variants:` line of ros2_macos.repos). They are not in ros2.repos, so the
# build does not fetch them; tools/package_rosbase.py reads the copies.
#
#   tools/fetch_variants.sh            # re-reads the pin and rewrites variants/
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tag="$(sed -n 's/^# ros2-variants:[[:space:]]*\([0-9][0-9.]*\).*/\1/p' "$ROOT/ros2_macos.repos")"
[[ -n "$tag" ]] || { echo "ros2_macos.repos has no '# ros2-variants: <tag>' line" >&2; exit 1; }
sha="$(git ls-remote https://github.com/ros2/variants "refs/tags/$tag^{}" "refs/tags/$tag" | awk 'END {print $1}')"
[[ -n "$sha" ]] || { echo "no tag $tag in ros2/variants" >&2; exit 1; }
mkdir -p "$ROOT/variants"
for pkg in ros_core ros_base; do
  curl -fsSL "https://raw.githubusercontent.com/ros2/variants/$sha/$pkg/package.xml" -o "$ROOT/variants/$pkg.package.xml"
done
printf 'ros2/variants %s %s\nfetched by tools/fetch_variants.sh; the files are the unmodified package.xml of each metapackage\n' "$tag" "$sha" > "$ROOT/variants/SOURCE"
echo "variants/: ros2/variants $tag ($sha)"
