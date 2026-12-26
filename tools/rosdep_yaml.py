#!/usr/bin/env python3
"""The rosdep rules of a prefix: what it provides, so `rosdep install` installs nothing for it.

    tools/rosdep_yaml.py write <prefix> <distro> --requirements FILE [--meta NAME ...]
    tools/rosdep_yaml.py check <prefix>      # every key is a key of rosdistro's base.yaml/python.yaml/osx-homebrew.yaml
    (an add-on's file, share/ros2_macos/rosdep/addons/<name>.yaml, is written by tools/package_addon.py: write_addon below)

write: share/ros2_macos/rosdep/<distro>.yaml, and the sources.list template next to it.
  - every ROS package of the prefix (share/colcon-core/packages), and the metapackages given
    with --meta, as `<name>: {osx: []}`: nothing to install. Without this rosdep stops at the
    first ROS package a workspace depends on ("no rosdep rule for 'rclcpp'" on macOS);
  - the system keys of every third-party prefix the archive has in opt/<dep>: the lines of
    tools/rosdep-keys/<dep>.txt (the key names of rosdistro's rosdep/base.yaml for that library);
  - the keys of the libraries the *_vendor packages in the archive install (tools/rosdep-vendor-keys.txt);
  - the Python keys of the packages in the archive's requirements file (--requirements), by
    tools/rosdep-python-keys.txt (pip name -> key names of rosdep/python.yaml and base.yaml).
It differs per archive: the ros-base archive has no OpenCV, Qt or matplotlib, so no such key.

An add-on archive has a yaml of its own, share/ros2_macos/rosdep/addons/<name>.yaml (in its manifest, so `ros2-macos-addon remove`
deletes it): the ROS packages it adds, the keys of tools/rosdep-keys/addons/<name>/<dep>.txt for each third-party library it ships (only
what a user's build can use: headers, the library, CMake or pkg-config files), the vendor keys and the Python keys of its requirements.
ros2-macos-rosdep-init puts one source line for each such file after the prefix's own yaml.

sources.list is the template of the file ros2-macos-rosdep-init writes into
~/.ros/rosdep/sources.list.d: this yaml first (rosdep takes the first source that has a key),
then the default rosdistro sources. @PREFIX@ is replaced by the prefix's location there.
"""
import argparse
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_SOURCES = """\
# Template, written by tools/rosdep_yaml.py. ros2-macos-rosdep-init copies it to
# ~/.ros/rosdep/sources.list.d/10-ros2-macos.list, with the prefix's location in the first source.
# What the prefix provides first: rosdep uses the first source that has a key.
yaml file://@PREFIX@/share/ros2_macos/rosdep/{distro}.yaml

# The default rosdistro sources (what `rosdep init` installs), after it.
# os-specific listings first
yaml https://raw.githubusercontent.com/ros/rosdistro/master/rosdep/osx-homebrew.yaml osx

# generic
yaml https://raw.githubusercontent.com/ros/rosdistro/master/rosdep/base.yaml
yaml https://raw.githubusercontent.com/ros/rosdistro/master/rosdep/python.yaml
yaml https://raw.githubusercontent.com/ros/rosdistro/master/rosdep/ruby.yaml
"""


def read_lines(path):
    with open(path, encoding="utf-8") as f:
        return [ln.split("#", 1)[0].strip() for ln in f if ln.split("#", 1)[0].strip()]


def requirement_names(text):
    names = []
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line or line.startswith("-"):
            continue
        m = re.match(r"[A-Za-z0-9][A-Za-z0-9._-]*", line)
        if m:
            names.append(re.sub(r"[-_.]+", "-", m.group(0)).lower())
    return names


def python_table():
    table = {}
    for line in read_lines(os.path.join(ROOT, "tools", "rosdep-python-keys.txt")):
        name, _, keys = line.partition(":")
        table[re.sub(r"[-_.]+", "-", name.strip()).lower()] = keys.split()
    return table


def provided_keys(prefix, requirements_text):
    """(ROS package names, system keys, python keys) the prefix provides."""
    index = os.path.join(prefix, "share", "colcon-core", "packages")
    ros = sorted(n for n in os.listdir(index) if not n.endswith("_macos_dep"))
    system, pythons = {}, {}
    opt = os.path.join(prefix, "opt")
    # A library shipped as opt/<dep>, or a Python package with licence texts in share/licenses/<dep> (PySide2).
    for keys in sorted(os.listdir(os.path.join(ROOT, "tools", "rosdep-keys"))):
        if not keys.endswith(".txt"):   # addons/: the add-ons' own, see write_addon
            continue
        dep = keys[:-len(".txt")]
        if os.path.isdir(os.path.join(opt, dep)) or os.path.isdir(os.path.join(prefix, "share", "licenses", dep)):
            for k in read_lines(os.path.join(ROOT, "tools", "rosdep-keys", keys)):
                system[k] = dep
    # Libraries the workspace's *_vendor packages install (and put on CMAKE_PREFIX_PATH).
    for line in read_lines(os.path.join(ROOT, "tools", "rosdep-vendor-keys.txt")):
        package, _, keys = line.partition(":")
        if package.strip() in ros:
            for k in keys.split():
                system[k] = package.strip()
    table = python_table()
    for name in requirement_names(requirements_text):
        if name not in table:
            raise SystemExit(f"tools/rosdep-python-keys.txt has no line for the requirement {name}"
                             " (give its rosdep key names, or none after the colon)")
        for k in table[name]:
            pythons[k] = name
    return ros, system, pythons


def write(prefix, distro, requirements_path, metas):
    with open(requirements_path, encoding="utf-8") as f:
        text = f.read()
    ros, system, pythons = provided_keys(prefix, text)
    out_dir = os.path.join(prefix, "share", "ros2_macos", "rosdep")
    os.makedirs(out_dir, exist_ok=True)
    lines = [f"# What this ros2-macos prefix provides ({os.path.basename(prefix)}): nothing to install for any key below.",
             "# Generated by tools/rosdep_yaml.py; see ros2-macos-rosdep-init.", ""]
    groups = (("ROS packages", sorted(set(ros) | set(metas))),
              ("system libraries and tools (opt/)", sorted(system)),
              ("Python packages (share/ros2_macos/requirements-runtime.txt)", sorted(pythons)))
    for title, keys in groups:
        lines.append(f"# {title}")
        for k in keys:
            lines.append(f"{k}:\n  osx: []")
        lines.append("")
    with open(os.path.join(out_dir, f"{distro}.yaml"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    with open(os.path.join(out_dir, "sources.list"), "w", encoding="utf-8") as f:
        f.write(DEFAULT_SOURCES.format(distro=distro))
    print(f"rosdep rules: {len(set(ros) | set(metas))} ROS packages, {len(system)} system keys, {len(pythons)} Python keys")
    return sorted(set(ros) | set(metas)), sorted(system), sorted(pythons)


def vendor_keys():
    table = {}
    for line in read_lines(os.path.join(ROOT, "tools", "rosdep-vendor-keys.txt")):
        package, _, keys = line.partition(":")
        table[package.strip()] = keys.split()
    return table


# Third-party files an add-on merges into a prefix of the core (no opt/<dep> of its own): what must be there for its keys to hold.
MERGED_CHECKS = {
    "qtquick": ["opt/qt5/lib/cmake/Qt5Quick/Qt5QuickConfig.cmake", "opt/qt5/qml/QtQuick.2/qmldir", "opt/qt5/qml/QtQuick/Controls.2/qmldir"],
    "qtcharts": ["opt/qt5/lib/cmake/Qt5Charts/Qt5ChartsConfig.cmake", "opt/qt5/qml/QtCharts/qmldir"],
}


def headers_of(path):
    """The opt/ prefix whose headers a library of an add-on uses, when its key file says so with a line
    `# headers-from: <opt name>` (Boost's compiled libraries the core lacks: the headers are the core's)."""
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("# headers-from:"):
                return line.split(":", 1)[1].strip()
    return None


def usable_dep(prefix, dep, headers_from=None):
    """Why a library prefix cannot satisfy a package that depends on it (None when it can): a key is listed only when a user's
    build finds headers and a shared library (or, header-only, CMake or pkg-config files) in opt/<dep>
    (headers: those of opt/<headers_from>, when the key file says so)."""
    root = os.path.join(prefix, "opt", dep)

    def files(sub, suffix=None):
        out = []
        for dirpath, _, names in os.walk(os.path.join(root, sub)):
            out += [os.path.join(dirpath, n) for n in names if suffix is None or n.endswith(suffix)]
        return out
    if headers_from:
        if not os.path.isdir(os.path.join(prefix, "opt", headers_from, "include")):
            return f"no headers in opt/{headers_from}/include, which the key file names"
    elif not files("include"):
        return "no headers (include/)"
    configs = [f for f in files("lib") + files("share") if f.endswith(("onfig.cmake", "-config.cmake", "Targets.cmake", ".pc"))]
    libs = [f for f in files("lib") if f.endswith(".dylib") or f.endswith(".a")]
    shared = [f for f in libs if f.endswith(".dylib")]
    if libs and not shared:
        return "static libraries only"
    if not libs and not configs:
        return "headers only and no CMake or pkg-config file"
    return None


def write_addon(prefix, name, requirements_path, new_files, core_opt):
    """share/ros2_macos/rosdep/addons/<name>.yaml of an add-on, from the files it adds (new_files, relative to the prefix).
    Fails when a library with a key file is not usable by a user's build, or a key is unknown to rosdistro's tables
    (`check` does the second one on the finished prefix too)."""
    ros = sorted({f.rsplit("/", 1)[1] for f in new_files if f.startswith("share/colcon-core/packages/") and not f.endswith("_macos_dep")})
    added_opt = {f.split("/")[1] for f in new_files if f.startswith("opt/") and f.count("/") > 1} - set(core_opt)
    merged = {f.split("/")[4] for f in new_files if f.startswith("opt/") and "/share/licenses/" in f and f.count("/") >= 5} - added_opt
    keydir = os.path.join(ROOT, "tools", "rosdep-keys", "addons", name)
    system, errors, skipped = {}, [], []
    for name_txt in sorted(os.listdir(keydir)) if os.path.isdir(keydir) else []:
        if not name_txt.endswith(".txt"):
            continue
        dep = name_txt[:-len(".txt")]
        if dep not in added_opt and dep not in merged:
            skipped.append(dep)   # a key file for a library this build of the add-on does not ship
            continue
        if dep in merged:
            missing = [f for f in MERGED_CHECKS.get(dep, []) if not os.path.exists(os.path.join(prefix, f))]
            problem = f"missing {', '.join(missing)}" if missing or dep not in MERGED_CHECKS else None
        else:
            problem = usable_dep(prefix, dep, headers_of(os.path.join(keydir, name_txt)))
        if problem:
            errors.append(f"rosdep keys of {dep} ({name_txt}): {problem}; a package using the key would not build")
            continue
        for k in read_lines(os.path.join(keydir, name_txt)):
            system[k] = dep
    vendors = vendor_keys()
    for package in ros:
        for k in vendors.get(package, []):
            system[k] = package
    table = python_table()
    pythons = {}
    if requirements_path and os.path.isfile(requirements_path):
        with open(requirements_path, encoding="utf-8") as f:
            for req in requirement_names(f.read()):
                if req not in table:
                    errors.append(f"tools/rosdep-python-keys.txt has no line for the requirement {req} of the {name} add-on")
                for k in table.get(req, []):
                    pythons[k] = req
    if errors:
        sys.exit("\n".join(errors))
    out_dir = os.path.join(prefix, "share", "ros2_macos", "rosdep", "addons")
    os.makedirs(out_dir, exist_ok=True)
    lines = [f"# What the {name} add-on provides: nothing to install for any key below (with the core's own yaml, and in addition to it).",
             "# Generated by tools/rosdep_yaml.py (write_addon); ros2-macos-rosdep-init adds it to the sources, and `ros2-macos-addon remove",
             f"# {name}` deletes it with the add-on's other files.", ""]
    for title, keys in (("ROS packages", ros), ("system libraries (opt/)", sorted(system)), ("Python packages (the add-on's requirements)", sorted(pythons))):
        lines.append(f"# {title}")
        for k in keys:
            lines.append(f"{k}:\n  osx: []")
        lines.append("")
    path = os.path.join(out_dir, f"{name}.yaml")
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"rosdep rules of {name}: {len(ros)} ROS packages, {len(system)} system keys, {len(pythons)} Python keys"
          + (f" (no key file match in this build for: {', '.join(skipped)})" if skipped else ""))
    return os.path.relpath(path, prefix)


def check(prefix):
    """Fail unless every system and Python key exists in rosdistro's rosdep/base.yaml or python.yaml."""
    import urllib.request
    import yaml
    known = set()
    for name in ("base", "python", "osx-homebrew"):
        with urllib.request.urlopen(f"https://raw.githubusercontent.com/ros/rosdistro/master/rosdep/{name}.yaml") as r:
            known |= set(yaml.safe_load(r.read()))
    rules = os.path.join(prefix, "share", "ros2_macos", "rosdep")
    yml = [f for f in os.listdir(rules) if f.endswith(".yaml")]
    if os.path.isdir(os.path.join(rules, "addons")):
        yml += [os.path.join("addons", f) for f in sorted(os.listdir(os.path.join(rules, "addons"))) if f.endswith(".yaml")]
    bad = []
    for f in yml:
        data = yaml.safe_load(open(os.path.join(rules, f))) or {}
        ros = set(os.listdir(os.path.join(prefix, "share", "colcon-core", "packages")))
        bad += [k for k in data if k not in known and k not in ros and k not in ("ros_core", "ros_base", "desktop")]
    if bad:
        sys.exit("keys that rosdistro's base.yaml/python.yaml lack: " + ", ".join(sorted(bad)))
    print("all system and Python keys exist in rosdistro")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    w = sub.add_parser("write")
    w.add_argument("prefix")
    w.add_argument("distro")
    w.add_argument("--requirements", required=True)
    w.add_argument("--meta", action="append", default=[])
    c = sub.add_parser("check")
    c.add_argument("prefix")
    a = ap.parse_args()
    if a.cmd == "write":
        write(os.path.realpath(a.prefix), a.distro, a.requirements, a.meta)
    else:
        check(os.path.realpath(a.prefix))


if __name__ == "__main__":
    main()
