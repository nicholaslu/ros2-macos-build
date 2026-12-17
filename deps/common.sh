# Sourced by deps/*/build.sh. Builds third-party C/C++ libraries into
# .deps/<name>, a prefix with headers and CMake/pkg-config files, which build.sh
# puts on CMAKE_PREFIX_PATH and package.sh ships as opt/<name>.
#
# These are the libraries Ubuntu users get from apt -dev packages. They are built
# here rather than taken from Homebrew: the prefix must run without Homebrew,
# and an overlay built on top of it must compile against the same headers the
# shipped libraries were built from. Versions follow the Ubuntu release of the
# distro (Jazzy: 24.04) unless a build script says otherwise.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEPS="$ROOT/.deps"
DL="$DEPS/downloads"
VENV="$ROOT/.venv"
[[ -x "$VENV/bin/cmake" ]] || { echo "run ./setup_venv.sh first (it provides cmake)" >&2; exit 1; }

# Xcode only: no Homebrew on PATH, so nothing is found there by accident.
export PATH="$VENV/bin:/usr/bin:/bin:/usr/sbin:/sbin"
SDKROOT="$(xcrun --show-sdk-path)"
export SDKROOT
export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-14.0}"
export CMAKE_TOOLCHAIN_FILE="$ROOT/deps/no-homebrew.cmake"
# install_licenses, install_licenses_in, license_info: the licence texts of every prefix.
source "$ROOT/deps/licenses.sh"
JOBS="${PARALLEL_WORKERS:-$(sysctl -n hw.ncpu)}"
ARCH="$(uname -m)"

fetch() {  # fetch <url> <sha256> [file name]; prints the downloaded path
  local url=$1 sha=$2 name=${3:-${1##*/}}
  mkdir -p "$DL"
  if [[ ! -f "$DL/$name" ]]; then
    # Retries ride out a dropped connection; the explicit '|| exit' matters because
    # callers run fetch inside $( ), where bash 3.2 does not apply set -e.
    curl -sSfL --retry 5 --retry-all-errors --retry-delay 10 --connect-timeout 30 -o "$DL/$name.part" "$url" || { echo "download failed: $url" >&2; rm -f "$DL/$name.part"; exit 1; }
    mv -f "$DL/$name.part" "$DL/$name"
  fi
  echo "$sha  $DL/$name" | shasum -a 256 -c -s || { echo "checksum mismatch: $name" >&2; exit 1; }
  echo "$DL/$name"
}

unpack() {  # unpack <archive> <dir>; extracts with the top directory stripped
  rm -rf "$2" && mkdir -p "$2"
  tar -xf "$1" -C "$2" --strip-components 1
}

make_relocatable() {  # make_relocatable <prefix>
  # The prefix is copied into the ROS package at another path, so its metadata
  # must not name the path it was installed to: pkg-config files get
  # ${pcfiledir}-relative prefixes, CMake files ${CMAKE_CURRENT_LIST_DIR}-relative
  # ones. Fails if the install path is left in any other text file.
  python3 - "$1" <<'PY'
import os, sys
prefix = os.path.realpath(sys.argv[1])
left = []
for d, _, names in os.walk(prefix):
    for n in names:
        p = os.path.join(d, n)
        if os.path.islink(p):
            continue
        try:
            text = open(p, encoding="utf-8").read()
        except (UnicodeDecodeError, IsADirectoryError):
            continue
        if prefix not in text:
            continue
        rel = os.path.relpath(prefix, d)
        if n.endswith(".pc"):
            new = text.replace(prefix, "${pcfiledir}/" + rel)
        elif n.endswith(".cmake"):
            new = text.replace(prefix, "${CMAKE_CURRENT_LIST_DIR}/" + rel)
        else:
            left.append(p)
            continue
        open(p, "w", encoding="utf-8").write(new)
if left:
    sys.exit("install path left in:\n  " + "\n  ".join(left))
PY
}

cmake_install() {  # cmake_install <src> <prefix> [cmake args...]
  local src=$1 prefix=$2; shift 2
  local build="$DEPS/build/$(basename "$prefix")"
  rm -rf "$build" "$prefix"
  cmake -S "$src" -B "$build" -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$prefix" -DCMAKE_INSTALL_LIBDIR=lib \
    -DCMAKE_INSTALL_NAME_DIR=@rpath \
    -DCMAKE_OSX_ARCHITECTURES="$ARCH" -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOSX_DEPLOYMENT_TARGET" \
    -DCMAKE_FIND_FRAMEWORK=LAST \
    -Wno-dev "$@"
  cmake --build "$build" --parallel "$JOBS"
  cmake --install "$build"
  rm -rf "$build"
  make_relocatable "$prefix"
}
