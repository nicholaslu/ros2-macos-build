#!/usr/bin/env bash
# Cache key for .deps: everything that determines what deps/build_all.sh produces.
#
#   ci/key.sh              # human-readable description, then "key=<cache key>"
#   ci/key.sh --key        # just the cache key
#   ci/key.sh --paths      # the directories to cache, one per line (relative to the repository)
#
# What goes in, and why:
#   - every file under deps/ (versions, checksums, patches, build scripts), and the
#     pinned build tools (requirements-*.txt: cmake, numpy, ...);
#   - the distro's Python, down to the patch version: PySide6 and its generator are
#     compiled against that interpreter's headers;
#   - Xcode version, SDK version and SDK build (the prefixes are compiled against the
#     SDK), the CPU architecture and MACOSX_DEPLOYMENT_TARGET;
#   - Homebrew's llvm version (its clang-c headers) and the Xcode version above (its libclang
#     parses Qt's headers when PySide6 is generated),
#     and the cached shiboken6 links it;
#   - the absolute path of the repository: .deps/<name> prefixes are copied into the
#     package, but a cached tree is only known to work where it was built.
# No restore-keys: a cache for a different input is never taken as a starting point,
# because ci/deps.sh would rebuild every prefix anyway.
#
# Needs the Homebrew formulae of ci/setup.sh (for the Python and llvm versions).
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"

if [[ "${1:-}" == --paths ]]; then
  printf '.deps/%s\n' "${DEPS[@]}"
  exit 0
fi

minor="$(python_minor)"
py="$(brew --prefix "python@$minor")/bin/python$minor"
files_hash="$(find deps requirements-build.txt requirements-runtime.txt -type f ! -name '.DS_Store' -print0 \
  | LC_ALL=C sort -z | xargs -0 shasum -a 256 | shasum -a 256 | cut -c1-16)"

description="$(cat <<EOF
distro:     $(ros2_distro)
deps files: $files_hash
python:     $("$py" -c 'import platform; print(platform.python_version())')
xcode:      $(xcodebuild -version | tr '\n' ' ')
sdk:        $(xcrun --show-sdk-version) ($(xcrun --show-sdk-build-version))
llvm:       $(brew list --versions llvm)
arch:       $(uname -m)
target:     ${MACOSX_DEPLOYMENT_TARGET:-14.0}
path:       $CI_ROOT
EOF
)"
digest="$(printf '%s\n' "$description" | shasum -a 256 | cut -c1-16)"
key="deps-v1-$(ros2_distro)-py$minor-$digest"

case "${1:-}" in
  --key) echo "$key" ;;
  "")    echo "$description"; echo "key=$key" ;;
  *)     echo "usage: ci/key.sh [--key|--paths]" >&2; exit 2 ;;
esac
