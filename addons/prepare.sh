#!/usr/bin/env bash
# Fetch an add-on's pinned sources into ws-addon-<name>/src and apply its patches.
#
#   addons/prepare.sh <addon>        # fresh checkout; refuses if the workspace exists
#
# addons/<name>/addon.repos   the sources (vcs); `# release-bot: follow-apt` entries
# addons/<name>/patches/      git-format patches, applied in name order
# addons/<name>/ignore.txt    packages of those repositories that are not built, one per line (COLCON_IGNORE):
#                             <repository key>/<directory>, or <repository key>/* except <dir> <dir>...
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
addon=${1:?usage: addons/prepare.sh <addon>}
PYTHON_VENV="${PYTHON_VENV:-$ROOT/.venv}"
AWS="${ADDON_WS:-$ROOT/ws-addon-$addon}"
if [ -e "$AWS" ]; then
  echo "$AWS exists; remove it first for a fresh checkout" >&2
  exit 1
fi
mkdir -p "$AWS/src"
"$PYTHON_VENV/bin/vcs" import --shallow --workers 8 --input "$ROOT/addons/$addon/addon.repos" "$AWS/src"
cd "$AWS"
for patch in "$ROOT/addons/$addon/patches/"*.patch; do
  [ -e "$patch" ] || continue
  # GIT_DIR: the workspace may lie inside a repository, which makes `git apply` skip paths outside it.
  applied=$(GIT_DIR=/nonexistent git apply --verbose "$patch" 2>&1 | grep -c '^Applied patch' || true)
  files=$(grep -c '^diff --git' "$patch")
  if [ "$applied" != "$files" ]; then
    echo "error: $(basename "$patch"): applied $applied of $files files" >&2
    exit 1
  fi
  echo "applied $(basename "$patch") ($files files)"
done
if [ -f "$ROOT/addons/$addon/ignore.txt" ]; then
  # `<repository key>/<directory>`, or `<repository key>/* except <directory> <directory>...`: every package
  # directory of the repository but those.
  while read -r dir _except keep; do
    [ -n "$dir" ] && [ "${dir#\#}" = "$dir" ] || continue
    if [ "${dir##*/}" = '*' ]; then
      repo="${dir%/\*}"
      [ -d "$AWS/src/$repo" ] || { echo "ignore.txt: no $repo in the sources" >&2; exit 1; }
      for pkg_xml in "$AWS/src/$repo"/*/package.xml; do
        d="$(dirname "$pkg_xml")"
        case " $keep " in *" $(basename "$d") "*) continue ;; esac
        touch "$d/COLCON_IGNORE"
      done
      for k in $keep; do [ -f "$AWS/src/$repo/$k/package.xml" ] || { echo "ignore.txt: no package $k in $repo" >&2; exit 1; }; done
      continue
    fi
    [ -d "$AWS/src/$dir" ] || { echo "ignore.txt: no $dir in the sources" >&2; exit 1; }
    touch "$AWS/src/$dir/COLCON_IGNORE"
  done < "$ROOT/addons/$addon/ignore.txt"
fi
