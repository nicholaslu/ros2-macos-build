#!/usr/bin/env bash
# Write the GitHub release's description to stdout.
#
#   ci/release-notes.sh
#
# Takes DISTRO, UPSTREAM, ARCHIVE and SLUG from the environment (the outputs of ci/meta.sh).
# The build configuration is read from the machine and the repository, so the notes
# cannot drift from what was built.
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

: "${DISTRO:?}" "${UPSTREAM:?}" "${ARCHIVE:?}" "${SLUG:?}"
release="${SLUG#"${DISTRO}"-}"   # the slug without the distro: what the add-on archives carry
minor="$(python_minor)"
target="${MACOSX_DEPLOYMENT_TARGET:-14.0}"
xcode="$(xcodebuild -version | tr '\n' ' ' | sed 's/ *$//')"
sdk="$(xcrun --show-sdk-version)"

cat <<EOF
ROS 2 \`${DISTRO}\` for macOS on Apple silicon, built from source into one relocatable
prefix: unpack it anywhere, source its setup script, and it runs without Homebrew and
without \`DYLD_LIBRARY_PATH\`.

## Upstream

Package versions match [\`${UPSTREAM}\`](https://github.com/ros2/ros2/releases/tag/${UPSTREAM}),
except for a small set of macOS patches (see \`patches/\` on the \`${DISTRO}\` branch), the
packages ROS releases but \`ros2.repos\` does not list (\`vision_opencv\`, \`rqt_image_view\`:
the version \`apt install\` gives on Ubuntu), and the omission of \`rosidl_rust\`.

## Build configuration

| | |
|---|---|
| Architecture | $(uname -m) |
| macOS deployment target | ${target} |
| Built with | ${xcode}, macOS SDK ${sdk} |
| Python | ${minor} (the version Ubuntu ships for ${DISTRO}) |

## Use

\`\`\`
shasum -a 256 -c SHA256SUMS.txt
tar -xf ${ARCHIVE}.tar.xz
python${minor} -m venv ~/ros2-venv
~/ros2-venv/bin/pip install -r requirements-runtime.txt   # from the \`${DISTRO}\` branch
source ~/ros2-venv/bin/activate
source ${ARCHIVE}/setup.bash      # or setup.zsh
\`\`\`

Unpack with \`tar\` as above, not by double-clicking in the Finder: the Finder passes the
quarantine flag of a browser download on to every file, and Gatekeeper then stops the
prefix's programs (ad hoc signed, not notarized). \`xattr -dr com.apple.quarantine <prefix>\`
clears it.

Any arm64 CPython ${minor} works (python.org, Homebrew, uv); the extension modules are
built for its ABI. See the \`${DISTRO}\` branch's README, "Using the prefix".

## Assets

- \`${ARCHIVE}.tar.xz\`: the prefix, with Qt, OpenCV, PySide2, Bullet, OpenSSL and the
  headers and CMake files of each, so workspaces can be built on top of it.
- \`SHA256SUMS.txt\`: checksum of the archive.

Verify downloads against \`SHA256SUMS.txt\`.

## Add-ons

Big stacks are separate archives of this release, for this exact core: \`ros2-${DISTRO}-<name>-${release}-macos-$(uname -m).tar.xz\`
(checksums in \`SHA256SUMS-<name>-${release}.txt\`; \`${release}\` is the release's date). Unpack one into the directory the core is in; it adds files to the
core's prefix and never replaces one. \`ros2-macos-addon list | check | remove <name>\` manages them;
see "Add-ons" in the \`${DISTRO}\` branch's README.
EOF
