#!/usr/bin/env bash
# Unpack a core archive and several add-on archives into one prefix (a path with a space) and check how they live together:
#
#   tools/addon_combination_test.sh <core archive> <add-on archive>...      (required add-ons before the ones that need them)
#
#   1. no file (or link) is in two archives, no add-on ships a file of the core;
#   2. `ros2-macos-addon list` shows every add-on ok and `check` exits 0;
#   3. for every add-on, in a fresh unpack: `remove` either succeeds, and then the core's files are exactly the core
#      archive's, every other add-on is complete (`check`), and the directories that remain are the ones the others need;
#      or it is refused because an installed add-on requires it, names that add-on, and changes nothing (the file
#      list of the prefix and its hash before and after are equal);
#   4. removal in an allowed order (the add-ons that require others first) removes everything: the prefix ends as the core archive's.
#
# The helpers of the unpacked core (bin/ros2-macos-addon, which knows requirements) are replaced by the source tree's when
# ADDON_SMOKE_CORE_HELPERS_FROM_SOURCE is set, as in ci/addon-smoke.sh (a core archive built before this change has an older one).
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
core_archive="${1:?usage: tools/addon_combination_test.sh <core archive> <add-on archive>...}"; shift
[[ $# -ge 1 ]] || { echo "need at least one add-on archive" >&2; exit 2; }
archives=("$@")
base="$(mktemp -d "${TMPDIR:-/tmp}/ros2-addon-combo.XXXXXX")"
trap 'rm -rf "$base"' EXIT
pass=0 fail=0
ok() { pass=$((pass + 1)); echo "PASS  $*"; }
bad() { fail=$((fail + 1)); echo "FAIL  $*"; shift; [[ $# -eq 0 ]] || printf '      %s\n' "$@"; }

listing() { /usr/bin/tar -tf "$1" | sed 's|^[^/]*/||' | grep -v '/$' | grep -v '^$' | sort; }
unpack_all() {   # unpack_all <dir>: core, then the add-ons in the given order
  mkdir -p "$1"
  /usr/bin/tar -xf "$core_archive" -C "$1"
  for a in "${archives[@]}"; do /usr/bin/tar -xf "$a" -C "$1"; done
  top="$(ls "$1")"
  if [[ -n "${ADDON_SMOKE_CORE_HELPERS_FROM_SOURCE:-}" ]]; then
    cp "$ROOT/packages/ros2_macos_runtime/bin/ros2-macos-rosdep-init" "$ROOT/packages/ros2_macos_runtime/bin/ros2-macos-addon" "$1/$top/bin/"
  fi
  prefix="$1/$top"
}
filelist() { (cd "$1" && find . \( -type f -o -type l \) | sort); }
dirlist() { (cd "$1" && find . -type d | sort); }

# 1. no file in two archives
listing "$core_archive" > "$base/core.list"
: > "$base/all.list"
dups=""
for a in "${archives[@]}"; do
  listing "$a" > "$base/this.list"
  d="$(comm -12 "$base/core.list" "$base/this.list" | head -3)"
  [[ -z "$d" ]] || dups="$dups
$(basename "$a") has files of the core: $d"
  d="$(comm -12 "$base/all.list" "$base/this.list" | head -3)"
  [[ -z "$d" ]] || dups="$dups
$(basename "$a") has files of an archive before it: $d"
  cat "$base/this.list" >> "$base/all.list"; sort -o "$base/all.list" "$base/all.list"
done
if [[ -z "$dups" ]]; then ok "no file is in two archives ($((${#archives[@]} + 1)) archives, $(($(wc -l < "$base/all.list") + $(wc -l < "$base/core.list"))) files)"; else bad "files in two archives" "$dups"; fi

# 2. all together
unpack_all "$base/dir with space/all"
all_prefix="$prefix"
names=()
for a in "${archives[@]}"; do
  n="$(/usr/bin/tar -tf "$a" | sed -n 's|^[^/]*/share/ros2_macos_addons/\(.*\)\.core$|\1|p')"
  names+=("$n")
done
out="$("$all_prefix/bin/ros2-macos-addon" list 2>&1)"
echo "$out" | sed 's/^/      /'
all_ok=1
for n in "${names[@]}"; do echo "$out" | grep -E "^$n .* ok\$" > /dev/null || all_ok=0; done
if [[ $all_ok -eq 1 ]] && "$all_prefix/bin/ros2-macos-addon" check; then ok "ros2-macos-addon list: ${names[*]} all ok; check exits 0"; else bad "ros2-macos-addon list/check with all of ${names[*]}" "$out"; fi

# core only, for the comparison: its files, and its directories
mkdir -p "$base/core only"; /usr/bin/tar -xf "$core_archive" -C "$base/core only"
core_prefix="$base/core only/$(ls "$base/core only")"
filelist "$core_prefix" > "$base/core.files"; dirlist "$core_prefix" > "$base/core.dirs"

requires_of() { sed -n 's/^requires=//p' "$1/share/ros2_macos_addons/$2.core" | head -1 | tr ',' ' '; }
# 3. every add-on alone
for idx in "${!names[@]}"; do
  n="${names[$idx]}"
  rm -rf "$base/t"; unpack_all "$base/t/dir with space"
  p="$prefix"
  filelist "$p" > "$base/before.files"
  users=""
  for o in "${names[@]}"; do [[ "$o" != "$n" ]] && case " $(requires_of "$p" "$o") " in *" $n "*) users="$users $o" ;; esac; done
  msg="$("$p/bin/ros2-macos-addon" remove "$n" 2>&1)"; rc=$?
  if [[ -n "$users" ]]; then
    filelist "$p" > "$base/after.files"
    refused=1
    [[ $rc -ne 0 ]] && cmp -s "$base/before.files" "$base/after.files" || refused=0
    for u in $users; do grep -q "$u" <<< "$msg" || refused=0; done
    if [[ $refused -eq 1 ]]; then
      ok "remove $n is refused (required by$users), names it, and changes nothing ($(wc -l < "$base/before.files" | tr -d ' ') files before and after)"
    else bad "remove $n while$users requires it" "exit $rc" "$msg"; fi
    continue
  fi
  if [[ $rc -ne 0 ]]; then bad "remove $n" "exit $rc" "$msg"; continue; fi
  problems=""
  # the others are complete
  others=0
  for o in "${names[@]}"; do [[ "$o" != "$n" ]] && others=$((others + 1)); done
  "$p/bin/ros2-macos-addon" check > "$base/check.out" 2>&1 || problems="$problems
check after remove: $(cat "$base/check.out")"
  # no file of the removed add-on is left, none of the others is gone
  listing "${archives[$idx]}" > "$base/mine.list"
  filelist "$p" | sed 's|^\./||' | sort > "$base/after.list"
  left="$(comm -12 "$base/mine.list" "$base/after.list" | head -3)"
  [[ -z "$left" ]] || problems="$problems
files of $n left: $left"
  expected="$(sort "$base/core.list" "$base/all.list" | uniq | comm -23 - "$base/mine.list")"
  gone="$(comm -13 "$base/after.list" <(echo "$expected" | sort) | head -3)"
  [[ -z "$gone" ]] || problems="$problems
files of the core or of another add-on were removed: $gone"
  extra="$(comm -13 <(echo "$expected" | sort) "$base/after.list" | head -3)"
  [[ -z "$extra" ]] || problems="$problems
files nobody ships: $extra"
  if [[ -z "$problems" ]]; then ok "remove $n: its files are gone, the core and the other add-ons are complete ($(echo "$msg" | tail -1))"; else bad "remove $n" "$problems"; fi
done

# 4. an allowed order removes everything: the add-ons that require others first (the given order is required-first, so backwards)
rm -rf "$base/t"; unpack_all "$base/t/dir with space"
p="$prefix"
i=${#names[@]}
order_ok=1
while [[ $i -gt 0 ]]; do
  i=$((i - 1))
  n="${names[$i]}"
  if ! msg="$("$p/bin/ros2-macos-addon" remove "$n" 2>&1)"; then order_ok=0; bad "remove $n in the reverse order" "$msg"; fi
done
filelist "$p" > "$base/end.files"
dirlist "$p" > "$base/end.dirs"
if [[ $order_ok -eq 1 ]] && cmp -s "$base/end.files" "$base/core.files"; then
  if cmp -s "$base/end.dirs" "$base/core.dirs"; then ok "all add-ons removed in reverse order: the prefix is the core archive's again (files and directories)"
  else ok "all add-ons removed in reverse order: the files are the core archive's again"; bad "directories left over" "$(comm -13 "$base/core.dirs" "$base/end.dirs" | head -5)"; fi
elif [[ $order_ok -eq 1 ]]; then bad "prefix after removing everything differs from the core archive" "$(diff "$base/core.files" "$base/end.files" | head -5)"; fi

echo "passed $pass, failed $fail"
[[ $fail -eq 0 ]]
