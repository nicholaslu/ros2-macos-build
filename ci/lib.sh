# shellcheck shell=bash
# Shared by ci/*.sh (sourced). Nothing here runs a build.

CI_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
REPOS_FILE="$CI_ROOT/ros2_macos.repos"

# Homebrew is not on PATH in every shell (ssh, cron); the Apple-silicon location.
if ! command -v brew > /dev/null 2>&1 && [[ -x /opt/homebrew/bin/brew ]]; then
  PATH="/opt/homebrew/bin:$PATH"
fi

# The pin: release-<distro>-<YYYYMMDD>, from the `# ros2-release:` line.
ros2_pin() { sed -n 's/^# ros2-release:[[:space:]]*//p' "$REPOS_FILE"; }
ros2_distro() { ros2_pin | sed -n 's/^release-\([a-z]*\)-.*/\1/p'; }

# Python minor version of the distro: the one Ubuntu ships (22.04 -> 3.10,
# 24.04 -> 3.12). Keep in sync with setup_venv.sh, which does the same.
python_minor() {
  case "$(ros2_distro)" in
    humble) echo 3.10 ;;
    jazzy)  echo 3.12 ;;
    *)      echo "no Python version known for distro '$(ros2_distro)'" >&2; return 1 ;;
  esac
}

# Third-party prefixes, in build order (deps/list.sh).
# shellcheck source=deps/list.sh
source "$(dirname "${BASH_SOURCE[0]}")/../deps/list.sh"
# shellcheck disable=SC2034  # used by the scripts that source this file
DEPS=("${DEPS_ALL[@]}")

# Print a log-folding header on GitHub Actions, a plain one elsewhere.
group() { if [[ -n "${GITHUB_ACTIONS:-}" ]]; then echo "::group::$*"; else echo "=== $*"; fi; }
endgroup() { if [[ -n "${GITHUB_ACTIONS:-}" ]]; then echo "::endgroup::"; fi; }

# The environment the compile steps (deps, colcon) run in: Xcode's tools and the
# build venv only. The runner image has Homebrew packages preinstalled (cmake,
# pkgconf, boost, ...) and may set variables that point at them; none of that may
# reach a build whose output is shipped. (CMake is also told to ignore Homebrew by
# deps/no-homebrew.cmake, and tools/check_relocatable.py checks the result; this
# keeps the build from depending on either.)
#
# One exception: deps/pyside2/build.sh runs `brew --prefix llvm` to find libclang, so
# `brew` itself (and nothing else from Homebrew) is made available through a wrapper
# in .ci-bin/.
clean_build_env() {
  local real_brew
  real_brew="$(command -v brew)"
  mkdir -p "$CI_ROOT/.ci-bin"
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$real_brew" > "$CI_ROOT/.ci-bin/brew"
  chmod +x "$CI_ROOT/.ci-bin/brew"
  PATH="$CI_ROOT/.venv/bin:$CI_ROOT/.ci-bin:/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH
  unset CMAKE_PREFIX_PATH CMAKE_INCLUDE_PATH CMAKE_LIBRARY_PATH CMAKE_FRAMEWORK_PATH \
        PKG_CONFIG_PATH PKG_CONFIG_LIBDIR LIBRARY_PATH CPATH C_INCLUDE_PATH CPLUS_INCLUDE_PATH \
        CPPFLAGS CFLAGS CXXFLAGS LDFLAGS DYLD_LIBRARY_PATH DYLD_FALLBACK_LIBRARY_PATH \
        PYTHONPATH PYTHONHOME VIRTUAL_ENV CONDA_PREFIX \
        HOMEBREW_PREFIX HOMEBREW_CELLAR HOMEBREW_REPOSITORY CC CXX \
        AMENT_PREFIX_PATH COLCON_PREFIX_PATH ROS_DISTRO
}

# Parallelism: every core of the runner (3 on GitHub's M1 runner).
cpu_count() { sysctl -n hw.ncpu; }

# --- add-ons (addons/<name>, see README "Add-ons") ---------------------------------------
# Archive name of an add-on for this build's core (the core's slug is in it): from ci/meta.sh, the one place
# that knows the slug: ros2-jazzy-nav2-20260618-macos-arm64, ros2-jazzy-nav2-<sha7>-macos-arm64 on a branch.
addon_archive() { "$CI_ROOT/ci/meta.sh" --addon "$1" | sed -n 's/^addon_archive=//p'; }
addon_sums() { "$CI_ROOT/ci/meta.sh" --addon "$1" | sed -n 's/^addon_sums=//p'; }
# The add-ons an add-on requires (addons/<name>/requires.txt), required ones first, one per line; fails on an unknown name or a cycle.
addon_requires() { python3 "$CI_ROOT/tools/addon.py" requires "$1"; }
# Third-party prefixes of an add-on, in build order (addons/<name>/deps.txt).
addon_deps() { grep -v -E '^[[:space:]]*(#|$)' "$CI_ROOT/addons/$1/deps.txt"; }
# The unpacked core an add-on is built on. A path with a space, as a user may have it.
# shellcheck disable=SC2034  # used by the ci/addon-*.sh scripts that source this file
ADDON_SCRATCH="$CI_ROOT/.addon-scratch/core prefix"
