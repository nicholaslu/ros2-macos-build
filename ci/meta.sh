#!/usr/bin/env bash
# Names and labels of this build, as key=value lines (the workflow appends them to
# $GITHUB_OUTPUT). Derived from the tag (on a tag build) or from the repos file's
# pin (on a branch build), so nothing is spelled out twice.
#
#   ci/meta.sh [--addon <name>]
#
# Also prints rosbase_archive and rosbase_sums: the ros-base archive made from the same build
# (ros2-<distro>-ros-base-<slug without the distro>-macos-<arch>, e.g. ros2-jazzy-ros-base-20260618-macos-arm64)
# and its checksum file (SHA256SUMS-ros-base-<slug without the distro>.txt).
#
# --addon also prints addon_archive: the add-on's archive name for this core, with the core's slug
# (ros2-<distro>-<addon>-<slug without the distro>-macos-<arch>, e.g. ros2-jazzy-nav2-20260618-macos-arm64)
# and addon_sums (SHA256SUMS-<addon>-<slug without the distro>.txt).
#
# Reads GITHUB_REF and GITHUB_SHA (defaults: the current branch and commit). On a tag
# build it fails unless the tag is release-<distro>-<YYYYMMDD>[-<build>] and agrees
# with the pin. Release tags mirror ros2/ros2's scheme, with a trailing build number
# for respins of the same upstream release: release-humble-20260914-1.
#
# The upstream release's own title ("ROS 2 Jazzy Jalisco - Patch Release 8") names the
# GitHub release; it is read with `gh api` (GH_TOKEN) and falls back to the tag.
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

addon=""
if [[ "${1:-}" == --addon ]]; then addon="${2:?usage: ci/meta.sh [--addon <name>]}"; fi

pinned="$(ros2_pin)"
if [[ -z "$pinned" ]]; then
  echo "::error file=ros2_macos.repos::missing '# ros2-release:' pin comment" >&2
  exit 1
fi
ref="${GITHUB_REF:-refs/heads/$(git -C "$CI_ROOT" branch --show-current)}"
sha="${GITHUB_SHA:-$(git -C "$CI_ROOT" rev-parse HEAD)}"

if [[ "$ref" == refs/tags/* ]]; then
  tag="${ref#refs/tags/}"
  if [[ ! "$tag" =~ ^release-([a-z]+)-([0-9]{8})(-([0-9]+))?$ ]]; then
    echo "::error::tag '$tag' does not match release-<distro>-<YYYYMMDD>[-<build>]" >&2
    exit 1
  fi
  distro="${BASH_REMATCH[1]}"
  date="${BASH_REMATCH[2]}"
  build="${BASH_REMATCH[4]:-}"
  upstream="release-${distro}-${date}"

  # Guard against tagging a release the repos file was never synced to.
  if [[ "$upstream" != "$pinned" ]]; then
    echo "::error::tag targets '$upstream' but ros2_macos.repos is pinned to '$pinned'" >&2
    exit 1
  fi

  upstream_name="$(gh api "repos/ros2/ros2/releases/tags/${upstream}" --jq .name 2> /dev/null || true)"
  [[ -n "$upstream_name" ]] || upstream_name="$upstream"

  # An unsuffixed tag is the normal case and gets clean names; the suffix only appears
  # on respins of the same upstream release, and then shows up in the asset names too.
  if [[ -n "$build" ]]; then
    slug="${distro}-${date}-${build}"
    upstream_name="${upstream_name} (build ${build})"
  else
    slug="${distro}-${date}"
  fi
  echo "release=true"
  echo "tag=${tag}"
  echo "name=${upstream_name}"
else
  distro="${pinned#release-}"; distro="${distro%%-*}"
  upstream="$pinned"
  slug="${distro}-${sha:0:7}"
  echo "release=false"
fi

echo "slug=${slug}"
echo "distro=${distro}"
echo "upstream=${upstream}"
echo "archive=ros2-${slug}-macos-$(uname -m)"
echo "rosbase_archive=ros2-${distro}-ros-base-${slug#"${distro}"-}-macos-$(uname -m)"
echo "rosbase_sums=SHA256SUMS-ros-base-${slug#"${distro}"-}.txt"
if [[ -n "$addon" ]]; then
  echo "addon_archive=ros2-${distro}-${addon}-${slug#"${distro}"-}-macos-$(uname -m)"
  echo "addon_sums=SHA256SUMS-${addon}-${slug#"${distro}"-}.txt"
fi
