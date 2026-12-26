#!/usr/bin/env bash
# Check that rosdep knows what a prefix provides (README, "rosdep").
#
#   tools/rosdep_test.sh <prefix> <python venv> [desktop|ros-base] [--addon <name>]...
#
# The venv needs requirements-dev-tools.txt (rosdep). Everything happens in a scratch HOME: the prefix is
# sourced, ros2-macos-rosdep-init writes the sources and runs `rosdep update`, and
# `rosdep install --from-paths src --ignore-src -y --simulate` runs on a sample workspace whose
# package.xml files depend on things the prefix has (rclcpp, sensor_msgs, eigen, python3-numpy,
# python3-yaml, tf2_ros) and on two keys it does not: a pip key and a Homebrew key. Simulate lists only
# those two. Nothing is installed (no brew, no pip). Then what each archive provides is checked
# (OpenCV and Qt keys: the desktop archive has them, the ros-base archive does not), and controls: the
# default rosdistro sources alone would install Homebrew's Eigen and have no osx rule for python3-numpy.
# With --addon <name> (the add-on is unpacked in the prefix; repeatable) each add-on's yaml
# (share/ros2_macos/rosdep/addons/<name>.yaml) is tested too: its source line in the list, every ROS-free key of it
# resolves to "nothing to install", and the same keys do NOT resolve to nothing with the default sources alone
# (so the test can fail: they would go to Homebrew or have no rule at all); keys no add-on provides
# (suitesparse, libomp-dev) still go to Homebrew; the list and rosdep's cache follow when the yaml is gone
# (a new `rosdep update` fails without ros2-macos-rosdep-init) or the add-on is removed (ros2-macos-addon remove).
# Needs network access (rosdep update reads rosdistro from GitHub) and Homebrew (rosdep's installer
# for osx runs `brew`).
set -uo pipefail
PREFIX="$(cd "$1" && pwd -P)"
VENV="$(cd "$2" && pwd -P)"
shift 2
VARIANT=desktop ADDONS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    desktop|ros-base) VARIANT=$1; shift ;;
    --addon) ADDONS+=("${2:?--addon needs a name}"); shift 2 ;;
    *) echo "usage: rosdep_test.sh <prefix> <venv> [desktop|ros-base] [--addon <name>]..." >&2; exit 2 ;;
  esac
done

BREW_DIR="$(dirname "$(command -v brew || echo /opt/homebrew/bin/brew)")"
export PATH="$BREW_DIR:$PATH"
# Two keys the prefix does not provide: python3-crcmod (osx rule: pip crcmod) and a key whose osx rule is a
# Homebrew formula this machine does not have (rosdep skips what is installed).
PIP_KEY=python3-crcmod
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
addon_yaml() { echo "$PREFIX/share/ros2_macos/rosdep/addons/$1.yaml"; }
addon_keys() {  # addon_keys <name>: the system and Python keys of its yaml (not the ROS packages)
  awk '/^# ROS packages/ { ros = 1; next } /^# / { ros = 0; next } !ros && /^[^ #][^ ]*:$/ { sub(/:$/, ""); print }' "$(addon_yaml "$1")"
}
for a in ${ADDONS[@]+"${ADDONS[@]}"}; do
  [[ -f "$(addon_yaml "$a")" ]] || { echo "add-on $a has no $(addon_yaml "$a")" >&2; exit 2; }
  # shellcheck disable=SC2046
  pkg "uses_addon_$a" exec_depend $(addon_keys "$a")
done
echo "expected to be missing: $PIP_KEY (pip crcmod), $BREW_KEY (brew $BREW_FORMULA)"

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
resolved() {  # resolved <sources dir> <key>: what rosdep would install for the key (empty: nothing); "ERROR: ..." when it has no rule at all
  local out rc
  out="$(cd "$WORK/ws" && run "$1" rosdep resolve "$2" 2>&1)"; rc=$?
  if [[ $rc -ne 0 ]]; then echo "$(echo "$out" | grep -v '^WARNING' | grep -v '^$' | head -1 | sed 's/^ERROR: *//; s/^/ERROR: /')"; return; fi
  echo "$out" | grep -v '^#' | grep -v '^WARNING' | tr '\n' ' ' | sed 's/ *$//'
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
expect="$(printf '%s\n%s\n' crcmod "$BREW_FORMULA" | sort | tr '\n' ' ' | sed 's/ $//')"
if [[ "$got" == "$expect" ]]; then ok "simulate lists only what the prefix lacks ($got)"; else bad "simulate lists only what the prefix lacks" "got: $got" "expected: $expect"; fi
if echo "$out" | grep -i 'error' > /dev/null; then bad "no rosdep error (e.g. a key without a rule for macOS)" "$(echo "$out" | grep -i error)"; fi

# 3b. Every system and Python key in the prefix's yaml exists in rosdistro's base.yaml or python.yaml.
if out=$("$VENV/bin/python" "$(dirname "${BASH_SOURCE[0]}")/rosdep_yaml.py" check "$PREFIX" 2>&1); then ok "$out"; else bad "the keys of the prefix's yaml exist in rosdistro" "$out"; fi

# 4. What this archive provides, and what it does not.
provided="eigen python3-numpy python3-yaml rclcpp"
absent=""
if [[ "$VARIANT" == desktop ]]; then provided+=" libopencv-dev qtbase5-dev python3-matplotlib sdl2 libogg"; else absent="libopencv-dev qtbase5-dev python3-matplotlib sdl2 libogg"; fi
for key in $provided; do
  r="$(resolved "$MINE" "$key")"
  if [[ -z "$r" ]]; then ok "$VARIANT archive provides $key: nothing to install"; else bad "$VARIANT archive provides $key" "rosdep would install '$r'"; fi
done
for key in $absent; do
  r="$(resolved "$MINE" "$key")"
  if [[ -n "$r" ]]; then ok "$VARIANT archive does not provide $key: rosdep would install '$r'"; else bad "$VARIANT archive does not provide $key" "rosdep says nothing to install"; fi
done

# 6. The add-ons' keys (the cache is the prefix's sources': the control with the default sources is last, below).
SAMPLE_UNPROVIDED="suitesparse libomp-dev"   # in rosdistro with a Homebrew rule; no add-on ships them (see README)
for a in ${ADDONS[@]+"${ADDONS[@]}"}; do
  y="$(addon_yaml "$a")"
  keys="$(addon_keys "$a")"
  echo "$keys" > "$WORK/keys-$a.txt"
  n="$(echo "$keys" | wc -w | tr -d ' ')"
  [[ "$n" -gt 0 ]] || { bad "add-on $a: its yaml has system keys" "none in $y"; continue; }
  # a. the source line: after the prefix's own, before the defaults
  order="$(grep -v '^#' "$list" | grep -v '^$' | awk -v a="addons/$a.yaml" '!own && /rosdep\/[a-z]*\.yaml$/ && !/addons\// { own = NR } index($0, a) { mine = NR } /https:/ && !web { web = NR } END { print (own && mine && web && own < mine && mine < web) ? "ok" : "own=" own " mine=" mine " first-web=" web }')"
  if [[ "$order" == ok ]]; then ok "add-on $a: its yaml is a source, after the prefix's own and before the defaults"; else bad "add-on $a: its yaml is a source in the right place" "$order" "$(grep -v '^#' "$list")"; fi
  # b. every key resolves to nothing with the prefix's sources
  offenders=""
  for k in $keys; do r="$(resolved "$MINE" "$k")"; [[ -z "$r" ]] || offenders+="$k -> $r; "; done
  if [[ -z "$offenders" ]]; then ok "add-on $a: all $n system/Python keys resolve to nothing to install"; else bad "add-on $a: its keys resolve to nothing" "$offenders"; fi
done
if [[ ${#ADDONS[@]} -gt 0 ]]; then
  # d. keys no add-on provides still go to Homebrew
  for k in $SAMPLE_UNPROVIDED; do
    if grep -q "^$k:" $(for a in "${ADDONS[@]}"; do addon_yaml "$a"; done) 2>/dev/null; then bad "$k is not provided by an add-on" "an add-on's yaml lists it"; continue; fi
    r="$(resolved "$MINE" "$k")"
    if [[ -n "$r" ]]; then ok "$k (no add-on ships it) still resolves to Homebrew: $r"; else bad "$k still resolves to Homebrew" "resolves to nothing"; fi
  done
  # e. a source whose file is gone: rosdep update fails (documented), and the helper repairs the list
  a="${ADDONS[0]}"; y="$(addon_yaml "$a")"
  # a key of this add-on that no other add-on lists (fmt, libzmq3-dev and libpng-dev are in two of them)
  k1=""
  for k in $(addon_keys "$a"); do
    shared=0; for o in "${ADDONS[@]:1}"; do grep -q "^$k:" "$(addon_yaml "$o")" && shared=1; done
    if [[ $shared -eq 0 ]]; then k1=$k; break; fi
  done
  [[ -n "$k1" ]] || { bad "a key only $a lists" "every key of $a is in another add-on too"; k1="$(addon_keys "$a" | head -1)"; }
  mv "$y" "$y.aside"
  out="$(cd "$WORK/ws" && run "$MINE" rosdep update 2>&1)"; rc=$?
  if [[ $rc -ne 0 ]] && echo "$out" | grep -q 'unable to process source'; then ok "with $a's yaml gone and the list not rewritten, rosdep update reports 'unable to process source' (exit $rc)"; else bad "rosdep update with a source file that is gone" "exit $rc" "$(echo "$out" | head -3)"; fi
  if out=$(run "" ros2-macos-rosdep-init 2>&1); then ok "ros2-macos-rosdep-init after the add-on's yaml went away"; else bad "ros2-macos-rosdep-init after the yaml went away" "$out"; fi
  if grep -q "addons/$a.yaml" "$list"; then bad "the list drops the add-on whose yaml is gone" "$(grep addons "$list")"; else ok "the list no longer names $a's yaml"; fi
  r="$(resolved "$MINE" "$k1")"
  if [[ -n "$r" ]]; then ok "without the yaml, $k1 is not 'nothing to install' again ($r)"; else bad "without the yaml, $k1" "still resolves to nothing"; fi
  mv "$y.aside" "$y"
  run "" ros2-macos-rosdep-init > /dev/null 2>&1
  r="$(resolved "$MINE" "$k1")"
  if [[ -z "$r" ]]; then ok "after ros2-macos-rosdep-init with the yaml back, $k1 is provided again"; else bad "yaml back, init again: $k1" "resolves to '$r'"; fi
  cp "$y" "$y.removed.tmp" 2>/dev/null; mv "$y.removed.tmp" "$WORK/removed-$a.yaml"
  y_removed="$WORK/removed-$a.yaml"
  # f. removing the add-on with ros2-macos-addon: list and cache follow, the other add-ons' keys stay
  if out=$(run "$MINE" ros2-macos-addon remove "$a" 2>&1); then ok "ros2-macos-addon remove $a"; else bad "ros2-macos-addon remove $a" "$out"; fi
  echo "$out" | sed 's/^/      | /'
  if [[ ! -e "$y" ]]; then ok "$a's yaml is gone with the add-on"; else bad "$a's yaml is removed with the add-on" "$y"; fi
  if grep -q "addons/$a.yaml" "$list"; then bad "remove rewrote the list" "$(grep addons "$list")"; else ok "remove rewrote the list: no source line for $a"; fi
  r="$(resolved "$MINE" "$k1")"
  if [[ -n "$r" ]]; then ok "remove refreshed rosdep's cache: $k1 is no longer 'nothing' ($r)"; else bad "remove refreshed rosdep's cache" "$k1 still resolves to nothing"; fi
  for o in "${ADDONS[@]:1}"; do
    ko=""
    for k in $(addon_keys "$o"); do
      grep -q "^$k:" "$y_removed" || { ko=$k; break; }
    done
    r="$(resolved "$MINE" "$ko")"
    if [[ -z "$r" ]]; then ok "after removing $a, $o's key $ko is still provided"; else bad "after removing $a, $o's keys" "$ko resolves to '$r'"; fi
  done
fi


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


# 7. Control for step 6: with rosdep's default sources alone the keys of each add-on would install something (Homebrew) or have no
# rule at all; otherwise "resolves to nothing" proves nothing. (The yaml of the removed add-on: its keys were saved before.)
(cd "$WORK/ws" && run "$WORK/default" rosdep update > "$WORK/default.log" 2>&1)
for a in ${ADDONS[@]+"${ADDONS[@]}"}; do
  keys="$(cat "$WORK/keys-$a.txt")"; n="$(echo "$keys" | wc -w | tr -d ' ')"
  moved=0 sample=""
  for k in $keys; do
    r="$(resolved "$WORK/default" "$k")"
    if [[ -n "$r" ]]; then moved=$((moved + 1)); sample+="$k "; fi
  done
  if [[ "$moved" -gt 0 ]]; then ok "control: with the default sources alone $moved of $a's $n keys would not be 'nothing' (e.g. ${sample%% *})"; else bad "control: $a's keys with the default sources alone" "every key already resolves to nothing: the check in step 6 proves nothing"; fi
done

exit $fail
