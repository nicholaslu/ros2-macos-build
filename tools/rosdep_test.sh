#!/usr/bin/env bash
# Check that rosdep knows what a prefix provides (README, "rosdep").
#
#   tools/rosdep_test.sh <prefix> <python venv> [desktop|ros-base]
#
# The venv needs requirements-dev-tools.txt (rosdep). Everything happens in a scratch HOME: the prefix is
# sourced, ros2-macos-rosdep-init writes the sources and runs `rosdep update`, and
# `rosdep install --from-paths src --ignore-src -y --simulate` runs on a sample workspace whose
# package.xml files depend on things the prefix has (rclcpp, sensor_msgs, eigen, python3-numpy,
# python3-yaml, tf2_ros) and on two keys it does not: a pip key and a Homebrew key. Simulate lists only
# those two. Nothing is installed (no brew, no pip). Then what each archive provides is checked
# (OpenCV and Qt keys: the desktop archive has them, the ros-base archive does not), and controls: the
# default rosdistro sources alone would install Homebrew's Eigen and have no osx rule for python3-numpy.
# Needs network access (rosdep update reads rosdistro from GitHub) and Homebrew (rosdep's installer
# for osx runs `brew`).
set -uo pipefail
PREFIX="$(cd "$1" && pwd -P)"
VENV="$(cd "$2" && pwd -P)"
VARIANT="${3:-desktop}"
[[ "$VARIANT" == desktop || "$VARIANT" == ros-base ]] || { echo "variant: desktop or ros-base" >&2; exit 2; }

BREW_DIR="$(dirname "$(command -v brew || echo /opt/homebrew/bin/brew)")"
export PATH="$BREW_DIR:$PATH"
# Two keys the prefix does not provide: python3-lxml (osx rule: pip lxml) and a key whose osx rule is a
# Homebrew formula this machine does not have (rosdep skips what is installed).
PIP_KEY=python3-lxml
BREW_KEY="" BREW_FORMULA=""
for candidate in libdmtx-dev:libdmtx cppunit:cppunit fltk:fltk freeimage:freeimage jasper:jasper libdc1394-dev:libdc1394 libgsl:gsl; do
  if ! brew list --formula "${candidate#*:}" > /dev/null 2>&1; then BREW_KEY="${candidate%%:*}"; BREW_FORMULA="${candidate#*:}"; break; fi
done
[[ -n "$BREW_KEY" ]] || { echo "every candidate Homebrew formula is installed here; add another to tools/rosdep_test.sh" >&2; exit 2; }
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ros2-rosdep.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/home" "$WORK/ws/src"

pkg() {  # pkg <name> <depend|exec_depend> <key>...
  local name=$1 tag=$2; shift 2
  mkdir -p "$WORK/ws/src/$name"
  {
    echo '<?xml version="1.0"?>'
    echo '<package format="3"><name>'"$name"'</name><version>0.0.1</version><description>rosdep test</description>'
    echo '<maintainer email="nobody@example.com">test</maintainer><license>Apache-2.0</license>'
    for d in "$@"; do echo "<$tag>$d</$tag>"; done
    echo '<export><build_type>ament_cmake</build_type></export></package>'
  } > "$WORK/ws/src/$name/package.xml"
}
# `<depend>` of a key that rosdep resolves to Homebrew packages is skipped by rosdep 0.27 on Python 3 (the
# resolution is a map iterator that the three uses of the key, as build, build_export and exec dependency,
# exhaust): the Homebrew key is an `<exec_depend>`.
pkg uses_prefix depend rclcpp sensor_msgs eigen python3-numpy python3-yaml tf2_ros
pkg needs_more exec_depend "$PIP_KEY" "$BREW_KEY"
echo "expected to be missing: $PIP_KEY (pip lxml), $BREW_KEY (brew $BREW_FORMULA)"

run() {  # run <sources dir> <command...>: the prefix sourced, in the scratch HOME
  local sources=$1; shift
  # brew itself must be found: rosdep's homebrew installer runs it (simulate only reads).
  env -i PATH="$BREW_DIR:/usr/bin:/bin:/usr/sbin:/sbin" TERM="${TERM:-dumb}" HOME="$WORK/home" TMPDIR="${TMPDIR:-/tmp}" \
      HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 \
      PREFIX="$PREFIX" VENV="$VENV" SOURCES="$sources" bash -c '
    set +u
    source "$VENV/bin/activate"
    source "$PREFIX/setup.bash"
    [ -z "$SOURCES" ] || export ROSDEP_SOURCE_PATH="$SOURCES"
    "$@"' _ "$@"
}
MINE="$WORK/home/.ros/rosdep/sources.list.d"

fail=0
ok() { echo "PASS  $1"; }
bad() { echo "FAIL  $1"; shift; printf '      %s\n' "$@"; fail=1; }
resolved() {  # resolved <sources dir> <key>: what rosdep would install for the key (empty: nothing)
  (cd "$WORK/ws" && run "$1" rosdep resolve "$2" 2>/dev/null | grep -v '^#' | tr '\n' ' ' | sed 's/ *$//')
}

# 1. The helper writes the sources (the template's @PREFIX@ filled in) and updates the cache.
if out=$(run "" ros2-macos-rosdep-init 2>&1); then ok "ros2-macos-rosdep-init"; else bad "ros2-macos-rosdep-init" "$out"; fi
list="$MINE/10-ros2-macos.list"
first="$(grep -v '^#' "$list" 2>/dev/null | grep -v '^$' | head -1)"
case "$first" in
  "yaml file://"*"/share/ros2_macos/rosdep/"*.yaml) ok "the prefix's yaml is the first source" ;;
  *) bad "the prefix's yaml is the first source" "$first" ;;
esac
if grep -q '@PREFIX@' "$list"; then bad "no placeholder left in the sources" "$(grep '@PREFIX@' "$list")"; fi

# 2. Sourcing the prefix (a fresh shell) points rosdep at it, without sudo and /etc/ros.
sp="$(run "" bash -c 'printf %s "${ROSDEP_SOURCE_PATH-}"')"
if [[ "$sp" == "$MINE" ]]; then ok "setup.bash sets ROSDEP_SOURCE_PATH"; else bad "setup.bash sets ROSDEP_SOURCE_PATH" "got '$sp'"; fi

# 3. Simulate with the prefix's sources: only the missing keys.
out="$(cd "$WORK/ws" && run "$MINE" rosdep install --from-paths src --ignore-src -y --simulate 2>&1)"
echo "$out" | sed 's/^/      | /'
got="$(echo "$out" | sed -n -e 's/^ *\(sudo -H [^ ]* \)\{0,1\}pip3\{0,1\} install -U *//p' -e 's/^ *brew install *//p' | tr ' ' '\n' | grep -v '^$' | sort | tr '\n' ' ' | sed 's/ $//')"
expect="$(printf '%s\n%s\n' lxml "$BREW_FORMULA" | sort | tr '\n' ' ' | sed 's/ $//')"
if [[ "$got" == "$expect" ]]; then ok "simulate lists only what the prefix lacks ($got)"; else bad "simulate lists only what the prefix lacks" "got: $got" "expected: $expect"; fi
if echo "$out" | grep -i 'error' > /dev/null; then bad "no rosdep error (e.g. a key without a rule for macOS)" "$(echo "$out" | grep -i error)"; fi

# 3b. Every system and Python key in the prefix's yaml exists in rosdistro's base.yaml or python.yaml.
if out=$("$VENV/bin/python" "$(dirname "${BASH_SOURCE[0]}")/rosdep_yaml.py" check "$PREFIX" 2>&1); then ok "$out"; else bad "the keys of the prefix's yaml exist in rosdistro" "$out"; fi

# 4. What this archive provides, and what it does not.
provided="eigen python3-numpy python3-yaml rclcpp"
absent=""
if [[ "$VARIANT" == desktop ]]; then provided+=" libopencv-dev python3-matplotlib freetype sdl2 libogg libtheora libboost-dev python3-semver python3-ntplib xacro joy image_proc"; else absent="libopencv-dev python3-matplotlib freetype"; fi
for key in $provided; do
  r="$(resolved "$MINE" "$key")"
  if [[ -z "$r" ]]; then ok "$VARIANT archive provides $key: nothing to install"; else bad "$VARIANT archive provides $key" "rosdep would install '$r'"; fi
done
for key in $absent; do
  r="$(resolved "$MINE" "$key")"
  if [[ -n "$r" ]]; then ok "$VARIANT archive does not provide $key: rosdep would install '$r'"; else bad "$VARIANT archive does not provide $key" "rosdep says nothing to install"; fi
done

# 5. Control: the default rosdistro sources alone. rosdep would brew install Homebrew's Eigen and has no
# osx rule at all for python3-numpy: the checks above test the prefix's yaml, not rosdep's defaults.
# (rosdep update rewrites the cache for the sources it is given: last.)
mkdir -p "$WORK/default"
curl -fsSL https://raw.githubusercontent.com/ros/rosdistro/master/rosdep/sources.list.d/20-default.list -o "$WORK/default/20-default.list" || bad "control: fetch the default sources"
(cd "$WORK/ws" && run "$WORK/default" rosdep update > "$WORK/default.log" 2>&1)
r="$(resolved "$WORK/default" eigen)"
if [[ "$r" == eigen ]]; then ok "control: the default sources alone resolve eigen to Homebrew's"; else bad "control: eigen" "resolves to '$r'"; fi
ctl="$(cd "$WORK/ws" && run "$WORK/default" rosdep resolve python3-numpy 2>&1)"
if echo "$ctl" | grep -q 'No definition of \[python3-numpy\] for OS \[osx\]'; then ok "control: the default sources alone have no osx rule for python3-numpy"; else bad "control: python3-numpy" "$ctl"; fi

exit $fail
