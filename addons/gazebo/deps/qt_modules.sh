# Shared by qtquick/build.sh and qtcharts/build.sh (sourced after addons/common.sh): Qt 5.15 modules built with the core's
# qmake and left as the files they add to the core's opt/qt5.
#
# These modules install into a Qt prefix, i.e. new files under the core's opt/qt5 (frameworks, qml/, mkspecs/modules,
# lib/cmake); no core file changes. Everything is built on a copy of the core's opt/qt5 (qmake breaks on a Qt prefix whose
# path has a space, and the unpacked core of ci/addon-core.sh has one), and the prefix left in .deps/<name> holds exactly
# the files the modules added, in Qt's own layout. The marker .merge-into-core says where they belong: addons/build.sh
# puts them into the unpacked core for the workspace build, tools/package_addon.py into opt/qt5 of the add-on archive (and
# refuses a file the core has).
#
#   qt_start <name> [<earlier dep>...]   copy of the core's Qt, with the files of earlier Qt dependencies of this add-on
#   qt_module <module> <sha256> [qmake args...]   build and install one module into the copy
#   qt_finish <name>                     the added files into .deps/<name>, relocatable, marker written
QT_VER=5.15.19
QT_URL="https://download.qt.io/archive/qt/5.15/$QT_VER/submodules"
CORE_QT="$ADDON_CORE/opt/qt5"

qt_start() {
  QT_NAME=$1; shift
  QT_EARLIER=("$@")
  [[ -x "$CORE_QT/bin/qmake" ]] || { echo "no Qt in $ADDON_CORE/opt/qt5" >&2; exit 1; }
  case "$DEPS" in *" "*) echo "the build directory $DEPS has a space: qmake cannot build there" >&2; exit 1 ;; esac
  QT_WORK="$DEPS/build/$QT_NAME"; QT_PREFIX="$DEPS/$QT_NAME"
  rm -rf "$QT_WORK" "$QT_PREFIX"; mkdir -p "$QT_WORK"
  QT_COPY="$QT_WORK/qt5"                 # the copy modules install into; a later module needs an earlier one
  cp -R "$CORE_QT" "$QT_COPY"
  local dep
  for dep in "$@"; do                    # earlier dependencies: their files are part of what this one builds on
    [[ -f "$DEPS/$dep/.merge-into-core" ]] || { echo "$dep is not built (needed by $QT_NAME)" >&2; exit 1; }
    rsync -a --exclude '.*' "$DEPS/$dep/" "$QT_COPY/"
    # their Mach-O files and text name the core's opt/qt5: the copy is the same Qt, so they work there as they are
  done
  QT_SOURCES=()
}

qt_module() {
  local m=$1 sha=$2 tgz start=$SECONDS b log; shift 2
  tgz="$(fetch "$QT_URL/$m-everywhere-opensource-src-$QT_VER.tar.xz" "$sha")"
  unpack "$tgz" "$DEPS/src/$m"
  b="$QT_WORK/$m"; mkdir -p "$b"; log="$b.log"
  (cd "$b" && "$QT_COPY/bin/qmake" "$DEPS/src/$m" "$@" > "$log" 2>&1 && make -j"$JOBS" >> "$log" 2>&1 && make install >> "$log" 2>&1) \
    || { grep -E "error|Error" "$log" | head -20; exit 1; }
  echo "  $m: $((SECONDS - start)) s"
  rm -rf "$b"
  QT_SOURCES+=("$m $QT_URL/$m-everywhere-opensource-src-$QT_VER.tar.xz $sha")
}

qt_finish() {
  local name=$1 f id rp dep
  # What the modules added to Qt: every file of the base (the core's Qt and the earlier dependencies) that is changed
  # or gone is a failure: `comm` finds a "<hash>  <file>" line of the base that the copy lacks.
  local sums; sums() { (cd "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256 | LC_ALL=C sort); }
  local base="$QT_WORK/base-qt5"; cp -R "$CORE_QT" "$base"
  local d; for d in "${QT_EARLIER[@]+"${QT_EARLIER[@]}"}"; do rsync -a --exclude '.*' "$DEPS/$d/" "$base/"; done
  sums "$base" > "$QT_WORK/before.sums"
  sums "$QT_COPY" > "$QT_WORK/after.sums"
  local changed; changed="$(LC_ALL=C comm -23 "$QT_WORK/before.sums" "$QT_WORK/after.sums")"
  [[ -z "$changed" ]] || { echo "the $name modules changed or removed files of the Qt they build on:" >&2; echo "$changed" | head -20 >&2; exit 1; }
  find "$QT_COPY" \( -name '*.prl' -o -name '*.la' \) -delete      # build-time paths, read only by qmake/libtool
  mkdir -p "$QT_PREFIX"
  (cd "$QT_COPY" && find . \( -type f -o -type l \) | LC_ALL=C sort | sed 's|^\./||') > "$QT_WORK/after.txt"
  (cd "$base" && find . \( -type f -o -type l \) | LC_ALL=C sort | sed 's|^\./||') > "$QT_WORK/before.txt"
  comm -13 "$QT_WORK/before.txt" "$QT_WORK/after.txt" > "$QT_WORK/added.txt"
  [[ -s "$QT_WORK/added.txt" ]] || { echo "the $name modules added no files" >&2; exit 1; }
  rsync -a --files-from="$QT_WORK/added.txt" "$QT_COPY/" "$QT_PREFIX/"
  echo "  $(wc -l < "$QT_WORK/added.txt" | tr -d ' ') files added to Qt"
  # The modules were built in the copy: its path is in their load commands, rpaths and .pc files. Make them what they
  # would be if built in place: Mach-O files name the core's own opt/qt5 (the packager maps the unpacked core to the
  # archive's prefix, as for any library of the overlay); text files name this prefix, which make_relocatable turns
  # into relative paths.
  local qt="$QT_COPY" prefix="$QT_PREFIX"
  while IFS= read -r -d '' f; do
    file -b "$f" | grep -q '^Mach-O' || continue
    chmod u+w "$f"
    id="$(otool -D "$f" | sed -n 2p)"
    [[ "$id" != "$qt"/* ]] || install_name_tool -id "$CORE_QT${id#"$qt"}" "$f"
    while IFS= read -r dep; do
      install_name_tool -change "$dep" "$CORE_QT${dep#"$qt"}" "$f"
    done < <(otool -L "$f" | awk -v p="$qt/" 'NR > 1 && index($1, p) == 1 {print $1}')
    while IFS= read -r rp; do
      install_name_tool -rpath "$rp" "$CORE_QT${rp#"$qt"}" "$f"
    done < <(otool -l "$f" | awk '/cmd LC_RPATH/ {r = 1} r && $1 == "path" {print $2; r = 0}' | grep -F "$qt/" || true)
    codesign --force --sign - "$f" > /dev/null 2>&1
  done < <(find "$prefix" -type f -print0)
  grep -rIlF "$qt" "$prefix" | while IFS= read -r f; do sed -i '' "s|$qt|$prefix|g" "$f"; done || true
  if grep -rIlF "$qt" "$prefix" > /dev/null; then echo "the copy's path is left in $prefix" >&2; exit 1; fi
  # qlalr's generated parsers have `#line` directives with the source file's absolute path.
  grep -rIlF "$DEPS/src/" "$prefix" | while IFS= read -r f; do sed -i '' -E "s#\"$DEPS/src/[A-Za-z0-9_]+/#\"#" "$f"; done || true
  make_relocatable "$prefix"
}

# qt_licenses <name> <module>...: the licence files of the modules (those that exist; bundled third-party code names its own
# licence in qt_attribution.json, not counting what is not built: Mapbox GL), and SOURCE with the exact tarballs.
qt_licenses() {
  local name=$1 m f; shift
  local files=()
  for m in "$@"; do
    # the licence texts keep Qt's own file names (the same text in every module of a dependency)
    for f in LICENSE.LGPL3 LICENSE.LGPLv3 LICENSE.GPL3 LICENSE.GPL3-EXCEPT; do [[ -f "$DEPS/src/$m/$f" ]] && files+=("$f=$DEPS/src/$m/$f"); done
    while IFS= read -r f; do files+=("$f"); done < <(find "$DEPS/src/$m" -name qt_attribution.json -not -path '*mapbox*' | LC_ALL=C sort)
  done
  install_licenses "$QT_PREFIX" "$name" "${files[@]}"
  local s; for s in "${QT_SOURCES[@]}"; do
    set -- $s
    record_source "$QT_PREFIX" "$name" "$2" "$3" "addons/gazebo/deps/$name/build.sh" "Qt module $1"
  done
}
