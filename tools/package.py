#!/usr/bin/env python3
"""Turn ws/install into a self-contained, relocatable prefix.

    tools/package.py <install dir> <output dir> [--python-site <site-packages>]

Copies the install into <output dir>, then:

  1. adds PySide2/shiboken2 from --python-site (the venv the workspace was built
     with), the Qt plugins rqt and RViz need, and the third-party prefixes built
     by deps/*/build.sh (--dep), with their headers and CMake files;
  2. for every Mach-O file: resolves each dependency that is not part of macOS,
     copies the ones outside the prefix (Homebrew, Qt) into opt/bundled/, and
     rewrites every reference to @rpath/<name>, with LC_RPATH entries that are
     all @loader_path-relative. Nothing then depends on DYLD_LIBRARY_PATH or on
     the path the prefix was built or unpacked at;
  3. re-signs what it changed (ad hoc; arm64 refuses unsigned code);
  4. points Python shebangs at `/usr/bin/env python3`;
  5. fails unless every third-party prefix it adds (opt/<name> from --dep and --path-dep, and
     the PySide2 packages, whose texts come from --licenses) carries its licence texts and the
     INFO file (version and licence) that deps/*/build.sh writes next to them, and writes
     THIRD_PARTY_LICENSES.md at the top of the prefix from what it found. The *_vendor packages
     the ROS build installs into opt/ are listed there too, with the licence files they have.

With --variant ros-base only the files of the ros-base closure (tools/rosbase.py) are copied, only
the third-party prefixes they need are added, and nothing is bundled from outside the prefix: a file
that needs a library left out of the archive is an error ("cannot resolve ..."). Both kinds of archive
get share/ros2_macos/: the requirement files and the rosdep rules (tools/rosdep_yaml.py).

Run tools/check_relocatable.py on the result.
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import macho  # noqa: E402
import rosbase  # noqa: E402
import rosdep_yaml  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

BUNDLED_LIB = "opt/bundled/lib"
BUNDLED_FRAMEWORKS = "opt/bundled/Frameworks"
QT_PLUGINS = "opt/qt5/plugins"
# Qt plugin directories rqt and RViz use: the Cocoa platform, styles, icon and
# image formats (SVG icons, PNG/JPEG are built into QtGui).
QT_PLUGIN_DIRS = ("platforms", "styles", "iconengines", "imageformats", "platformthemes")
# Never copy an interpreter into the prefix: Python must come from the user's
# environment, and a second libpython in one process crashes.
FORBIDDEN = ("Python.framework", "libpython")


OVERLAY_RPATH_HOOK = """\
# Added by ros2-macos-build (tools/package.py). macOS strips DYLD_* from
# processes started through SIP-protected binaries such as /usr/bin/env, so
# packages built on this prefix get rpaths instead of relying on
# DYLD_LIBRARY_PATH: to their own lib directory, and to every directory they
# link against. Set CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF to opt out.
if(APPLE)
  if(NOT DEFINED CMAKE_INSTALL_RPATH_USE_LINK_PATH)
    set(CMAKE_INSTALL_RPATH_USE_LINK_PATH ON)
  endif()
  if(CMAKE_INSTALL_RPATH_USE_LINK_PATH)
    list(APPEND CMAKE_INSTALL_RPATH "${CMAKE_INSTALL_PREFIX}/lib")
    list(REMOVE_DUPLICATES CMAKE_INSTALL_RPATH)
  endif()
endif()
"""


def log(*args):
    print(*args, flush=True)


# The SDK of the Xcode (or Command Line Tools) the build ran with, wherever that is installed: GitHub's runners have
# /Applications/Xcode_26.6.app, a user has another. Matched by shape, not by $SDKROOT: CMake may have resolved a link.
SDK_PATH = (r"(?:/Applications/[^/;\"'<>$]+\.app/Contents/Developer/Platforms/MacOSX\.platform/Developer|/Library/Developer/CommandLineTools)"
            r"/SDKs/MacOSX[0-9.]*\.sdk")


def drop_sdk_paths(text, pc=False):
    """Take the build machine's SDK out of a CMake (or, pc=True, pkg-config) file. The compiler searches the SDK by itself,
    so an include directory in it is dropped from its list; a library or framework in it becomes `z` / `-lz` or
    `-framework X`. CMake refuses a target whose include directory does not exist, so one such path makes every
    package that uses the target fail to configure."""
    if pc:
        text = re.sub(r"[ \t]*-[IF]\s*" + SDK_PATH + r"[^\s;\"]*", "", text)
        text = re.sub(SDK_PATH + r"/usr/lib/lib([\w+.-]+?)\.(?:tbd|dylib)", r"-l\1", text)
        return re.sub(SDK_PATH + r"/System/Library/Frameworks/(\w+)\.framework(?![\w/])", r"-framework \1", text)
    text = re.sub(SDK_PATH + r"/usr/lib/lib([\w+.-]+?)\.(?:tbd|dylib)", r"\1", text)
    lines = text.split("\n")
    for i, line in enumerate(lines):
        if not re.search(SDK_PATH, line):
            continue
        if "INCLUDE_DIR" in line.upper():
            item = SDK_PATH + r"(?:/usr/include|/System/Library/Frameworks/\w+\.framework(?:/(?:Versions/\w+/)?Headers)?)/?(?=[;\"\s)])"
            line = re.sub(r";" + item, "", line)               # any item but the first of its list
            line = re.sub(r"(?<=[\"\s(])" + item + r";?", "", line)   # the first, or the only one
        else:
            line = re.sub(SDK_PATH + r"/System/Library/Frameworks/(\w+)\.framework(?:/\1)?(?=[;\">\s)])", r"-framework \1", line)
        lines[i] = line
    return "\n".join(lines)


def write_third_party(out, name, rows, vendors, filename="THIRD_PARTY_LICENSES.md", addon=None, notes=()):
    """THIRD_PARTY_LICENSES.md: what the prefix ships from other projects and where the texts are.
    For an add-on (addon=<name>), THIRD_PARTY_LICENSES-<name>.md lists what that add-on adds."""
    first = (f"This add-on archive adds {addon} to the core, together with the libraries below, which are not part of ROS."
             if addon else "This archive is ROS 2 built for macOS together with the libraries below, which are not part of ROS.")
    lines = [
        f"# Third-party licences of {name}", "",
        first,
        "Their licence texts are in the paths given (relative to this directory); the version and the",
        "licence identifier were recorded when each library was built (`deps/<name>/build.sh`).",
        "Where a project offers a choice of licences or has several, the entry says so; the files are the",
        "authority. The ROS packages' own licences are in their `package.xml`",
        "(`share/<package>/package.xml`, element `license`).", "",
        "| Library | Version | Licence | Texts |", "|---|---|---|---|",
    ]
    if addon:
        lines[-2:-2] = ["For the LGPL and GPL libraries the licence directory also has a `SOURCE` file: the tarball the library was",
                        "built from with its sha256, and the repository and commit that hold the build script and patches.", ""]
    for lib, version, licence, where, count in rows:
        lines.append(f"| {lib} | {version} | {licence} | `{where}` ({count} files) |")
    if not addon and any(r[0] in ("qt5", "pyside2") for r in rows):
        lines += ["",
              "PySide2 and shiboken2 are the Python packages in `lib/python*/site-packages`; Qt, PySide2 and the",
              "libraries under LGPL are shared libraries here (`opt/qt5`, `libpyside2`, `libshiboken2`).",
              "Replace them by your own builds of the same sources to use a modified version.", ""]
    else:
        lines.append("")
    if notes:
        # <licence directory>/NOTE of a library: what a recipient has to know about it, in the library's own words.
        lines += ["## Notes", ""]
        for lib, text in notes:
            lines += [f"**{lib}.** {text}", ""]
    if vendors:
        lines += ["## Libraries built inside the ROS workspace (`*_vendor` packages)", "",
                  "These install the library they vendor into `opt/<package>`. Whatever licence files that",
                  "install contains are listed; `none` means the vendor package does not ship the upstream",
                  "text (the package's `package.xml` names its licence and, for most, the upstream's).", "",
                  "| Package | Licence files |", "|---|---|"]
        for vname, found in vendors:
            shown = ", ".join(f"`{f}`" for f in found[:6]) + (f" and {len(found) - 6} more" if len(found) > 6 else "")
            lines.append(f"| {vname} | {shown or 'none'} |")
        lines.append("")
    with open(os.path.join(out, filename), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


def framework_root(path):
    """('/x/QtCore.framework', 'QtCore.framework/Versions/5/QtCore') or None."""
    marker = ".framework/"
    i = path.find(marker)
    if i < 0:
        return None
    root = path[:i + len(".framework")]
    return root, path[len(os.path.dirname(root)) + 1:]


class Packager:
    def __init__(self, src_install, out, python_site, keep=None, strict=False):
        self.src = os.path.realpath(src_install)
        # keep: the files (paths relative to the install) to copy, or None for all of it (--variant)
        self.keep = keep
        # strict (--variant): nothing may be bundled from outside the prefix; a file that needs a
        # library the variant left out is an error, not a reason to copy it in
        self.strict = strict
        self.out = os.path.realpath(out)
        self.python_site = python_site
        self.origin = {}        # out path -> path it was copied from
        self.changed = set()
        self.errors = []
        # Build-machine prefixes and where they are in out/, for fix_build_paths.
        self.path_map = [(self.src, self.out)]
        self.deps = []          # third-party prefixes added as opt/<name>
        self.merged = {}        # add-ons: third-party prefixes whose files go into another prefix: name -> opt/<that>

    # -- staging -----------------------------------------------------------

    def stage(self):
        if os.path.exists(self.out):
            shutil.rmtree(self.out)
        log(f"copying {self.src} -> {self.out}" + (f" ({len(self.keep)} files)" if self.keep is not None else ""))
        ignore = None
        if self.keep is not None:
            wanted = set(self.keep)
            for rel in self.keep:
                while rel:
                    rel = os.path.dirname(rel)
                    wanted.add(rel)
            def ignore(dirpath, names):
                rel = os.path.relpath(dirpath, self.src)
                prefix = "" if rel == "." else rel + os.sep
                return [n for n in names if prefix + n not in wanted]
        shutil.copytree(self.src, self.out, symlinks=True, ignore=ignore)
        for path in macho.walk_machos(self.out):
            self.origin[path] = self.src + path[len(self.out):]

    def add_pyside2(self):
        if not self.python_site:
            return
        dest = os.path.join(self.out, "lib", "python%d.%d" % sys.version_info[:2], "site-packages")
        for name in ("PySide2", "shiboken2"):
            src = os.path.join(self.python_site, name)
            if not os.path.isdir(src):
                self.errors.append(f"{name} not found in {self.python_site}")
                continue
            log(f"adding {name} from {src}")
            target = os.path.join(dest, name)
            shutil.copytree(src, target, symlinks=True,
                            ignore=shutil.ignore_patterns("__pycache__", "*.pyc", "examples",
                                                          "include", "typesystems", "glue"))
            for path in macho.walk_machos(target):
                self.origin[path] = src + path[len(target):]

    def add_licenses(self, name, src):
        """Copy <src> (a directory of licence texts) to share/licenses/<name>."""
        if not os.path.isdir(src):
            self.errors.append(f"licence texts for {name}: {src} is not a directory")
            return
        shutil.copytree(src, os.path.join(self.out, "share", "licenses", name), symlinks=True)

    def add_dep(self, name, prefix, on_path=False):
        """Ship a third-party prefix (deps/<name>/build.sh) whole as opt/<name>.

        Like an apt -dev package it brings headers and CMake/pkg-config files, so
        overlays can build against it. A pseudo-package in colcon's index puts it
        on CMAKE_PREFIX_PATH and PKG_CONFIG_PATH when the prefix's setup script is
        sourced. Not on DYLD_LIBRARY_PATH: everything in the prefix finds these
        libraries through rpaths, overlays get rpaths to them (the ament hook above),
        and dyld looks a library up there by file name, whatever path a program links
        it by, so OpenSSL's libssl.3.dylib (say) would replace Homebrew's in every
        program started from that shell (Homebrew's Python: `import ssl` fails). With on_path
        its bin/ goes on PATH too (programs other packages run, like Graphviz's dot);
        not by default, so e.g. OpenSSL's and Qt's tools do not shadow the user's.
        """
        prefix = os.path.realpath(prefix)
        self.deps.append(name)
        target = os.path.join(self.out, "opt", name)
        self.path_map.append((prefix, target))
        log(f"adding {name} from {prefix}")
        shutil.copytree(prefix, target, symlinks=True,
                        ignore=shutil.ignore_patterns("doc", "man", "__pycache__"))
        for path in macho.walk_machos(target):
            self.origin[path] = prefix + path[len(target):]
        lines = [f"prepend-non-duplicate;CMAKE_PREFIX_PATH;opt/{name}"]
        for sub in ("lib", "share"):
            if os.path.isdir(os.path.join(target, sub, "pkgconfig")):
                lines.append(f"prepend-non-duplicate;PKG_CONFIG_PATH;opt/{name}/{sub}/pkgconfig")
        if on_path:
            lines.append(f"prepend-non-duplicate;PATH;opt/{name}/bin")
        # Environment a library needs at run time (GDAL_DATA, PROJ_DATA): share/macos_dep.dsv of the prefix, one
        # `<operation>;<variable>;<path relative to the prefix>` per line (deps/<name>/build.sh writes it). The
        # colcon hook names it relative to the install prefix, so it holds wherever that is unpacked.
        dsv = os.path.join(target, "share", "macos_dep.dsv")
        if os.path.isfile(dsv):
            with open(dsv) as f:
                for line in f.read().splitlines():
                    if line.strip():
                        op, var, rel = line.split(";", 2)
                        lines.append(f"{op};{var};opt/{name}/{rel}")
            os.remove(dsv)
        pkg = f"{name}_macos_dep"
        os.makedirs(os.path.join(self.out, "share", pkg), exist_ok=True)
        with open(os.path.join(self.out, "share", pkg, "package.dsv"), "w") as f:
            f.write("\n".join(lines) + "\n")
        index = os.path.join(self.out, "share", "colcon-core", "packages")
        os.makedirs(index, exist_ok=True)
        open(os.path.join(index, pkg), "w").close()   # no dependencies

    def select_deps(self, deps, run_names):
        """Of the third-party prefixes `deps` ({name: prefix}), those the staged files need:
        one a package lists as a dependency under a key of tools/rosdep-keys/<name>.txt (headers and
        CMake files, which no Mach-O file shows), or a library a staged Mach-O file links, and the
        prefixes those link in turn. For a variant that is a part of the whole (--variant)."""
        prefixes = {n: os.path.realpath(p) for n, p in deps.items()}
        libnames = {}
        for name, prefix in prefixes.items():
            names = set()
            for sub in ("lib", "lib64"):
                d = os.path.join(prefix, sub)
                if os.path.isdir(d):
                    names |= set(os.listdir(d))
            libnames[name] = names
        need = set()
        for name in deps:
            keys = os.path.join(ROOT, "tools", "rosdep-keys", name + ".txt")
            if os.path.isfile(keys) and run_names & set(rosdep_yaml.read_lines(keys)):
                need.add(name)

        def linked(root):
            found = set()
            for path in macho.walk_machos(root):
                for load in macho.read(path).deps:
                    if macho.is_system(load):
                        continue
                    leaf = load.split(".framework/")[0] + ".framework" if ".framework/" in load else os.path.basename(load)
                    leaf = os.path.basename(leaf)
                    for name, prefix in prefixes.items():
                        if load.startswith(prefix + "/") or (not load.startswith("/") and leaf in libnames[name]):
                            found.add(name)
            return found
        need |= linked(self.out)
        todo = list(need)
        while todo:
            for name in linked(prefixes[todo.pop()]) - need:
                need.add(name)
                todo.append(name)
        return need

    def add_qt_plugins(self, qt_prefix):
        for sub in QT_PLUGIN_DIRS:
            src = os.path.join(qt_prefix, "plugins", sub)
            if not os.path.isdir(src):
                continue
            target = os.path.join(self.out, QT_PLUGINS, sub)
            shutil.copytree(src, target, symlinks=True)
            for path in macho.walk_machos(target):
                self.origin[path] = src + path[len(target):]
        log(f"added Qt plugins from {qt_prefix}/plugins")

    # -- licences -----------------------------------------------------------

    @staticmethod
    def read_info(directory):
        """{'version': ..., 'license': ...} from <directory>/INFO, or {}."""
        info = {}
        try:
            with open(os.path.join(directory, "INFO"), encoding="utf-8") as f:
                for line in f:
                    key, _, value = line.partition(":")
                    if value:
                        info[key.strip()] = value.strip()
        except OSError:
            pass
        return info

    def license_dirs(self, name, python_package):
        """The directories holding a library's texts: opt/<name>/share/licenses/* or share/licenses/<name>."""
        if python_package:
            return [os.path.join(self.out, "share", "licenses", name)]
        if name in self.merged:   # files added to another prefix (an add-on's Qt Quick in opt/qt5): only its own texts
            return [os.path.join(self.out, self.merged[name], "share", "licenses", name)]
        base = os.path.join(self.out, "opt", name, "share", "licenses")
        return [os.path.join(base, d) for d in sorted(os.listdir(base))] if os.path.isdir(base) else []

    def check_licenses(self, python_licenses, addon=None, opt_names=None):
        """Fail for a shipped library without licence texts or INFO; write THIRD_PARTY_LICENSES.md.
        For an add-on: only the opt/ directories it adds (opt_names), into THIRD_PARTY_LICENSES-<addon>.md."""
        rows = []   # (name, version, licence, directory relative to the prefix, number of files)
        notes = []  # (name, text of <licence directory>/NOTE)
        libs = [(n, False) for n in sorted(self.deps)] + [(n, True) for n in python_licenses]
        for name, python_package in libs:
            dirs = [d for d in self.license_dirs(name, python_package) if os.path.isdir(d)]
            texts = [f for d in dirs for f in os.listdir(d) if f not in ("INFO", "NOTE")]
            for d in dirs:
                if os.path.isfile(os.path.join(d, "NOTE")):
                    with open(os.path.join(d, "NOTE"), encoding="utf-8") as fh:
                        notes.append((name, " ".join(fh.read().split())))
            where = (f"share/licenses/{name}" if python_package
                     else f"{self.merged[name]}/share/licenses/{name}" if name in self.merged
                     else f"opt/{name}/share/licenses")
            if not texts:
                self.errors.append(f"no licence texts ({where}/) for {name}")
                continue
            info = next((i for i in (self.read_info(d) for d in dirs) if i), {})
            if not info.get("license"):
                self.errors.append(f"{where}/INFO for {name} lacks 'license:' (deps/licenses.sh: license_info)")
                continue
            rows.append((name, info.get("version", "unknown"), info["license"], where + "/", len(texts)))
        # The ROS vendor packages (ament_vendor) install the library they build into opt/<pkg>.
        vendors = []
        opt = os.path.join(self.out, "opt")
        for name in sorted(os.listdir(opt)) if os.path.isdir(opt) else []:
            if opt_names is not None and name not in opt_names:
                continue
            if name in self.deps or name == "bundled" or not os.path.isdir(os.path.join(opt, name)):
                continue
            found = []
            for d, subdirs, files in os.walk(os.path.join(opt, name)):
                subdirs[:] = [s for s in subdirs if s not in ("include", "lib", "bin")]
                in_licenses = os.sep + os.path.join("share", "licenses") in d
                found += [os.path.relpath(os.path.join(d, f), self.out) for f in sorted(files)
                          if in_licenses or re.match(r"(?i)(licen[cs]e|copying|notice|copyright)", f)]
            vendors.append((name, found))
        if addon:
            write_third_party(self.out, f"the {addon} add-on", rows, vendors,
                              filename=f"THIRD_PARTY_LICENSES-{addon}.md", addon=addon, notes=notes)
        else:
            write_third_party(self.out, os.path.basename(self.out), rows, vendors)
        none = [n for n, found in vendors if not found]
        log(f"licence texts: {len(rows)} libraries, {len(vendors) - len(none)} of {len(vendors)} vendor"
            " packages ship their own" + (f"; none for {', '.join(none)}" if none else ""))

    # -- dependency resolution ---------------------------------------------

    def expand(self, name, binary):
        """Candidates for a load name as dyld would see it from `binary`'s origin."""
        origin_dir = os.path.dirname(self.origin.get(binary, binary))
        if name.startswith("@loader_path/") or name.startswith("@executable_path/"):
            return [os.path.normpath(os.path.join(origin_dir, name.split("/", 1)[1]))]
        if name.startswith("@rpath/"):
            rest = name[len("@rpath/"):]
            out = []
            for rp in self.binaries[binary].rpaths:
                if rp.startswith("@loader_path") or rp.startswith("@executable_path"):
                    rp = os.path.join(origin_dir, rp.split("/", 1)[1] if "/" in rp else "")
                out.append(os.path.normpath(os.path.join(rp, rest)))
            return out
        return [name]

    def to_out(self, path):
        """Map a file under the source install or an origin to its copy in out/."""
        real = os.path.realpath(path) if os.path.exists(path) else path
        for candidate in (path, real):
            if candidate.startswith(self.out + "/"):
                return candidate
            if candidate.startswith(self.src + "/"):
                return self.out + candidate[len(self.src):]
        # Origins of staged files (PySide2, Qt plugins, already bundled libraries).
        for out_path, orig in self.origin.items():
            if orig in (path, real):
                return out_path
        return None

    def bundle(self, path):
        """Copy a library from outside the prefix in; return its out/ path."""
        if any(f in path for f in FORBIDDEN):
            raise RuntimeError(f"refusing to bundle a Python runtime: {path}")
        if self.strict:
            raise RuntimeError(f"a file of the variant needs {path}, which is not in the prefix: "
                               "left out of the variant (a third-party prefix, or a package outside its closure)")
        fw = framework_root(path)
        if fw:
            root, rel = fw
            dest_root = os.path.join(self.out, BUNDLED_FRAMEWORKS, os.path.basename(root))
            if not os.path.exists(dest_root):
                log(f"bundling framework {root}")
                shutil.copytree(os.path.realpath(root), dest_root, symlinks=True,
                                ignore=shutil.ignore_patterns("Headers", "*.prl", "*_debug*"))
                for p in macho.walk_machos(dest_root):
                    self.origin[p] = os.path.realpath(root) + p[len(dest_root):]
                    self.queue.append(p)
            return os.path.join(self.out, BUNDLED_FRAMEWORKS, rel)
        dest = os.path.join(self.out, BUNDLED_LIB, os.path.basename(path))
        if not os.path.exists(dest):
            log(f"bundling {path}")
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            shutil.copy2(os.path.realpath(path), dest)
            os.chmod(dest, 0o755)
            self.origin[dest] = path
            self.queue.append(dest)
        return dest

    def resolve(self, name, binary):
        for candidate in self.expand(name, binary):
            if not os.path.exists(candidate):
                continue
            mapped = self.to_out(candidate)
            if mapped and os.path.exists(mapped):
                # Keep the name the binary asked for (often a versioned symlink).
                return mapped
            if not candidate.startswith(self.out):
                return self.bundle(candidate)
        # Not found through the binary's own rpaths: look in the prefix by name.
        # colcon installs carry no rpath to the dependency prefixes they linked
        # against, so @rpath/QtCore.framework/... is found by its full rpath-relative
        # path (frameworks) or its basename (plain libraries).
        names = [os.path.basename(name)]
        if name.startswith("@rpath/") and ".framework/" in name:
            names.insert(0, name[len("@rpath/"):])
        for d in [os.path.dirname(binary)] + self.lib_dirs():
            for n in names:
                p = os.path.join(d, n)
                if os.path.exists(p):
                    return p
        return None

    def lib_dirs(self):
        dirs = [os.path.join(self.out, "lib"), os.path.join(self.out, BUNDLED_LIB)]
        # libpyside2/libshiboken2 live in their Python packages; PySide2 modules and
        # the qt_gui_cpp binding must all load that one copy.
        site = os.path.join(self.out, "lib", "python%d.%d" % sys.version_info[:2], "site-packages")
        dirs += [os.path.join(site, "PySide2"), os.path.join(site, "shiboken2")]
        opt = os.path.join(self.out, "opt")
        if os.path.isdir(opt):
            for name in sorted(os.listdir(opt)):
                for sub in ("lib", "lib64"):
                    d = os.path.join(opt, name, sub)
                    if os.path.isdir(d):
                        dirs.append(d)
        return dirs

    # -- rewriting ----------------------------------------------------------

    def ref_for(self, target):
        """(@rpath load name, directory the rpath must reach) for an out/ file."""
        bundled_fw = os.path.join(self.out, BUNDLED_FRAMEWORKS) + "/"
        if target.startswith(bundled_fw):
            return "@rpath/" + target[len(bundled_fw):], bundled_fw.rstrip("/")
        fw = framework_root(target)
        if fw:
            root, rel = fw
            return "@rpath/" + rel, os.path.dirname(root)
        return "@rpath/" + self.leaf_name(target), os.path.dirname(target)

    def leaf_name(self, path):
        """The one name a plain library is known by: its own install name's leaf (libfoo.8.dylib, a
        symlink to libfoo.8.16.0.dylib) when that names this file, else the file name. The library's
        id and every reference to it must agree: dyld in a protected process (/usr/bin/ruby running
        Gazebo's `gz`) refuses a library whose install name's leaf differs from the requested one."""
        real = os.path.realpath(path)
        info = self.binaries.get(path) or self.binaries.get(real)
        if info is not None and info.install_id is not None:
            leaf = os.path.basename(info.install_id)
            same = os.path.join(os.path.dirname(path), leaf)
            if os.path.exists(same) and os.path.realpath(same) == real:
                return leaf
        return os.path.basename(path)

    def process(self, binary):
        info = self.binaries[binary]
        changes, rpath_dirs = [], []
        for dep in info.deps:
            if macho.is_system(dep):
                continue
            target = self.resolve(dep, binary)
            if target is None:
                self.errors.append(f"{binary[len(self.out) + 1:]}: cannot resolve {dep}")
                continue
            if os.path.realpath(target) == os.path.realpath(binary):
                continue
            ref, directory = self.ref_for(target)
            if ref != dep:
                changes += ["-change", dep, ref]
            if directory not in rpath_dirs:
                rpath_dirs.append(directory)
        here = os.path.dirname(binary)
        wanted = []
        for d in rpath_dirs:
            rel = os.path.relpath(d, here)
            wanted.append("@loader_path" if rel == "." else "@loader_path/" + rel)
        args = list(changes)
        if info.install_id is not None:
            new_id = self.ref_for(binary)[0]
            if new_id != info.install_id:
                args += ["-id", new_id]
        for rp in info.rpaths:
            if rp not in wanted:
                args += ["-delete_rpath", rp]
        for rp in wanted:
            if rp not in info.rpaths:
                args += ["-add_rpath", rp]
        if args:
            mode = os.stat(binary).st_mode
            if not mode & 0o200:
                os.chmod(binary, mode | 0o200)   # Homebrew installs files read-only
            r = subprocess.run(["install_name_tool", *args, binary], capture_output=True, text=True)
            if r.returncode != 0:
                self.errors.append(f"install_name_tool {binary}: {r.stderr.strip()}")
            self.changed.add(binary)

    def relocate(self):
        self.queue = list(macho.walk_machos(self.out))
        self.binaries = {}
        done = set()
        while self.queue:
            batch = [p for p in dict.fromkeys(self.queue) if p not in done]
            self.queue = []
            with ThreadPoolExecutor(8) as pool:
                for info in pool.map(macho.read, batch):
                    self.binaries[info.path] = info
            for path in batch:
                done.add(path)
                try:
                    self.process(path)
                except RuntimeError as e:
                    self.errors.append(str(e))
        log(f"relocated {len(done)} Mach-O files, changed {len(self.changed)}")

    def sign(self):
        files = sorted(self.changed)
        for i in range(0, len(files), 200):
            r = subprocess.run(["codesign", "--force", "--sign", "-", *files[i:i + 200]],
                               capture_output=True, text=True)
            if r.returncode != 0:
                self.errors.append("codesign: " + r.stderr.strip()[:2000])
        log(f"signed {len(files)} files")

    def add_overlay_rpath_hook(self):
        """Make workspaces built on this prefix find their libraries without DYLD_*.

        macOS strips DYLD_* from processes started through SIP-protected binaries
        such as /usr/bin/env, which the ros2 CLI and Python entry points go
        through, so an overlay cannot rely on DYLD_LIBRARY_PATH the way a Linux
        workspace relies on LD_LIBRARY_PATH. Every ament_cmake package loads
        ament_cmake_core's extras, so one added there gives the overlay's
        installed binaries rpaths to its own lib directory and to every directory
        they linked against (this prefix, opt/*, other workspaces).
        """
        cmake_dir = os.path.join(self.out, "share", "ament_cmake_core", "cmake")
        name = "ament_cmake_macos_rpath-extras.cmake"
        with open(os.path.join(cmake_dir, name), "w") as f:
            f.write(OVERLAY_RPATH_HOOK)
        config = os.path.join(cmake_dir, "ament_cmake_coreConfig.cmake")
        text = open(config).read()
        marker = 'set(_extras "ament_cmake_core-extras.cmake;'
        if name not in text:
            if marker not in text:
                raise RuntimeError(f"unexpected {config}: cannot register {name}")
            text = text.replace(marker, marker + name + ";", 1)
            with open(config, "w") as f:
                f.write(text)
        log(f"registered overlay rpath hook {name}")

    def fix_setup_python(self, build_python):
        """colcon's setup scripts: no build Python, and its path quoted."""
        count = 0
        for name in os.listdir(self.out):
            path = os.path.join(self.out, name)
            if not (name.startswith(("setup.", "local_setup.")) and os.path.isfile(path)):
                continue
            with open(path) as f:
                text = f.read()
            new = text.replace(f'"{build_python}"', '""').replace(f"'{build_python}'", "''")
            # colcon runs the interpreter unquoted, so bash and sh split a path with a space (a
            # venv inside "~/ROS 2/jazzy"); zsh does not split, the quotes are harmless there.
            new = new.replace('$($_colcon_python_executable ', '$("$_colcon_python_executable" ')
            if new != text:
                with open(path, "w") as f:
                    f.write(new)
                count += 1
        log(f"cleared the build Python from {count} setup scripts")

    def drop_vendor_library_paths(self, only=None):
        """ament's *_vendor packages put opt/<vendor>/lib on DYLD_LIBRARY_PATH: environment/
        vendor_package.{dsv,sh} (Jazzy and later) or environment/<pkg>_library_path.{dsv,sh}
        (Humble's yaml_cpp_vendor, rviz_ogre_vendor, rviz_assimp_vendor). Here every vendored
        library is found through rpaths, and dyld looks a library up on DYLD_LIBRARY_PATH by file
        name, whatever path a program links it by: libzstd, liblz4, libsqlite3 or libfreetype from
        the prefix would replace Homebrew's in every program started from a shell that sourced it.
        Only entries under opt/ go (a package's own lib/ entry stays); PATH entries stay.
        only: the prefix-relative files that may be changed (an add-on's own; the core's stay)."""
        count = 0
        share = os.path.join(self.out, "share")
        # Jazzy and later write prepend-non-duplicate-if-exists, Humble prepend-non-duplicate.
        dsv_line = re.compile(r"^prepend-non-duplicate(?:-if-exists)?;DYLD_LIBRARY_PATH;opt/[^\n]*\n?", re.M)
        # Jazzy: `if [ -d "<dir>" ]; then` / the prepend / `fi`; the whole block goes.
        sh_block = re.compile(r'\nif \[ -d "[^"]*/opt/[^"]*" \]; then\n  ament_prepend_unique_value DYLD_LIBRARY_PATH [^\n]*\nfi\n')
        # Humble: the prepend inside an if/else on uname; it becomes a no-op so the if stays valid.
        sh_line = re.compile(r'^(\s*)ament_prepend_unique_value DYLD_LIBRARY_PATH "[^"]*/opt/[^"]*"[ \t]*$', re.M)
        for pkg in sorted(os.listdir(share)):
            env = os.path.join(share, pkg, "environment")
            if not os.path.isdir(env):
                continue
            for name in sorted(os.listdir(env)):
                ext = name.rsplit(".", 1)[-1]
                path = os.path.join(env, name)
                rel = os.path.relpath(path, self.out)
                if ext not in ("dsv", "sh") or not os.path.isfile(path) or (only is not None and rel not in only):
                    continue
                with open(path) as f:
                    text = f.read()
                if ext == "dsv":
                    new = dsv_line.sub("", text)
                else:
                    new = sh_line.sub(r"\1:  # DYLD_LIBRARY_PATH entry taken out (tools/package.py)", sh_block.sub("\n", text))
                if re.search(r"DYLD_LIBRARY_PATH[;\s\"]+(?:\$AMENT_CURRENT_PREFIX/)?opt/", new):
                    self.errors.append(f"{rel}: DYLD_LIBRARY_PATH to opt/ left")
                if new != text:
                    with open(path, "w") as f:
                        f.write(new)
                    count += 1
        log(f"took DYLD_LIBRARY_PATH out of {count} vendor environment hooks")

    def fix_build_paths(self):
        """Make CMake and pkg-config files independent of where the build ran.

        CMake files get the install prefix as ${CMAKE_CURRENT_LIST_DIR}/<relative>.
        A .pc file gets prefix=${pcfiledir}/<relative> and ${prefix} wherever its
        old prefix value appeared (some point into the build tree, e.g. the
        vendored google benchmark). Both lose the paths into the SDK they were built with
        (drop_sdk_paths); tools/check_relocatable.py fails if one is left.
        """
        count = 0
        for dirpath, _, names in os.walk(self.out):
            for name in names:
                if not name.endswith((".cmake", ".pc")):
                    continue
                path = os.path.join(dirpath, name)
                if os.path.islink(path):
                    continue
                try:
                    with open(path, encoding="utf-8") as f:
                        text = f.read()
                except UnicodeDecodeError:
                    continue
                new = text
                if name.endswith(".pc"):
                    old_prefix = next((ln.split("=", 1)[1].strip() for ln in text.splitlines()
                                       if ln.startswith("prefix=")), "")
                    if old_prefix.startswith("/"):
                        root = os.path.dirname(os.path.dirname(dirpath))   # <root>/lib/pkgconfig
                        new = new.replace("prefix=" + old_prefix, "prefix=${pcfiledir}/"
                                          + os.path.relpath(root, dirpath), 1)
                        new = new.replace(old_prefix, "${prefix}")
                    var = "${pcfiledir}/"
                else:
                    var = "${CMAKE_CURRENT_LIST_DIR}/"
                # Longest first: a dependency prefix may lie under the source tree.
                for src, dst in sorted(self.path_map, key=lambda m: -len(m[0])):
                    new = new.replace(src, var + os.path.relpath(dst, dirpath))
                new = drop_sdk_paths(new, pc=name.endswith(".pc"))
                if new != text:
                    with open(path, "w", encoding="utf-8") as f:
                        f.write(new)
                    count += 1
        log(f"made {count} CMake/pkg-config files relative to their location")

    def fix_shebangs(self):
        count = 0
        for dirpath, _, names in os.walk(self.out):
            for name in names:
                path = os.path.join(dirpath, name)
                if os.path.islink(path) or not os.path.isfile(path):
                    continue
                with open(path, "rb") as f:
                    first = f.readline(512)
                if not first.startswith(b"#!") or b"python" not in first:
                    continue
                if first.strip() in (b"#!/usr/bin/env python3", b"#!/usr/bin/python3"):
                    continue
                with open(path, "rb") as f:
                    data = f.read()
                with open(path, "wb") as f:
                    f.write(b"#!/usr/bin/env python3\n" + data[len(first):])
                count += 1
        log(f"rewrote {count} Python shebangs")


def ship_requirements(out, requirements, dev_tools):
    """The requirement files the archive needs, inside it, so an installer needs no checkout."""
    dest = os.path.join(out, "share", "ros2_macos")
    os.makedirs(dest, exist_ok=True)
    shutil.copy(requirements, os.path.join(dest, "requirements-runtime.txt"))
    shutil.copy(dev_tools, os.path.join(dest, "requirements-dev-tools.txt"))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("install")
    ap.add_argument("out")
    ap.add_argument("--python-site", help="site-packages holding PySide2 and shiboken2")
    ap.add_argument("--qt-prefix", help="Qt 5 prefix whose plugins to bundle")
    ap.add_argument("--build-python", help="interpreter the workspace was built with")
    ap.add_argument("--dep", action="append", default=[], metavar="NAME=PREFIX",
                    help="third-party prefix to ship as opt/NAME (repeatable)")
    ap.add_argument("--licenses", action="append", default=[], metavar="NAME=DIR",
                    help="licence texts (DIR, with an INFO file) to ship as share/licenses/NAME (repeatable);"
                         " the PySide2 packages need pyside2=...")
    ap.add_argument("--path-dep", action="append", default=[], metavar="NAME=PREFIX",
                    help="like --dep, and opt/NAME/bin goes on PATH (repeatable)")
    ap.add_argument("--variant", choices=["ros-base"],
                    help="ship only the packages of this variant (the closure of ros2/variants' ros_base, tools/rosbase.py)"
                         " and of the --dep/--path-dep prefixes they need; needs --build-dir and --variants-dir")
    ap.add_argument("--build-dir", help="ws/build: the install records of each package (--variant)")
    ap.add_argument("--variants-dir", help="variants/: ros_core and ros_base package.xml (--variant)")
    ap.add_argument("--distro", help="name of the rosdep rules file (<distro>.yaml)")
    ap.add_argument("--requirements", help="this archive's Python requirements, shipped as share/ros2_macos/requirements-runtime.txt")
    ap.add_argument("--dev-tools", help="requirements-dev-tools.txt, shipped as share/ros2_macos/requirements-dev-tools.txt")
    a = ap.parse_args()
    keep, run_names, metas = None, set(), ["ros_core", "ros_base"]
    if a.variant:
        if not (a.build_dir and a.variants_dir):
            ap.error("--variant needs --build-dir and --variants-dir")
        if a.python_site or a.licenses or a.qt_prefix:
            ap.error("--variant ships no PySide2, Qt or Python licences")
        keep, pkgs, _, no_records, missing = rosbase.select(a.install, a.build_dir, a.variants_dir)
        log(f"{a.variant}: {len(pkgs)} packages, {len(keep)} files")
        run_names = rosbase.run_dependency_names(a.install, pkgs)
        if no_records or missing:
            log("\n".join(["problems:"]
                          + [f"  no install records (install_manifest.txt, install.log) for {n}" for n in no_records]
                          + [f"  the variant lists {n}, which the build lacks" for n in missing]))
            sys.exit(1)
    p = Packager(a.install, a.out, a.python_site, keep, strict=bool(a.variant))
    p.stage()
    if not a.variant:
        p.add_pyside2()
    all_deps = {}
    for spec in a.dep + a.path_dep:
        name, _, prefix = spec.partition("=")
        all_deps[name] = prefix
    chosen = p.select_deps(all_deps, run_names) if a.variant else set(all_deps)
    if a.variant:
        log(f"third-party prefixes needed: {', '.join(sorted(chosen)) or 'none'}; left out: "
            + (", ".join(sorted(set(all_deps) - chosen)) or "none"))
    for spec in a.dep:
        name, _, prefix = spec.partition("=")
        if name in chosen:
            p.add_dep(name, prefix)
    for spec in a.path_dep:
        name, _, prefix = spec.partition("=")
        if name in chosen:
            p.add_dep(name, prefix, on_path=True)
    for spec in a.licenses:
        name, _, src = spec.partition("=")
        p.add_licenses(name, src)
    if a.qt_prefix:
        p.add_qt_plugins(a.qt_prefix)
    p.relocate()
    p.sign()
    p.fix_shebangs()
    p.fix_build_paths()
    p.drop_vendor_library_paths()
    p.add_overlay_rpath_hook()
    # The PySide2 packages are shipped from --python-site: their texts must come with them.
    p.check_licenses(["pyside2"] if a.python_site else [])
    if a.build_python:
        p.fix_setup_python(a.build_python)
    if a.requirements and a.dev_tools:
        ship_requirements(p.out, a.requirements, a.dev_tools)
        if a.distro:
            rosdep_yaml.write(p.out, a.distro, a.requirements, metas)
    if p.errors:
        log(f"\n{len(p.errors)} problem(s):")
        for e in p.errors[:200]:
            log("  " + e)
        sys.exit(1)


if __name__ == "__main__":
    main()
