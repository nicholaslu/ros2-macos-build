#!/usr/bin/env bash
# Icon themes for rqt, installed as .deps/icons/share/icons/ and shipped as opt/icons.
#
# rqt draws its buttons with QIcon::fromTheme(), which returns a null icon (an empty
# button) when the active theme lacks the name. qt_gui prefers Tango (tango_icons_vendor)
# and falls back to the *system* theme; macOS has none, so every name Tango lacks
# (zoom-original, object-rotate-left/right, ... in rqt_image_view) renders blank.
# Ubuntu resolves them through Yaru -> Humanity -> Adwaita, so the prefix carries that
# chain, taken from the Ubuntu archive of the distro:
#
#   Yaru          Ubuntu's own theme (26.04 for Lyrical, 24.04 for Jazzy, 22.04 for Humble); its legacy/
#                 directories are where zoom-original and object-rotate-* come from.
#                 Trimmed to legacy/ and actions/ (the full theme is 92 MB).
#   Humanity      what Yaru inherits on Ubuntu. Trimmed to what a toolbar can ask for.
#   rqtFallback   Adwaita 41's legacy full-colour icons, then its symbolic SVGs also
#                 under the plain freedesktop name, for whatever the two above lack.
#                 Adwaita 41 (Ubuntu 22.04's package, used for both distros) is the
#                 last release that has legacy/; GNOME 46 (Ubuntu 24.04) dropped it.
#                 Its own symbolic set is used, so no Homebrew adwaita-icon-theme.
#
# qt_gui (patches/qt_gui_cpp_macos_cpp_plugins.patch) finds opt/icons/share/icons
# relative to the prefix. Each theme directory keeps its package's copyright file as
# COPYRIGHT; the GPL/LGPL/GFDL/CC texts those refer to ship in share/common-licenses; both are also
# in share/licenses/icons (tools/package.py requires it).
source "$(dirname "$0")/../common.sh"

distro="$(sed -n 's/^# ros2-release:[[:space:]]*release-\([a-z]*\)-.*/\1/p' "$ROOT/ros2_macos.repos")"
POOL=http://archive.ubuntu.com/ubuntu/pool/main
case "$distro" in
  jazzy)   # Ubuntu 24.04
    yaru_url=$POOL/y/yaru-theme/yaru-theme-icon_24.04.2-0ubuntu1_all.deb
    yaru_sha=16d957e51d9699105551d50f47fb788e33d91f706ae7cdfcb3e36386c2d8a138 ;;
  humble)  # Ubuntu 22.04 (jammy-updates)
    yaru_url=$POOL/y/yaru-theme/yaru-theme-icon_22.04.5_all.deb
    yaru_sha=011c32a148aaf98e91defe1b6d2d6b2031de63b763c930b408d2dd8a74e1510d ;;
  lyrical) # Ubuntu 26.04 (resolute)
    yaru_url=$POOL/y/yaru-theme/yaru-theme-icon_26.04.5.1ubuntu_all.deb
    yaru_sha=d0269daa895d85a72948995497a0848ab3bd6138df59b52c21a814ccf4c7b0a6 ;;
  *) echo "no Yaru pin for distro '$distro'" >&2; exit 1 ;;
esac
# Humanity 0.6.16 is the version of both 22.04 and 24.04.
humanity_url=$POOL/h/humanity-icon-theme/humanity-icon-theme_0.6.16_all.deb
humanity_sha=a9bb76c7eb926bd97e50455a79f266de826a246b2250e1ac4aebcda013dd51c7
adwaita_url=$POOL/a/adwaita-icon-theme/adwaita-icon-theme_41.0-1ubuntu1_all.deb
adwaita_sha=9391c87c5479507895be429434d6ebd60593e8f3a708fec6cd7950579128debc

# The .deb data members are zstd-compressed and macOS has no zstd (Homebrew's, a
# build tool like the one package.sh uses).
ZSTD="$(command -v zstd || true)"
for z in /opt/homebrew/bin/zstd /usr/local/bin/zstd; do
  if [[ -z "$ZSTD" && -x "$z" ]]; then ZSTD="$z"; fi
done
[[ -n "$ZSTD" ]] || { echo "zstd not found (brew install zstd)" >&2; exit 1; }

extract() {  # extract <name> <deb>: unpack the .deb's files into $DEPS/src/<name>
  local dir="$DEPS/src/$1"
  rm -rf "$dir" && mkdir -p "$dir"
  (cd "$dir" && ar x "$2" && "$ZSTD" -dcq data.tar.zst | tar x && rm -f ./*.tar.* debian-binary)
}

yaru_deb="$(fetch "$yaru_url" "$yaru_sha")"
extract yaru "$yaru_deb"
humanity_deb="$(fetch "$humanity_url" "$humanity_sha")"
extract humanity "$humanity_deb"
adwaita_deb="$(fetch "$adwaita_url" "$adwaita_sha")"
extract adwaita "$adwaita_deb"

OUT="$DEPS/icons"
rm -rf "$OUT" && mkdir -p "$OUT/share/icons"

python3 - "$DEPS/src" "$OUT/share/icons" <<'PY'
import os, re, shutil, sys

src, out = sys.argv[1:3]

def icons(pkg, theme):
    return os.path.join(src, pkg, "usr/share/icons", theme)

def read_theme(path):
    """index.theme as an ordered list of (section, [(key, value)])."""
    sections, cur = [], None
    for line in open(os.path.join(path, "index.theme"), encoding="utf-8"):
        line = line.rstrip("\n")
        m = re.match(r"\[(.+)\]$", line)
        if m:
            cur = (m.group(1), [])
            sections.append(cur)
        elif "=" in line and cur is not None:
            k, v = line.split("=", 1)
            cur[1].append((k, v))
    return sections

def write_theme(path, sections, inherits, dirs):
    """index.theme with Inherits replaced, listing only the directories that exist."""
    keep = set(dirs)
    lines = []
    for name, kv in sections:
        if name != "Icon Theme" and name not in keep:
            continue
        lines.append(f"[{name}]")
        for k, v in kv:
            if name == "Icon Theme":
                if k == "Inherits":
                    if not inherits:
                        continue
                    v = inherits
                elif k == "Directories":
                    v = ",".join(dirs)
                elif k == "ScaledDirectories":
                    continue
            lines.append(f"{k}={v}")
        lines.append("")
    with open(os.path.join(path, "index.theme"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))

def copyright(pkg, dest):
    doc = os.path.join(src, pkg, "usr/share/doc")
    shutil.copy(os.path.join(doc, os.listdir(doc)[0], "copyright"), os.path.join(dest, "COPYRIGHT"))

def trim(theme_src, theme_dst, keep, inherits):
    """Copy the directories whose last component is in `keep`; write a matching index."""
    sections = read_theme(theme_src)
    listed = dict(sections[0][1])["Directories"].split(",")
    dirs = []
    for d in listed:
        s = os.path.join(theme_src, d)
        if d.split("/")[-1] in keep or d.split("/")[0] in keep:
            if os.path.isdir(s):
                shutil.copytree(s, os.path.join(theme_dst, d), symlinks=True)
                dirs.append(d)
    write_theme(theme_dst, sections, inherits, dirs)

# --- Yaru: legacy/ and actions/ only ------------------------------------------
yaru = os.path.join(out, "Yaru")
os.makedirs(yaru)
trim(icons("yaru", "Yaru"), yaru, {"legacy", "actions"}, "Humanity,rqtFallback,hicolor")
copyright("yaru", yaru)

# --- Humanity: what a toolbar or a button can ask for ----------------------------
hum = os.path.join(out, "Humanity")
os.makedirs(hum)
trim(icons("humanity", "Humanity"), hum, {"actions", "status", "emblems"}, "rqtFallback,hicolor")
copyright("humanity", hum)

# --- rqtFallback: Adwaita 41 legacy full colour, then symbolic under plain names ----
ad = icons("adwaita", "Adwaita")
fb = os.path.join(out, "rqtFallback")
os.makedirs(fb)
dirs, sections, legacy_names = [], [], set()
for size in sorted(os.listdir(ad)):
    leg = os.path.join(ad, size, "legacy")
    if not os.path.isdir(leg):
        continue
    d = f"{size}/legacy"
    shutil.copytree(leg, os.path.join(fb, d), symlinks=True)
    dirs.append(d)
    legacy_names |= {os.path.splitext(n)[0] for n in os.listdir(leg)}
    if size == "scalable":
        sections.append((d, [("Size", "48"), ("MinSize", "8"), ("MaxSize", "512"),
                             ("Type", "Scalable"), ("Context", "Actions")]))
    else:
        sections.append((d, [("Size", size.split("x")[0]), ("Type", "Fixed"), ("Context", "Actions")]))
# Qt collects every directory matching the requested size and a scalable symbolic SVG
# wins the tie, so a symbolic icon gets its plain name only where the legacy set has no
# full-colour one: otherwise the colour icon would never be used.
for ctx in sorted(os.listdir(os.path.join(ad, "scalable"))):
    cdir = os.path.join(ad, "scalable", ctx)
    svgs = [n for n in os.listdir(cdir) if n.endswith("-symbolic.svg")]
    if not svgs or ctx == "legacy":
        continue
    d = f"scalable/{ctx}"
    os.makedirs(os.path.join(fb, d))
    for n in svgs:
        shutil.copy(os.path.join(cdir, n), os.path.join(fb, d, n))
        plain = n[:-len("-symbolic.svg")]
        if plain not in legacy_names:
            shutil.copy(os.path.join(cdir, n), os.path.join(fb, d, plain + ".svg"))
    dirs.append(d)
    sections.append((d, [("Size", "16"), ("MinSize", "8"), ("MaxSize", "512"),
                         ("Type", "Scalable"), ("Context", ctx.capitalize())]))
header = [("Name", "rqtFallback"),
          ("Comment", "Adwaita 41 legacy icons, and its symbolic icons under plain names"),
          ("Directories", "")]
write_theme(fb, [("Icon Theme", header)] + sections, "", dirs)
copyright("adwaita", fb)
PY

rm -rf "$DEPS/src/yaru" "$DEPS/src/humanity" "$DEPS/src/adwaita"
# The COPYRIGHT files point to /usr/share/common-licenses for the GPL, LGPL and
# GFDL texts; ship those texts with the themes (deps/icons/common-licenses).
mkdir -p "$OUT/share/common-licenses"
cp "$ROOT/deps/icons/common-licenses/"* "$OUT/share/common-licenses/"
cp "$OUT/share/common-licenses/GPL-3" "$OUT/share/common-licenses/GPL"
# And as share/licenses/icons/, where tools/package.py looks for every library's texts: the
# themes' COPYRIGHT files (their packages' copyright files: who wrote what, under which licence) and the texts.
install_licenses "$OUT" icons "$OUT"/share/icons/{Yaru,Humanity,rqtFallback}/COPYRIGHT \
  "$OUT"/share/common-licenses/{GFDL-1.2,GPL-2,GPL-3,LGPL-2.1,LGPL-3,CC-BY-SA-4.0,CC-BY-SA-3.0,CC-BY-3.0}
yaru_ver="${yaru_url##*icon_}"; yaru_ver="${yaru_ver%%_*}"; yaru_ver="${yaru_ver%%-*}"
license_info "$OUT" icons "Yaru $yaru_ver, Humanity 0.6.16, Adwaita 41" \
  "mixed: CC-BY-SA, GPL-3.0-or-later, LGPL, GFDL, CC-BY per theme and file (the COPYRIGHT of each theme)"
make_relocatable "$OUT"
echo "icons: $(du -sh "$OUT" | cut -f1) in $OUT"
du -sh "$OUT"/share/icons/*
