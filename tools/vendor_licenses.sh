#!/usr/bin/env bash
# Give every ROS *_vendor package's bundled library its licence texts.
#
#   tools/vendor_licenses.sh <colcon workspace dir> [<bundled list>]    # the one with build/ and install/
#
# ament_vendor builds a third-party library (assimp, Ogre, spdlog, zstd, ...) from its upstream
# source into install/opt/<package>, but installs none of that source's licence files. This copies
# them from the source tree the build fetched, build/<package>/<project>-prefix/src/<project>, into
# install/opt/<package>/share/licenses/<project>/, where tools/package.py lists them in
# THIRD_PARTY_LICENSES.md. Used by package.sh (core) and addons/build.sh (add-ons).
#
# Licence files are taken from the top of the source and one directory down (orocos_kdl/COPYING,
# docs/FTL.TXT, Docs/License.md), but not from tests, examples, programs or build directories.
# Fails for a vendor package whose source has none, unless it is listed below.
#
# Code a vendor package bundles deeper in its source tree (and links into its libraries) is named in the
# optional <bundled list> (an add-on's vendor_bundled.txt), one line per directory or file, whitespace-separated:
#   <package> dir   <path>              every licence-named file under <path> of the source
#   <package> range <path> <from> <to>  those lines of a source file whose header or trailer is the licence text
#   <package> note  <text>              what to say where the source has no licence text for bundled code
# They go to opt/<package>/share/licenses/<project>/ as bundled-<path>-<file>. A line that finds nothing is an error.
set -euo pipefail
WS="$(cd "$1" && pwd)"
BUNDLED="${2:-}"
shopt -s nullglob

# Sources without a licence file, and what stands in for one.
no_file_note() {
  case "$1" in
    sqlite3_vendor) echo "The SQLite source code is in the public domain: https://sqlite.org/copyright.html" ;;
    *) return 1 ;;
  esac
}

done_count=0
for opt in "$WS"/install/opt/*_vendor; do
  [ -d "$opt" ] || continue
  v=$(basename "$opt")
  [ -d "$WS/build/$v" ] || continue          # not built in this workspace (a core package, for an add-on)
  found=0
  for src in "$WS/build/$v"/*-prefix/src/*; do
    case "$src" in *-build|*-stamp) continue ;; esac
    [ -d "$src" ] || continue
    project=$(basename "$src")
    files=()
    while IFS= read -r f; do files+=("$f"); done < <(
      cd "$src" && find . -maxdepth 2 -type f \
        \( -iname 'licen[cs]e*' -o -iname 'copying*' -o -iname 'copyright*' -o -iname 'notice*' -o -name FTL.TXT \) \
        -not -path './test*/*' -not -path './example*/*' -not -path './programs/*' -not -path './build/*' \
        | LC_ALL=C sort)
    [ ${#files[@]} -gt 0 ] || continue
    dest="$opt/share/licenses/$project"
    mkdir -p "$dest"
    for f in "${files[@]}"; do
      rel=${f#./}
      cp "$src/$rel" "$dest/${rel//\//-}"
    done
    found=$((found + ${#files[@]}))
    # Bundled code named in the list for this package.
    if [ -n "$BUNDLED" ]; then
      while read -r pkg kind rest; do
        [ "$pkg" = "$v" ] || continue
        dest="$opt/share/licenses/$project"; mkdir -p "$dest"
        case "$kind" in
          dir)
            n=0
            while IFS= read -r f; do
              cp "$src/$f" "$dest/bundled-${f//\//-}"; n=$((n + 1))
            done < <(cd "$src" && find "${rest#./}" -type f \( -iname 'licen[cs]e*' -o -iname 'copying*' -o -iname 'copyright*' -o -iname 'notice*' \) | LC_ALL=C sort)
            [ $n -gt 0 ] || { echo "error: tools/vendor_licenses.sh: no licence file under $rest of $v" >&2; exit 1; }
            found=$((found + n)) ;;
          range)
            read -r rf r1 r2 <<< "$rest"
            [ -f "$src/$rf" ] || { echo "error: tools/vendor_licenses.sh: no $rf in $v" >&2; exit 1; }
            sed -n "${r1},${r2}p" "$src/$rf" > "$dest/bundled-${rf//\//-}.txt"
            [ -s "$dest/bundled-${rf//\//-}.txt" ] || { echo "error: tools/vendor_licenses.sh: lines $r1-$r2 of $rf are empty" >&2; exit 1; }
            found=$((found + 1)) ;;
          note)
            printf '%s\n' "$rest" >> "$dest/bundled-NOTES.txt"; found=$((found + 1)) ;;
          *) echo "error: tools/vendor_licenses.sh: $BUNDLED: unknown kind '$kind'" >&2; exit 1 ;;
        esac
      done < <(grep -v '^[[:space:]]*\(#\|$\)' "$BUNDLED")
    fi
  done
  if [ "$found" -eq 0 ]; then
    if note=$(no_file_note "$v"); then
      mkdir -p "$opt/share/licenses/$v"
      echo "$note" > "$opt/share/licenses/$v/PUBLIC-DOMAIN"
    else
      echo "error: tools/vendor_licenses.sh: no licence file in the source of $v (build/$v/*-prefix/src/)" >&2
      exit 1
    fi
  fi
  done_count=$((done_count + 1))
done
echo "vendor licences: $done_count packages"
