#!/usr/bin/env python3
"""Package a colcon overlay built on an unpacked core archive as an add-on archive.

    tools/package_addon.py --name nav2 --version "Nav2 1.3.14" \\
        --core-archive ros2-jazzy-....tar.xz --overlay <overlay>/install --out out/addon-nav2 \\
        --dep ompl=.deps/ompl ... --alias "<scratch core prefix>" --build-python .venv/bin/python3 \\
        [--require ros2_control=<its archive>]...

What it does (README, "Add-ons"):

  1. unpacks the core archive afresh into --out (the scratch core the overlay was built
     on has Python caches and other leftovers), and checks it against its core.info; then
     the archives of the add-ons this one requires (addons/<name>/requires.txt, --require
     <name>=<archive>, required ones first), each checked against this core and against what
     it requires itself. Their files are treated as the core's: never overwritten, unchanged
     (hashes), libraries are found there, and not in this add-on's manifest;
  2. copies the overlay's installed files into it, except colcon's own setup scripts, and
     the third-party prefixes (--dep) as opt/<name> with a <name>_macos_dep pseudo-package;
     any path the core already has is a collision and fails the packaging: an add-on only
     adds files;
  3. gives every Mach-O it added @loader_path-relative rpaths and @rpath references
     (tools/package.py, the same code as for the core; core libraries are found by name
     in the combined prefix), re-signs, fixes shebangs, makes CMake/pkg-config files
     relative;
  4. checks no core file changed (hashes before and after);
  5. writes share/ros2_macos/rosdep/addons/<name>.yaml (what rosdep need not install while the add-on is there),
     share/ros2_macos_addons/<name>.files (every file the add-on adds, itself
     included), <name>.core (the core it was built for: its slug and file-list hash; and
     `requires=<names>` with the hash of each required add-on's manifest) and
     <name>.requirements.txt (--requirements: its Python packages, for the user's venv);
  6. archives exactly those files under the core's top directory name:
     <out>/../<archive name>.tar.xz unpacks next to the core's.

Run tools/check_relocatable.py on <out>/<top> (the combined prefix) afterwards.
"""
from concurrent.futures import ThreadPoolExecutor
import argparse
import hashlib
import os
import re
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import addon  # noqa: E402
import macho  # noqa: E402
import package  # noqa: E402
import rosdep_yaml  # noqa: E402

# colcon's own files at the root of an install space: the core's setup scripts serve the add-on.
OVERLAY_SKIP = ("setup.", "local_setup.", "_local_setup_util_", "COLCON_IGNORE", ".colcon_install_layout")
log = package.log


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def tree_hashes(prefix, files):
    return {p: (os.readlink(os.path.join(prefix, p)) if os.path.islink(os.path.join(prefix, p))
                else sha256(os.path.join(prefix, p))) for p in files}


class AddonPackager(package.Packager):
    def __init__(self, overlay, out, aliases, core_files):
        super().__init__(overlay, out, None)
        self.core_files = set(core_files)
        self.ws_build = os.path.join(os.path.dirname(os.path.realpath(overlay)), "build")
        self.new_machos = []
        self.collisions = []
        # Places that are the core prefix to the overlay's binaries (the scratch core it was
        # built on): their libraries are the ones in out/.
        self.path_map += [(os.path.realpath(a), self.out) for a in aliases]
        self.aliases = [os.path.realpath(a) for a in aliases]

    def to_out(self, path):
        real = os.path.realpath(path) if os.path.exists(path) else path
        # A *_vendor package's own build tree (<ws>/build/<pkg>/<pkg>-prefix/src/<pkg>-build/lib/libx.dylib): a plugin
        # built there against the library it belongs to has that directory first in its rpath, and the library is the
        # one installed in opt/<pkg>, not a second copy to bundle.
        m = re.match(re.escape(self.ws_build) + r"/([^/]+)/[^/]+-prefix/src/[^/]+-build/(.*)$", real)
        if m:
            mapped = os.path.join(self.out, "opt", m.group(1), m.group(2))
            if os.path.exists(mapped):
                return mapped
        for a in self.aliases:
            for candidate in (path, real):
                if candidate.startswith(a + "/"):
                    mapped = self.out + candidate[len(a):]
                    if os.path.exists(mapped):
                        return mapped
        return super().to_out(path)

    def stage(self):
        """Copy the overlay's files into out/ (the unpacked core), refusing any collision."""
        count = 0
        for dirpath, dirnames, filenames in os.walk(self.src):
            rel_dir = os.path.relpath(dirpath, self.src)
            if rel_dir == ".":
                filenames = [f for f in filenames if not f.startswith(OVERLAY_SKIP)]
            entries = [(d, True) for d in dirnames if os.path.islink(os.path.join(dirpath, d))]
            entries += [(f, False) for f in filenames]
            for name, _ in entries:
                rel = os.path.normpath(os.path.join(rel_dir, name))
                src, dst = os.path.join(self.src, rel), os.path.join(self.out, rel)
                if rel in self.core_files or os.path.lexists(dst):
                    self.collisions.append(rel)
                    continue
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                if os.path.islink(src):
                    os.symlink(os.readlink(src), dst)
                else:
                    shutil.copy2(src, dst)
                    if macho.is_macho(dst):
                        self.origin[dst] = src
                        self.new_machos.append(dst)
                count += 1
        log(f"copied {count} files from the overlay")

    def add_dep(self, name, prefix, on_path=False):
        target = os.path.join(self.out, "opt", name)
        if os.path.exists(target):
            self.collisions.append(f"opt/{name} (a third-party prefix the core already ships)")
            return
        super().add_dep(name, prefix, on_path)
        for d, _, fs in os.walk(target):
            for f in fs:
                p = os.path.join(d, f)
                if macho.is_macho(p) and not os.path.islink(p):
                    self.new_machos.append(p)

    def merge_dep(self, name, prefix, target_rel):
        """Add the files of a third-party prefix to a prefix the core already has (opt/qt5: Qt Quick's modules),
        not as an opt/<name> of its own. Only new files: a path the core has is a collision. The licence texts
        and INFO the prefix brings (share/licenses/<name>/) are the add-on's record of what it added there."""
        prefix = os.path.realpath(prefix)
        target = os.path.join(self.out, target_rel)
        if not os.path.isdir(target):
            self.collisions.append(f"{target_rel} (the core has no such prefix to add {name} to)")
            return
        self.deps.append(name)
        self.merged[name] = target_rel
        self.path_map.append((prefix, target))
        log(f"adding {name} from {prefix} to {target_rel}")
        count = 0
        for dirpath, dirnames, filenames in os.walk(prefix):
            rel_dir = os.path.relpath(dirpath, prefix)
            if rel_dir == ".":
                filenames = [f for f in filenames if not f.startswith(".")]   # .merge-into-core, .ci-key
            entries = [d for d in dirnames if os.path.islink(os.path.join(dirpath, d))] + filenames
            for entry in entries:
                rel = os.path.normpath(os.path.join(rel_dir, entry))
                src, dst = os.path.join(prefix, rel), os.path.join(target, rel)
                if os.path.join(target_rel, rel) in self.core_files or os.path.lexists(dst):
                    self.collisions.append(os.path.join(target_rel, rel))
                    continue
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                if os.path.islink(src):
                    os.symlink(os.readlink(src), dst)
                else:
                    shutil.copy2(src, dst)
                    if macho.is_macho(dst):
                        self.origin[dst] = src
                        self.new_machos.append(dst)
                count += 1
        log(f"{count} files of {name} added to {target_rel}")

    def fix_parent_prefix_paths(self):
        """The overlay recorded the prefixes it was built on (its own install directory and the
        scratch core) in share/ament_index/resource_index/parent_prefix_path/<package>. Inside
        the core a package has no parent prefix, as the core's own packages have none."""
        count = 0
        for rel in self.new_files:
            if rel.startswith("share/ament_index/resource_index/parent_prefix_path/"):
                open(os.path.join(self.out, rel), "w").close()
                count += 1
        log(f"emptied {count} parent_prefix_path entries")

    def fix_spaces_in_exports(self):
        """ament_export_include_directories & co. put a variable (Eigen's include directory,
        say) into a CMake list unquoted, so a core unpacked into a path with a space is split in
        two items: `/x/dir with` (absolute) and `space/<top>/opt/eigen/include` (taken as relative
        to the package's share directory). Put the pieces back together relative to the prefix.
        A path with more blanks splits into more items: `/x/my ros 2/<top>` gives `/x/my`, `ros`
        and `2/<top>/...`; the ones in the middle are dropped like the first."""
        count = 0
        for alias in self.aliases:
            if not re.search(r"\s", alias):
                continue
            pieces = re.split(r"\s+", alias)
            head, middle, rest = pieces[0], pieces[1:-1], pieces[-1]
            for rel in self.new_files:
                if not rel.endswith(".cmake"):
                    continue
                path = os.path.join(self.out, rel)
                with open(path, encoding="utf-8") as f:
                    text = f.read()
                new = re.sub(r"(\$\{\w+_DIR\}/(?:\.\./)+)" + re.escape(rest) + "/", r"\1", text)
                # The pieces before the last stand in the list one after the other: the first one
                # absolute, each middle one made relative to the package's share directory like the
                # last (${<pkg>_DIR}/../../<piece>) or bare. Only that run goes, never an equal item
                # elsewhere. `;run` goes; a run first in its list (`"run;`) takes the separator after it.
                run = re.escape(head) + "".join(r";(?:\$\{\w+_DIR\}/(?:\.\./)+)?" + re.escape(m) for m in middle)
                new = re.sub(r";" + run + r"(?=[;\"])", "", new)
                new = re.sub(r"\"" + run + r"(;|(?=\"))", '"', new)
                if new != text:
                    with open(path, "w", encoding="utf-8") as f:
                        f.write(new)
                    count += 1
        log(f"repaired {count} CMake files whose lists were split at a space of the build path")

    def relocate(self):
        """Like Packager.relocate, but only for the Mach-O files this add-on adds."""
        self.queue = list(dict.fromkeys(self.new_machos))
        self.binaries = {}
        done = set()
        while self.queue:
            batch = [p for p in dict.fromkeys(self.queue) if p not in done]
            self.queue = []
            with ThreadPoolExecutor(8) as pool:
                infos = list(pool.map(macho.read, batch))
            for info in infos:
                self.binaries[info.path] = info
            for path in batch:
                done.add(path)
                try:
                    self.process(path)
                except RuntimeError as e:
                    self.errors.append(str(e))
        log(f"relocated {len(done)} Mach-O files, changed {len(self.changed)}")


SOURCE_PLACEHOLDER = "@BUILD-COMMIT@"   # addons/common.sh: record_source


def complete_sources(prefix, files, commit, dirty):
    """Every SOURCE file the add-on ships (opt/<name>/share/licenses/<name>/SOURCE, also the ones merged into the core's
    opt/qt5) says which commit of the repository its build scripts are at: the commit this archive is packaged from.
    Returns the problems; none if every entry of every SOURCE file now names a 40-digit commit."""
    errors, n = [], 0
    for f in files:
        if os.path.basename(f) != "SOURCE" or "/share/licenses/" not in f:
            continue
        path = os.path.join(prefix, f)
        with open(path, encoding="utf-8") as fh:
            text = fh.read()
        entries = text.count(" corresponding source")
        if not commit or not re.fullmatch(r"[0-9a-f]{40}", commit):
            errors.append(f"{f}: no commit to write (--commit <40 hex digits>)")
            continue
        value = commit + (" (and uncommitted changes to tracked files: this archive was built from a modified tree)" if dirty else "")
        text = text.replace(SOURCE_PLACEHOLDER, value)
        if entries == 0 or SOURCE_PLACEHOLDER in text or len(re.findall(r"^  commit: +[0-9a-f]{40}", text, re.M)) != entries:
            errors.append(f"{f}: not every entry names a commit")
            continue
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(text)
        n += 1
    log(f"SOURCE files: {n} completed with commit {commit[:12] if commit else '-'}{' (modified tree)' if dirty else ''}")
    return errors


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--name", required=True, help="add-on name: nav2")
    ap.add_argument("--version", required=True, help="human-readable version, shown by `ros2-macos-addon list`")
    ap.add_argument("--core-archive", required=True)
    ap.add_argument("--overlay", required=True, help="the overlay's install directory")
    ap.add_argument("--out", required=True, help="directory to work in; the combined prefix ends up in <out>/<top>")
    ap.add_argument("--archive", help="output archive (default: <out>/<name>.tar.xz)")
    ap.add_argument("--dep", action="append", default=[], metavar="NAME=PREFIX")
    ap.add_argument("--path-dep", action="append", default=[], metavar="NAME=PREFIX")
    ap.add_argument("--alias", action="append", default=[], help="a path that is the core prefix to the overlay's binaries")
    ap.add_argument("--requirements", required=True, help="the add-on's requirements.txt (a file without packages if it needs none): shipped as "
                    "share/ros2_macos_addons/<name>.requirements.txt, and its packages are rosdep keys the add-on provides")
    ap.add_argument("--require", action="append", default=[], metavar="NAME=ARCHIVE",
                    help="the archive of an add-on this one requires (addons/<name>/requires.txt), required ones first; repeatable")
    ap.add_argument("--build-python")
    ap.add_argument("--commit", default="", help="the commit of this repository the archive is packaged from (written into the SOURCE files)")
    ap.add_argument("--dirty", action="store_true", help="the tree has uncommitted changes to tracked files: the SOURCE files say so")
    a = ap.parse_args()

    top, archive_files = addon.archive_top_and_list(a.core_archive)
    out = os.path.realpath(a.out)
    if os.path.exists(out):
        shutil.rmtree(out)
    os.makedirs(out)
    log(f"unpacking {a.core_archive}")
    subprocess.run(["/usr/bin/tar", "-xf", a.core_archive, "-C", out], check=True)
    prefix = os.path.join(out, top)
    info = addon.read_info(os.path.join(prefix, addon.CORE_INFO))
    core_files = addon.file_list(prefix)
    core_hash = addon.list_hash(core_files)
    if core_hash != info["files_sha256"] or core_hash != addon.list_hash(archive_files):
        sys.exit(f"{a.core_archive} does not match its own core.info (file list hash {core_hash[:12]}, "
                 f"recorded {info['files_sha256'][:12]})")
    core_variant = info.get("variant", "desktop")
    if core_variant != "desktop":
        sys.exit(f"{a.core_archive} is the {core_variant} archive: add-ons are built on the desktop archive")
    log(f"core {info['slug']} ({core_variant}): {len(core_files)} files, file list sha256 {core_hash[:16]}")

    # The add-ons this one requires are part of what it is built on, as the core is.
    wanted = addon.requires(a.name)
    given = [spec.partition("=")[0] for spec in a.require]
    if given != wanted:
        sys.exit(f"add-on {a.name} requires {', '.join(wanted) or 'nothing'} (addons/{a.name}/requires.txt), --require gave {', '.join(given) or 'nothing'} "
                 "(in that order: required add-ons first)")
    meta_dir_rel = "share/ros2_macos_addons"
    required_hashes = {}
    for spec in a.require:
        rname, _, rarchive = spec.partition("=")
        rtop, rfiles = addon.archive_top_and_list(rarchive)
        if rtop != top:
            sys.exit(f"{rarchive} has the top directory {rtop}, the core's is {top}")
        for rf in (f"{meta_dir_rel}/{rname}.core", f"{meta_dir_rel}/{rname}.files"):
            if rf not in rfiles:
                sys.exit(f"{rarchive} is not the archive of add-on {rname}: no {rf}")
        clash = sorted(set(rfiles) & set(addon.file_list(prefix)))
        if clash:
            sys.exit(f"{rarchive} would overwrite {len(clash)} files already there (first: {clash[0]})")
        subprocess.run(["/usr/bin/tar", "-xf", rarchive, "-C", out], check=True)
        rinfo = addon.read_info(os.path.join(prefix, meta_dir_rel, f"{rname}.core"))
        if rinfo.get("core_files_sha256") != core_hash:
            sys.exit(f"{rarchive} was built for another core ({rinfo.get('core_files_sha256', '?')[:12]}), this is {core_hash[:12]}")
        missing = [x for x in addon.read_requires(rinfo) if x not in required_hashes]
        if missing:
            sys.exit(f"{rarchive}: add-on {rname} requires {', '.join(missing)}, which --require did not give before it")
        for x in addon.read_requires(rinfo):
            if rinfo.get(f"requires_{x}_files_sha256") != required_hashes[x]:
                sys.exit(f"{rarchive}: add-on {rname} was built against another {x} than the one given")
        listed = [ln for ln in open(os.path.join(prefix, meta_dir_rel, f"{rname}.files"), encoding="utf-8").read().split("\n") if ln]
        absent = [ln for ln in listed if not os.path.lexists(os.path.join(prefix, ln))]
        if absent:
            sys.exit(f"{rarchive}: {len(absent)} files of its manifest are missing")
        required_hashes[rname] = sha256(os.path.join(prefix, meta_dir_rel, f"{rname}.files"))
        log(f"required add-on {rname}: {len(listed)} files, manifest sha256 {required_hashes[rname][:16]}")
    base_files = addon.file_list(prefix)   # the core's files and those of the required add-ons
    before = tree_hashes(prefix, base_files)

    p = AddonPackager(a.overlay, prefix, a.alias, base_files)
    p.stage()
    for spec in a.dep:
        name, _, dep_prefix = spec.partition("=")
        marker = os.path.join(dep_prefix, ".merge-into-core")   # files for a prefix of the core (addons/gazebo/deps/qtquick)
        if os.path.isfile(marker):
            with open(marker) as f:
                p.merge_dep(name, dep_prefix, f.read().strip())
        else:
            p.add_dep(name, dep_prefix)
    for spec in a.path_dep:
        name, _, dep_prefix = spec.partition("=")
        p.add_dep(name, dep_prefix, on_path=True)
    if p.collisions:
        log(f"\n{len(p.collisions)} path(s) collide with the core; an add-on must only add files:")
        for c in p.collisions[:100]:
            log("  " + c)
        sys.exit(1)
    p.new_files = sorted(set(addon.file_list(prefix)) - set(base_files))
    # The core's rule for every third-party prefix the add-on ships (--dep, --path-dep): licence texts
    # and an INFO with version and licence; vendor packages it adds are listed with what they ship.
    # Both go into THIRD_PARTY_LICENSES-<name>.md, next to the core's THIRD_PARTY_LICENSES.md.
    core_opt = {f.split("/")[1] for f in base_files if f.startswith("opt/") and f.count("/") > 1}
    added_opt = {f.split("/")[1] for f in p.new_files if f.startswith("opt/") and f.count("/") > 1} - core_opt
    p.errors += complete_sources(prefix, p.new_files, a.commit, a.dirty)
    p.check_licenses([], addon=a.name, opt_names=added_opt)
    p.relocate()
    p.sign()
    p.fix_shebangs()
    p.fix_build_paths()
    p.drop_vendor_library_paths(only=set(p.new_files))
    p.fix_parent_prefix_paths()
    p.fix_spaces_in_exports()
    if p.errors:
        log(f"\n{len(p.errors)} problem(s):")
        for e in p.errors[:200]:
            log("  " + e)
        sys.exit(1)

    after = tree_hashes(prefix, base_files)
    changed = [f for f in base_files if before[f] != after.get(f)]
    if changed:
        log(f"\n{len(changed)} core file(s) were modified; an add-on must never touch the core or the add-ons it requires:")
        for c in changed[:100]:
            log("  " + c)
        sys.exit(1)
    log(f"checked: all {len(core_files)} core files" + (f" and {len(base_files) - len(core_files)} files of {', '.join(given)}" if given else "") + " are unchanged")

    # What rosdep may skip for a workspace on this prefix: share/ros2_macos/rosdep/addons/<name>.yaml (a file of the add-on, in its manifest).
    added_now = sorted(set(addon.file_list(prefix)) - set(base_files))
    rosdep_yaml.write_addon(prefix, a.name, a.requirements, added_now, core_opt)

    # Manifest and binding.
    meta_dir = os.path.join(prefix, "share", "ros2_macos_addons")
    os.makedirs(meta_dir, exist_ok=True)
    with open(os.path.join(meta_dir, f"{a.name}.core"), "w") as f:
        f.write(f"addon={a.name}\nversion={a.version}\ncore_slug={info['slug']}\ncore_variant={core_variant}\ncore_files_sha256={core_hash}\n")
        direct = addon.direct_requires(a.name)
        if direct:
            f.write(f"requires={','.join(direct)}\n")
            for r in direct:
                f.write(f"requires_{r}_files_sha256={required_hashes[r]}\n")
    # What install.sh and a user's `pip install -r` read: no checkout of this repository is needed for an add-on, as for the core.
    shutil.copyfile(a.requirements, os.path.join(meta_dir, f"{a.name}.requirements.txt"))
    manifest = os.path.join(meta_dir, f"{a.name}.files")
    if os.path.lexists(manifest):
        sys.exit(f"{manifest} exists: add-on {a.name} is in the core already")
    core_set = set(base_files)
    now = addon.file_list(prefix)
    new_files = sorted(set(now) - core_set - {addon.CORE_INFO})
    new_files = sorted(set(new_files) | {f"share/ros2_macos_addons/{a.name}.files"})
    with open(manifest, "w") as f:
        f.write("\n".join(new_files) + "\n")
    log(f"{a.name}: {len(new_files)} files added to the {len(base_files)} of the core" + (f" and {', '.join(given)}" if given else ""))

    archive = os.path.realpath(a.archive or os.path.join(out, f"{a.name}.tar.xz"))
    listing = os.path.join(out, f"{a.name}.list")
    with open(listing, "w") as f:
        f.write("\n".join(f"{top}/{n}" for n in new_files) + "\n")
    if os.path.exists(archive):
        os.remove(archive)
    if subprocess.run(["/usr/bin/tar", "-cJf", archive, "--options", "xz:compression-level=9,xz:threads=0",
                       "-C", out, "-T", listing]).returncode != 0:
        sys.exit("tar failed")
    os.remove(listing)
    log(f"archive: {archive} ({os.path.getsize(archive) / 1e6:.1f} MB)")
    print(prefix)


if __name__ == "__main__":
    main()
