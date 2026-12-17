#!/usr/bin/env python3
"""Which files of ws/install belong to the ros-base variant (the closure of ros2/variants' ros_base).

    tools/rosbase.py <install dir> <build dir> <variants dir> [--list]

Used by tools/package.py (--variant ros-base); run by hand it prints the closure.

Closure: the packages named by variants/ros_base.package.xml and ros_core.package.xml (vendored by
tools/fetch_variants.sh; ros_base depends on ros_core), then recursively the depend, exec_depend,
build_export_depend and buildtool_export_depend (and the members of each group_depend: the
RMW implementations) of each package.xml installed in
<install>/share/<pkg>/package.xml: what Ubuntu's ros-<distro>-ros-base package pulls in.
The macOS-specific packages of the build (ros2_macos_runtime) are always part of it.

Files of a package, from the build's own records:
  - CMake: <build>/<pkg>/install_manifest*.txt;
  - setuptools (ament_python): <build>/<pkg>/install.log (colcon runs `setup.py install --record`);
  - share/<pkg>/ whole (colcon's and ament's environment scripts, package.dsv, the generated
    CMake files: not all are in a manifest), opt/<pkg>/ whole (a *_vendor package's library is
    installed there by an ExternalProject, which no manifest lists), and the entries named after
    the package in share/ament_index/resource_index/* and share/colcon-core/packages;
  - the top-level setup scripts.
`coverage()` reports the files that no package of the build claims, so a package whose records
are missing shows up instead of silently losing files.
"""
import glob
import os
import re
import sys
import xml.etree.ElementTree as ET

ALWAYS = ("ros2_macos_runtime",)
RUN_TAGS = ("depend", "exec_depend", "build_export_depend", "buildtool_export_depend")


def read_depends(path):
    """The run-time dependency names of a package.xml (format 2/3), conditions evaluated for ROS 2."""
    from catkin_pkg.package import parse_package_string
    with open(path, encoding="utf-8") as f:
        pkg = parse_package_string(f.read())
    pkg.evaluate_conditions({"ROS_VERSION": "2", "ROS_PYTHON_VERSION": "3",
                             "ROS_DISTRO": os.environ.get("ROS_DISTRO", "")})
    deps = []
    for group in (pkg.build_export_depends, pkg.buildtool_export_depends, pkg.exec_depends):
        deps += [d.name for d in group if d.evaluated_condition is not False]
    return pkg.name, sorted(set(deps)), pkg


def group_depends(xml):
    """The <group_depend> names of a package.xml (rmw_implementation: rmw_implementation_packages)."""
    pkg = read_depends(xml)[2]
    return [g.name for g in pkg.group_depends if g.evaluated_condition is not False]


def group_members(install, pkgs):
    """{group: [packages that are <member_of_group> of it]}: what a <group_depend> pulls in
    (Ubuntu's ros-<distro>-rmw-implementation depends on every RMW implementation this way)."""
    members = {}
    for name, xml in pkgs.items():
        if xml:
            for g in read_depends(xml)[2].member_of_groups:
                if g.evaluated_condition is not False:
                    members.setdefault(g.name, []).append(name)
    return members


def variant_roots(variants_dir, variant="ros_base"):
    """The packages a metapackage lists, and the ones its own dependencies (ros_core) list."""
    roots, metas, todo, seen = [], [], [variant], set()
    while todo:
        name = todo.pop()
        if name in seen:
            continue
        seen.add(name)
        path = os.path.join(variants_dir, name + ".package.xml")
        if os.path.exists(path):
            metas.append(name)
            todo += read_depends(path)[1]
        else:
            roots.append(name)
    return sorted(roots), sorted(metas)


def installed_packages(install):
    """{name: path of its package.xml, or None} for every package in the install (colcon's index).
    A plain CMake package (Fast-DDS, Cyclone DDS, iceoryx, tlsf, ...) installs no package.xml."""
    out = {}
    for name in os.listdir(os.path.join(install, "share", "colcon-core", "packages")):
        xml = os.path.join(install, "share", name, "package.xml")
        out[name] = xml if os.path.exists(xml) else None
    return out


def dependency_names(install, name, xml):
    """The run-time dependencies of an installed package: its package.xml's, or for a package
    without one colcon's index entry (share/colcon-core/packages/<name>: names joined by ':')."""
    if xml:
        return read_depends(xml)[1]
    with open(os.path.join(install, "share", "colcon-core", "packages", name), encoding="utf-8") as f:
        return [d for d in f.read().strip().split(":") if d]


def closure(install, variants_dir, variant="ros_base"):
    """(sorted package names, metapackages, roots of the variant the build lacks).
    A dependency that is no installed package is a system key (eigen3, python3-yaml, ...)."""
    pkgs = installed_packages(install)
    roots, metas = variant_roots(variants_dir, variant)
    missing = sorted(r for r in roots if r not in pkgs)
    todo = [r for r in roots + list(ALWAYS) if r in pkgs]
    members = group_members(install, pkgs)
    seen = set()
    while todo:
        name = todo.pop()
        if name in seen:
            continue
        seen.add(name)
        todo += [d for d in dependency_names(install, name, pkgs[name]) if d in pkgs]
        if pkgs[name]:
            for g in group_depends(pkgs[name]):
                todo += members.get(g, [])
    return sorted(seen), metas, missing


def run_dependency_names(install, pkgs):
    """Every name the packages list as a run-time dependency, ROS packages and system keys alike."""
    names = set()
    installed = installed_packages(install)
    for name in pkgs:
        names |= set(dependency_names(install, name, installed[name]))
    return names


def package_files(name, install, build):
    """Relative paths (to the install prefix) of the files a package installed; directories are
    expanded. Returns (set of paths, bool: records found)."""
    install = os.path.realpath(install)
    files, found = set(), False

    def add(abs_path):
        abs_path = abs_path.strip()
        if not abs_path:
            return
        real_dir = os.path.realpath(os.path.dirname(abs_path))
        full = os.path.join(real_dir, os.path.basename(abs_path))
        if not full.startswith(install + os.sep):
            return
        rel = os.path.relpath(full, install)
        if os.path.isdir(full) and not os.path.islink(full):
            for d, _, names in os.walk(full):
                for n in names:
                    files.add(os.path.relpath(os.path.join(d, n), install))
        elif os.path.lexists(full):
            files.add(rel)

    bdir = os.path.join(build, name)
    for manifest in sorted(glob.glob(os.path.join(bdir, "install_manifest*.txt"))):
        found = True
        with open(manifest, encoding="utf-8") as f:
            for line in f:
                add(line)
    log = os.path.join(bdir, "install.log")
    if os.path.exists(log):
        found = True
        with open(log, encoding="utf-8") as f:
            for line in f:
                add(line)
    for sub in (("share", name), ("opt", name)):
        add(os.path.join(install, *sub))
    colcon = os.path.join(install, "share", "colcon-core", "packages", name)
    add(colcon)
    for d in glob.glob(os.path.join(install, "share", "ament_index", "resource_index", "*", name)):
        add(d)
    # Byte-compiled Python next to the sources it lists.
    for rel in [r for r in files if r.endswith(".py")]:
        base, fname = os.path.split(rel)
        cache = os.path.join(install, base, "__pycache__")
        if os.path.isdir(cache):
            stem = fname[:-3] + "."
            for c in os.listdir(cache):
                if c.startswith(stem):
                    files.add(os.path.join(base, "__pycache__", c))
    return files, found


def top_level_files(install):
    return {n for n in os.listdir(install) if os.path.isfile(os.path.join(install, n)) or os.path.islink(os.path.join(install, n))}


def add_links(install, files):
    """Add the symlinks that point at a file in `files` (CMake makes some after the install, e.g.
    bin/fast-discovery-server -> fast-discovery-server-1.0.1, and no manifest lists them)."""
    install = os.path.realpath(install)
    links = {}
    for d, dirs, names in os.walk(install):
        for n in names + [x for x in dirs if os.path.islink(os.path.join(d, x))]:
            p = os.path.join(d, n)
            if os.path.islink(p):
                target = os.path.normpath(os.path.join(d, os.readlink(p)))
                links[os.path.relpath(p, install)] = os.path.relpath(target, install)
    changed = True
    while changed:
        changed = False
        for link, target in links.items():
            if link not in files and target in files:
                files.add(link)
                changed = True
    return files


def select(install, build, variants_dir, variant="ros_base"):
    """(files to keep, packages, metapackages, packages without records, missing roots)."""
    pkgs, metas, missing = closure(install, variants_dir, variant)
    keep, no_records = set(top_level_files(install)), []
    for name in pkgs:
        files, found = package_files(name, install, build)
        keep |= files
        if not found:
            no_records.append(name)
    add_links(install, keep)
    return keep, pkgs, metas, no_records, missing


def coverage(install, build):
    """Files of the install that no package claims (and so no variant can include)."""
    claimed = set(top_level_files(install))
    for name in installed_packages(install):
        claimed |= package_files(name, install, build)[0]
    add_links(install, claimed)
    unclaimed = []
    for d, dirs, names in os.walk(install):
        for n in names:
            rel = os.path.relpath(os.path.join(d, n), install)
            if rel not in claimed:
                unclaimed.append(rel)
    for d, dirs, names in os.walk(install):   # symlinks to directories
        for n in list(dirs):
            p = os.path.join(d, n)
            if os.path.islink(p) and os.path.relpath(p, install) not in claimed:
                unclaimed.append(os.path.relpath(p, install))
    return sorted(unclaimed)


def main():
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    install, build, variants = sys.argv[1:4]
    keep, pkgs, metas, no_records, missing = select(install, build, variants)
    print(f"{len(pkgs)} packages, {len(keep)} files; metapackages {', '.join(metas)}")
    if "--list" in sys.argv:
        print("\n".join(pkgs))
    if no_records:
        print("without install records:", ", ".join(no_records))
    if missing:
        print("listed by the variant, not built:", ", ".join(missing))
    un = coverage(install, build)
    print(f"{len(un)} files of the install are claimed by no package")
    for rel in un[:40]:
        print("  " + rel)


if __name__ == "__main__":
    main()
