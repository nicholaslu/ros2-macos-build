#!/usr/bin/env bash
# Cache key for .deps: everything that determines what deps/build_all.sh produces.
#
#   ci/key.sh              # human-readable description, then "key=<cache key>"
#   ci/key.sh --key        # just the cache key
#   ci/key.sh --paths      # the directories to cache, one per line (relative to the repository)
#   ci/key.sh --addon <name> [--key|--paths]   # the same for an add-on's own prefixes (below)
#
# What goes in, and why:
#   - every file under deps/ (versions, checksums, patches, build scripts), and the
#     pinned build tools (requirements-*.txt: cmake, numpy, ...);
#   - the distro's Python, down to the patch version: PySide2 and its generator are
#     compiled against that interpreter's headers;
#   - Xcode version, SDK version and SDK build (the prefixes are compiled against the
#     SDK), the CPU architecture and MACOSX_DEPLOYMENT_TARGET;
#   - Homebrew's llvm version: libclang parses Qt's headers when PySide2 is generated,
#     and the cached shiboken2 links it;
#   - the absolute path of the repository: .deps/<name> prefixes are copied into the
#     package, but a cached tree is only known to work where it was built.
# No restore-keys: a cache for a different input is never taken as a starting point,
# because ci/deps.sh would rebuild every prefix anyway.
#
# An add-on's prefixes (.deps/<name> of addons/<name>/deps.txt) are built against the unpacked
# core, so the key holds what they use of it instead of the Python and llvm: the files of
# addons/common.sh, addons/build_deps.sh, deps/common.sh, deps/licenses.sh, addons/<name>/deps, deps.txt, requires.txt (and the deps and deps.txt of the add-ons it requires) and requirements-build.txt, and deps/boost, deps/eigen, deps/qt5 (the core's
# libraries they link and include), plus the toolchain lines above. It does not hold the core's
# slug: a new core with the same Boost and Eigen reuses the cache.
#
# Needs the Homebrew formulae of ci/setup.sh (for the Python and llvm versions).
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"

addon=""
if [[ "${1:-}" == --addon ]]; then
  addon="${2:?usage: ci/key.sh --addon <name> [--key|--paths]}"
  shift 2
  [[ -f "addons/$addon/deps.txt" ]] || { echo "no add-on $addon" >&2; exit 2; }
fi

if [[ "${1:-}" == --paths ]]; then
  if [[ -n "$addon" ]]; then addon_deps "$addon" | sed 's|^|.deps/|'; else printf '.deps/%s\n' "${DEPS[@]}"; fi
  exit 0
fi

if [[ -n "$addon" ]]; then
  # The pinned build tools of the add-on (meson, pkgconf, ...) run in its deps' builds.
  tools=(); [[ -f "addons/$addon/requirements-build.txt" ]] && tools=("addons/$addon/requirements-build.txt")
  # The add-ons it requires are part of what its prefixes are built against (their opt/ prefixes are found there): their
  # third-party recipes and the list of what it requires go in.
  [[ -f "addons/$addon/requires.txt" ]] && tools+=("addons/$addon/requires.txt")
  while read -r r; do
    [[ -z "$r" ]] || tools+=("addons/$r/deps" "addons/$r/deps.txt")
  done < <(addon_requires "$addon")
  files_hash="$(find addons/common.sh addons/build_deps.sh deps/common.sh deps/licenses.sh "addons/$addon/deps" "addons/$addon/deps.txt" ${tools[@]+"${tools[@]}"} deps/boost deps/eigen deps/qt5 \
      -type f ! -name '.DS_Store' -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256 | shasum -a 256 | cut -c1-16)"
  description="$(cat <<EOF
addon:      $addon ($(ros2_distro))
deps files: $files_hash
xcode:      $(xcodebuild -version | tr '\n' ' ')
sdk:        $(xcrun --show-sdk-version) ($(xcrun --show-sdk-build-version))
arch:       $(uname -m)
target:     ${MACOSX_DEPLOYMENT_TARGET:-14.0}
path:       $CI_ROOT
EOF
)"
  digest="$(printf '%s\n' "$description" | shasum -a 256 | cut -c1-16)"
  key="addon-$addon-deps-v1-$(ros2_distro)-$digest"
  case "${1:-}" in
    --key) echo "$key" ;;
    "")    echo "$description"; echo "key=$key" ;;
    *)     echo "usage: ci/key.sh --addon <name> [--key|--paths]" >&2; exit 2 ;;
  esac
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
