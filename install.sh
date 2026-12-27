#!/usr/bin/env bash
# Install ROS 2 for macOS (Apple silicon) from this project's GitHub releases.
#
#   curl -fsSL https://raw.githubusercontent.com/nicholaslu/ros2-macos-build/main/install.sh | bash -s -- [options]
#   ./install.sh [options]
#
# Options:
#   --distro <humble|jazzy|lyrical>     default: jazzy
#   --variant <ros-base|desktop|desktop-full>
#                                       default: desktop; desktop-full = desktop + the perception and
#                                       gazebo add-ons (a release that lacks one of them stops it)
#   --addon <name>                      also install an add-on (not with ros-base; repeatable), e.g. nav2;
#                                       an add-on that requires another (nav2, moveit: ros2_control) brings it
#   --release <YYYYMMDD[-N]>            a given release; default: the newest one of the distro
#   --prefix <dir>                      default: ~/ros2/<distro>
#   --python <python3.X>                the interpreter for the venv (default: searched, see below)
#   --dev-tools                         also colcon, colcon-mixin, vcstool and rosdep (Ubuntu's ros-dev-tools), and cmake
#   --from-dir <dir>                    take the archives and SHA256SUMS files from <dir>, not GitHub
#   --upgrade                           replace an existing install at --prefix (same distro)
#   --uninstall                         remove the install at --prefix
#   -y, --yes                           do not ask before replacing or removing
#
# What it does: downloads the archives of one release, checks them against the release's
# SHA256SUMS, unpacks them into --prefix, makes a Python venv in <prefix>/venv from a CPython of the
# distro's minor version (Humble 3.10, Jazzy 3.12, Lyrical 3.14) with the archive's Python
# requirements, and writes <prefix>/activate. Nothing outside --prefix is changed: no sudo, no
# Homebrew, no shell start-up file edits (it prints the line to add). The one exception is
# --dev-tools, which sets up rosdep for this install in ~/.ros/rosdep (ros2-macos-rosdep-init);
# --uninstall takes that back.
set -euo pipefail

REPO="nicholaslu/ros2-macos-build"
MARKER=".ros2-macos-install"

distro=jazzy variant=desktop release="" prefix="" python="" from_dir=""
dev_tools=0 upgrade=0 uninstall=0 yes=0
addons=()

die() { echo "install.sh: error: $*" >&2; exit 1; }
say() { echo "==> $*"; }
usage() { sed -n '2,/^set -/p' "$0" 2>/dev/null | sed -e '$d' -e 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
  case "$1" in
    --distro) distro="${2:?}"; shift 2 ;;
    --variant) variant="${2:?}"; shift 2 ;;
    --addon) addons+=("${2:?}"); shift 2 ;;
    --release) release="${2:?}"; shift 2 ;;
    --prefix) prefix="${2:?}"; shift 2 ;;
    --python) python="${2:?}"; shift 2 ;;
    --from-dir) from_dir="$(cd "${2:?}" && pwd)"; shift 2 ;;
    --dev-tools) dev_tools=1; shift ;;
    --upgrade) upgrade=1; shift ;;
    --uninstall) uninstall=1; shift ;;
    -y|--yes) yes=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option $1 (--help lists them)" ;;
  esac
done

case "$distro" in
  humble) pyver=3.10 ;;
  jazzy) pyver=3.12 ;;
  lyrical) pyver=3.14 ;;
  *) die "--distro must be humble, jazzy or lyrical" ;;
esac
case "$variant" in
  ros-base|desktop|desktop-full) ;;
  *) die "--variant must be ros-base, desktop or desktop-full" ;;
esac
if [ ${#addons[@]} -gt 0 ] && [ "$variant" = ros-base ]; then die "add-ons are built on desktop: use --variant desktop or desktop-full"; fi
# What the user asked for, each add-on once (the marker and the upgrade command say this); the
# add-ons to unpack are these plus the ones desktop-full stands for.
chosen=()
for a in ${addons[@]+"${addons[@]}"}; do
  case " ${chosen[*]:-} " in *" $a "*) ;; *) chosen+=("$a") ;; esac
done
addons=(${chosen[@]+"${chosen[@]}"})
# The add-ons an add-on requires (the release's addons/<name>/requires.txt; install.sh runs without a checkout, and must know
# before the download starts). They are unpacked before it. The archives' own records are checked after unpacking.
requires_of() {   # requires_of <addon>: its required add-ons, one per word
  case "$1" in
    nav2|moveit) echo ros2_control ;;
  esac
}
wanted=()
[ "$variant" != desktop-full ] || wanted=(perception gazebo)
pulled=()   # required by a chosen add-on and not chosen themselves: not the user's own choice
for a in ${addons[@]+"${addons[@]}"}; do
  for r in $(requires_of "$a"); do
    case " ${wanted[*]:-} " in *" $r "*) ;; *) wanted+=("$r") ;; esac
    case " ${addons[*]:-} " in *" $r "*) ;; *) case " ${pulled[*]:-} " in *" $r "*) ;; *) pulled+=("$r") ;; esac ;; esac
  done
  case " ${wanted[*]:-} " in *" $a "*) ;; *) wanted+=("$a") ;; esac
done
prefix="${prefix:-$HOME/ros2/$distro}"
case "$prefix" in /*) ;; *) prefix="$PWD/$prefix" ;; esac
prefix="${prefix%/}"

confirm() {   # confirm <question>
  [ "$yes" = 1 ] && return 0
  { : < /dev/tty; } 2>/dev/null || die "$1 Run again with --yes to proceed without asking."
  local answer
  printf '%s [y/N] ' "$1" > /dev/tty
  read -r answer < /dev/tty
  case "$answer" in y|Y|yes|YES) return 0 ;; *) echo "stopped"; exit 1 ;; esac
}

# -- uninstall ---------------------------------------------------------------------------------
if [ "$uninstall" = 1 ]; then
  [ -f "$prefix/$MARKER" ] || die "$prefix is not an install made by install.sh (no $MARKER); not removing it"
  confirm "Remove $prefix and everything in it?"
  # What ros2-macos-rosdep-init (--dev-tools) wrote for this prefix: rosdep's source list, and the
  # index of rosdep's cache made from it, which would go on saying that the prefix provides its keys.
  # Files that name another prefix, or none, are left alone. (The path as a URL: see that script.)
  url="file://$(cd "$prefix" && pwd -P | sed -e 's/%/%25/g' -e 's/ /%20/g' -e 's/#/%23/g' -e 's/?/%3F/g')/share/ros2_macos/rosdep/"
  rm -rf "${prefix:?}"
  say "removed $prefix"
  for f in "$HOME/.ros/rosdep/sources.list.d/10-ros2-macos.list" "$HOME/.ros/rosdep/sources.cache/index"; do
    if grep -F -q "$url" "$f" 2>/dev/null; then rm -f "$f"; say "removed $f (rosdep's setup for it)"; fi
  done
  exit 0
fi

# -- the machine -------------------------------------------------------------------------------
[ "$(uname -s)" = Darwin ] || die "this is for macOS"
[ "$(uname -m)" = arm64 ] || die "the archives are for Apple silicon (arm64); this Mac is $(uname -m)"
macos_major="$(sw_vers -productVersion | cut -d. -f1)"
[ "$macos_major" -ge 14 ] || die "macOS 14 or newer is needed (this is $(sw_vers -productVersion))"
if ! xcode-select -p >/dev/null 2>&1; then
  echo "note: the Xcode Command Line Tools are not installed. Running ROS does not need them; building"
  echo "      your own packages does (a C/C++ compiler): xcode-select --install"
fi

if [ -e "$prefix" ]; then
  if [ "$upgrade" = 1 ]; then
    [ -f "$prefix/$MARKER" ] || die "$prefix exists and was not made by install.sh; not replacing it"
    grep -qx "distro=$distro" "$prefix/$MARKER" || die "$prefix holds another distro ($(sed -n 's/^distro=//p' "$prefix/$MARKER")); use --distro or another --prefix"
    confirm "Replace the install at $prefix (it is kept until the new one works)?"
  elif [ -n "$(ls -A "$prefix" 2>/dev/null)" ]; then
    die "$prefix exists and is not empty; use --upgrade to replace an install, or another --prefix"
  fi
fi

# -- Python ------------------------------------------------------------------------------------
# A CPython of exactly the distro's minor version, for arm64: the archive's Python extension
# modules (rclpy, the message packages, ...) are built for it.
python_ok() {   # python_ok <interpreter>
  [ -x "$1" ] || return 1
  [ "$("$1" -c 'import sys, platform; print(sys.implementation.name, "%d.%d" % sys.version_info[:2], platform.machine())' 2>/dev/null)" \
    = "cpython $pyver arm64" ]
}
find_python() {
  local c
  for c in \
      "/opt/homebrew/opt/python@$pyver/bin/python$pyver" \
      "/Library/Frameworks/Python.framework/Versions/$pyver/bin/python$pyver" \
      "$(command -v "python$pyver" 2>/dev/null || true)"; do
    if [ -n "$c" ] && python_ok "$c"; then echo "$c"; return 0; fi
  done
  if command -v uv >/dev/null 2>&1; then
    c="$(uv python find "$pyver" 2>/dev/null || true)"
    if [ -n "$c" ] && python_ok "$c"; then echo "$c"; return 0; fi
  fi
  return 1
}
if [ -n "$python" ]; then
  python_ok "$python" || die "--python $python is not CPython $pyver for arm64"
else
  python="$(find_python)" || die "no Python $pyver found. Install one of:
    the python.org installer for $pyver (https://www.python.org/downloads/macos/)
    brew install python@$pyver
    uv python install $pyver
  then run this again (or pass --python <path>)."
fi
say "Python: $python ($("$python" -c 'import sys; print(sys.version.split()[0])'))"

# -- which release -----------------------------------------------------------------------------
fetch() {   # fetch <url> <file>
  curl -fL --retry 3 --proto '=https' --tlsv1.2 -o "$2" "$1"
}
if [ -z "$release" ] && [ -z "$from_dir" ]; then
  say "looking up the newest $distro release"
  api="$(mktemp)"
  curl -fsSL --retry 3 "https://api.github.com/repos/$REPO/releases?per_page=100" -o "$api" \
    || die "could not list the releases of $REPO"
  # The newest non-prerelease whose tag is release-<distro>-...; plutil reads JSON.
  i=0
  while tag="$(plutil -extract "$i.tag_name" raw -o - "$api" 2>/dev/null)"; do
    pre="$(plutil -extract "$i.prerelease" raw -o - "$api" 2>/dev/null || echo false)"
    if [ "$pre" = false ] && [[ "$tag" =~ ^release-$distro-([0-9]{8}(-[0-9]+)?)$ ]]; then
      release="${BASH_REMATCH[1]}"; break
    fi
    i=$((i + 1))
  done
  rm -f "$api"
  [ -n "$release" ] || die "no $distro release found at https://github.com/$REPO/releases"
fi
if [ -z "$release" ]; then   # --from-dir without --release: the one core archive there
  shopt -s nullglob
  cores=("$from_dir"/ros2-"$distro"-[0-9]*-macos-arm64.tar.*)
  shopt -u nullglob
  [ ${#cores[@]} -eq 1 ] || die "--from-dir: expected one ros2-$distro-<release>-macos-arm64 archive in $from_dir, found ${#cores[@]}; pass --release"
  release="$(basename "${cores[0]}")"; release="${release#ros2-"$distro"-}"; release="${release%-macos-arm64.tar.*}"
fi
tag="release-$distro-$release"
say "release $tag ($variant${addons[*]:+ + ${addons[*]}})"
if [ ${#pulled[@]} -gt 0 ]; then
  for a in ${addons[@]+"${addons[@]}"}; do
    for r in $(requires_of "$a"); do say "add-on $a requires $r: installing $r too"; done
  done
fi

# -- download and check ------------------------------------------------------------------------
work="$(mktemp -d "${TMPDIR:-/tmp}/ros2-macos-install.XXXXXX")"
trap 'rm -rf "$work"' EXIT

# Archive and checksum file of each part: the desktop core's sums are SHA256SUMS.txt, the ros-base
# core's SHA256SUMS-ros-base-<release>.txt and an add-on's SHA256SUMS-<addon>-<release>.txt.
if [ "$variant" = ros-base ]; then parts=("ros2-$distro-ros-base-$release-macos-arm64|SHA256SUMS-ros-base-$release.txt")
else parts=("ros2-$distro-$release-macos-arm64|SHA256SUMS.txt"); fi
for a in ${wanted[@]+"${wanted[@]}"}; do
  parts+=("ros2-$distro-$a-$release-macos-arm64|SHA256SUMS-$a-$release.txt")
done

get() {   # get <asset> -> path in $work (from --from-dir or the release)
  if [ -n "$from_dir" ]; then
    [ -f "$from_dir/$1" ] || return 1
    ln -sf "$from_dir/$1" "$work/$1"
  else
    fetch "https://github.com/$REPO/releases/download/$tag/$1" "$work/$1" || return 1
  fi
}
# First all checksum files (small), so that a release without a part stops before the big download.
names=() sumfiles=()
for p in "${parts[@]}"; do
  base="${p%|*}" sums="${p#*|}"
  if ! get "$sums"; then
    case "$variant|$sums" in
      "desktop-full|SHA256SUMS-perception-"*|"desktop-full|SHA256SUMS-gazebo-"*)
        die "no $sums in $tag: this release lacks an add-on that desktop-full needs (perception and gazebo). Use --variant desktop" ;;
    esac
    for r in ${pulled[@]+"${pulled[@]}"}; do
      if [ "$sums" = "SHA256SUMS-$r-$release.txt" ]; then
        users=""
        for a in ${addons[@]+"${addons[@]}"}; do case " $(requires_of "$a") " in *" $r "*) users="$users $a" ;; esac; done
        die "no $sums in $tag: the add-on$users requires $r, which this release lacks (nothing was downloaded). Use another --release"
      fi
    done
    die "no $sums in $tag"
  fi
  name="$(awk -v b="$base" '{ f = $2; sub(/^\*/, "", f) } f ~ "^" b "\\.tar\\." { print f; exit }' "$work/$sums")"
  [ -n "$name" ] || die "$sums of $tag lists no $base archive (is '$base' published for this release?)"
  names+=("$name") sumfiles+=("$sums")
done
archives=()
i=0
while [ $i -lt ${#names[@]} ]; do
  name="${names[$i]}" sums="${sumfiles[$i]}"
  i=$((i + 1))
  say "downloading $name"
  get "$name" || die "could not download $name"
  want="$(awk -v n="$name" '{ f = $2; sub(/^\*/, "", f) } f == n { print $1 }' "$work/$sums")"
  have="$(shasum -a 256 "$work/$name" | cut -d' ' -f1)"
  [ "$want" = "$have" ] || die "$name: SHA-256 $have does not match $sums ($want)"
  archives+=("$work/$name")
done
say "checksums match"

# -- unpack into a staging directory next to --prefix -------------------------------------------
stage="$prefix.install-$$"
rm -rf "${stage:?}"
mkdir -p "$stage"
trap 'rm -rf "$work" "${stage:?}"' EXIT

unpack() {   # unpack <archive> <dir>: the archive's top directory becomes <dir> (.tar.xz: macOS's tar reads it)
  /usr/bin/tar -xf "$1" -C "$2" --strip-components 1
}
for a in "${archives[@]}"; do
  say "unpacking $(basename "$a")"
  unpack "$a" "$stage"
done
[ -f "$stage/setup.bash" ] || die "the archive has no setup.bash at its top"
# Every add-on the archives bring says which ones it requires (share/ros2_macos_addons/<name>.core): they must all be there.
for a in ${wanted[@]+"${wanted[@]}"}; do
  for r in $(sed -n 's/^requires=//p' "$stage/share/ros2_macos_addons/$a.core" 2>/dev/null | head -1 | tr ',' ' '); do
    [ -f "$stage/share/ros2_macos_addons/$r.core" ] || die "the $a archive of $tag requires add-on $r, which was not installed (this install.sh does not know it: use the install.sh of that release)"
  done
done

# -- activate script and marker -----------------------------------------------------------------
cat > "$stage/activate" <<'EOF'
# Source this from bash or zsh: the venv, then the ROS 2 prefix it sits in.
#   source <prefix>/activate
if [ -n "${ZSH_VERSION:-}" ]; then
  eval '_ros2_macos_dir="${${(%):-%x}:A:h}"'
  _ros2_macos_shell=zsh
else
  _ros2_macos_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  _ros2_macos_shell=bash
fi
. "$_ros2_macos_dir/venv/bin/activate"
. "$_ros2_macos_dir/setup.$_ros2_macos_shell"
unset _ros2_macos_dir _ros2_macos_shell
EOF
{
  echo "distro=$distro"
  echo "variant=$variant"
  echo "release=$release"
  echo "addons=${addons[*]:-}"
  echo "addons_required=${pulled[*]:-}"
  echo "python=$python"
  echo "dev_tools=$dev_tools"
} > "$stage/$MARKER"

# -- into place: the old install is kept as <prefix>.old until the new one works -----------------
if [ -e "$prefix" ]; then
  rm -rf "${prefix:?}.old"
  mv "$prefix" "$prefix.old"
fi
mkdir -p "$(dirname "$prefix")"
mv "$stage" "$prefix"
rollback() {
  echo "install.sh: the new install failed; putting back what was there" >&2
  rm -rf "${prefix:?}"
  if [ -e "$prefix.old" ]; then mv "$prefix.old" "$prefix"; fi
}
trap 'status=$?; rm -rf "$work"; if [ $status -ne 0 ]; then rollback; fi' EXIT

# -- the venv (made where it stays: a venv records its own absolute path) -----------------------
say "making the venv"
"$python" -m venv "$prefix/venv"
VPY="$prefix/venv/bin/python"
"$VPY" -m pip install -q --disable-pip-version-check --upgrade pip

# Python requirements: shipped in the archive, else taken from the release's commit.
req() {   # req <file under share/> <path in the repository at the tag>
  local shipped="$prefix/share/$1" out="$work/req-$(basename "$1")"
  if [ -f "$shipped" ]; then echo "$shipped"; return 0; fi
  if [ -n "$from_dir" ] && [ -f "$from_dir/$2" ]; then echo "$from_dir/$2"; return 0; fi
  if [ -z "$from_dir" ] && fetch "https://raw.githubusercontent.com/$REPO/$tag/$2" "$out" 2>/dev/null; then
    echo "$out"; return 0
  fi
  return 1
}
if [ "$variant" = ros-base ]; then
  r="$(req ros2_macos/requirements-runtime.txt requirements-ros-base.txt)" || die "no Python requirements for $tag"
else
  r="$(req ros2_macos/requirements-runtime.txt requirements-runtime.txt)" || die "no Python requirements for $tag"
fi
reqs=(-r "$r")
# An add-on without a list (its archive should have one, empty if it needs nothing) does not stop the
# install, but the user hears of it, now and at the end.
unlisted=()
for a in ${wanted[@]+"${wanted[@]}"}; do
  if r="$(req "ros2_macos_addons/$a.requirements.txt" "addons/$a/requirements.txt")"; then reqs+=(-r "$r")
  else unlisted+=("$a"); echo "install.sh: warning: no list of the Python packages of add-on $a" >&2; fi
done
if [ "$dev_tools" = 1 ]; then
  r="$(req ros2_macos/requirements-dev-tools.txt requirements-dev-tools.txt)" || die "no requirements-dev-tools.txt for $tag"
  reqs+=(-r "$r")
  # colcon builds C and C++ packages with cmake, which neither macOS nor the Command Line Tools have (on Ubuntu ROS'
  # own packages bring it). The lists of the first releases lack it: the version all distros are built with.
  grep -q '^cmake' "$r" || reqs+=("cmake==3.31.6")
fi
say "installing the Python packages"
"$VPY" -m pip install -q --disable-pip-version-check "${reqs[@]}"

# -- rosdep ------------------------------------------------------------------------------------
if [ "$dev_tools" = 1 ]; then
  if [ -x "$prefix/bin/ros2-macos-rosdep-init" ]; then
    say "setting up rosdep in ~/.ros/rosdep (no sudo; it downloads its index, which can take several minutes)"
    bash -c '. "$1/activate" && ros2-macos-rosdep-init' _ "$prefix" \
      || echo "note: rosdep setup failed; run 'ros2-macos-rosdep-init' after 'source $prefix/activate'"
  else
    echo "note: this release has no rosdep rules of its own; rosdep would resolve keys to Homebrew."
  fi
fi

# -- check and tell ----------------------------------------------------------------------------
say "checking"
bash -c '. "$1/activate" && python3 -c "import rclpy" && ros2 pkg list >/dev/null' _ "$prefix" \
  || die "the install at $prefix does not start (source $prefix/activate; python3 -c 'import rclpy')"
rm -rf "${prefix:?}.old"
trap 'rm -rf "$work"' EXIT

q() { printf '%q' "$1"; }
licence_note=""
case " ${wanted[*]:-} " in
  *" gazebo "*) licence_note="
Licence note: the gazebo add-on contains Qt Charts, which is GPL-3.0-only (no LGPL option; the
rest of it is under its own licences). Gazebo's GUI loads it only for its plotting panels. What it
is and how to remove it: $(q "$prefix/opt/qt5/share/licenses/qtcharts/NOTE")
" ;;
esac
python_note=""
if [ ${#unlisted[@]} -gt 0 ]; then python_note="
WARNING: the Python packages of these add-ons were NOT installed: ${unlisted[*]}. Their archives have no
list of them and it could not be fetched, so some of their Python programs may fail to start. The lists are
addons/<name>/requirements.txt at https://github.com/$REPO/tree/$distro; install one with
    $(q "$prefix/venv/bin/pip") install -r requirements.txt
"; fi
cat <<EOF

ROS 2 $distro ($variant${addons[*]:+ + ${addons[*]}}, $tag) is installed in $prefix.
${pulled[*]:+Installed too, because an add-on above requires it: ${pulled[*]}.
}$licence_note$python_note

Use it in a shell:
    source $(q "$prefix/activate")
To have it in every new zsh, add that line to ~/.zshrc (bash: ~/.bash_profile).

Upgrade:   install.sh --distro $distro --variant $variant ${addons[*]:+$(printf -- '--addon %s ' "${addons[@]}")}--prefix $(q "$prefix") --upgrade
Remove:    install.sh --prefix $(q "$prefix") --uninstall
EOF
