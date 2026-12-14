# shellcheck shell=bash
# Sourced by deps/common.sh (and by deps/pyside2/build.sh, which is not built on common.sh): how a
# third-party prefix gets its licence texts, as <prefix>/share/licenses/<name>/. tools/package.py
# (core) and tools/package_addon.py (add-ons) fail for an opt/<name> without them.

# install_licenses <prefix> <name> <licence file>...: the licence texts of a library, as
# <prefix>/share/licenses/<name>/<file>: what opt/<name>/share/licenses/<name>/ of the core and of an
# add-on carries. Each file is stored as <its directory>-<its name>, which tells apart files of the same
# name from different source trees (xtl-LICENSE, xsimd-LICENSE, libpng-LICENSE); an argument
# <stored name>=<file> chooses the name (for a source tree whose directory name is long or has a
# version in it). Fails if a file is missing: a licence must not be dropped silently.
install_licenses() {
  local prefix=$1 name=$2; shift 2
  local dest="$prefix/share/licenses/$name" f as
  mkdir -p "$dest"
  for f in "$@"; do
    as=""
    if [[ $f == [!/]*=/* ]]; then as=${f%%=*}; f=${f#*=}; fi
    [[ -f "$f" ]] || { echo "install_licenses: no $f" >&2; return 1; }
    cp "$f" "$dest/${as:-$(basename "$(dirname "$f")")-$(basename "$f")}"
  done
}

# install_licenses_in <prefix> <name> <directory>...: install_licenses for every licence-looking file
# directly in each directory (LICENSE*, LICENCE*, COPYING*, COPYRIGHT*, *-license.txt, and Qt's
# qt_attribution.json, which names the licence and copyright holder of a bundled library). Fails if a
# directory has none: the list of directories names code that is shipped.
install_licenses_in() {
  local prefix=$1 name=$2; shift 2
  local d f files=()
  for d in "$@"; do
    local before=${#files[@]}
    while IFS= read -r f; do files+=("$f"); done < <(find "$d" -maxdepth 1 -type f \
      \( -iname '*licen[cs]e*' -o -iname 'copying*' -o -iname 'copyright*' -o -name qt_attribution.json \) | LC_ALL=C sort)
    [[ ${#files[@]} -gt $before ]] || { echo "install_licenses_in: no licence file in $d" >&2; return 1; }
  done
  install_licenses "$prefix" "$name" "${files[@]}"
}

# license_info <prefix> <name> <version> <licence>: the line in THIRD_PARTY_LICENSES.md that
# tools/package.py writes for opt/<name>: share/licenses/<name>/INFO. <licence> is an SPDX expression
# where the project states one; otherwise it says what the files say. tools/package.py fails without it.
license_info() {
  local dest="$1/share/licenses/$2"
  mkdir -p "$dest"
  printf 'version: %s\nlicense: %s\n' "$3" "$4" > "$dest/INFO"
}
