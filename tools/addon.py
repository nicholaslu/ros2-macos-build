#!/usr/bin/env python3
"""The core's identity, for add-ons (see README, "Add-ons").

    tools/addon.py core-info <prefix> <slug> [desktop|ros-base]   write share/ros2_macos_runtime/core.info
    tools/addon.py hash <prefix | archive.tar.xz>   print the hash of the file list
    tools/addon.py requires <add-on>   the add-ons it requires (addons/<name>/requires.txt), required ones first, one per line

The file list of a core is every file and symlink in it (not directories), relative to the
prefix, sorted, except core.info itself; its SHA-256 identifies *this build of the core*
whatever the archive's name or compression. An add-on records it (and the core's slug,
`<distro>-<YYYYMMDD>[-<build>]` or `<distro>-<commit>`, see ci/meta.sh) and
`ros2-macos-addon check` compares the two. core.info also names the variant (desktop or
ros-base): add-ons are built on desktop only, and refuse ros-base by name.
"""
import hashlib
import os
import re
import subprocess
import sys

CORE_INFO = "share/ros2_macos_runtime/core.info"


def file_list(prefix):
    """Sorted relative paths of the files and symlinks (also those to directories)."""
    out = []
    for dirpath, dirnames, filenames in os.walk(prefix):
        for d in list(dirnames):
            p = os.path.join(dirpath, d)
            if os.path.islink(p):
                dirnames.remove(d)
                out.append(os.path.relpath(p, prefix))
        out += [os.path.relpath(os.path.join(dirpath, f), prefix) for f in filenames]
    return sorted(p for p in out if p != CORE_INFO)


def archive_top_and_list(archive):
    """(top directory, sorted file list) of a core archive (.tar.xz; macOS's tar reads it), without unpacking it."""
    listing = subprocess.run(["/usr/bin/tar", "-tf", archive], capture_output=True, text=True)
    if listing.returncode != 0:
        raise SystemExit(f"cannot read {archive}: {listing.stderr.strip()}")
    top, files = None, []
    for line in listing.stdout.splitlines():
        parts = line.split("/", 1)
        top = top or parts[0]
        if parts[0] != top:
            raise SystemExit(f"{archive}: more than one top directory ({top}, {parts[0]})")
        if len(parts) == 2 and parts[1] and not parts[1].endswith("/"):
            files.append(parts[1])
    return top, sorted(p for p in files if p != CORE_INFO)


def list_hash(files):
    return hashlib.sha256(("\n".join(files) + "\n").encode()).hexdigest()


def read_info(path):
    info = {}
    with open(path) as f:
        for line in f:
            if "=" in line:
                k, v = line.rstrip("\n").split("=", 1)
                info[k] = v
    return info


VARIANTS = ("desktop", "ros-base")


def write_core_info(prefix, slug, variant="desktop"):
    if variant not in VARIANTS:
        raise SystemExit(f"unknown variant {variant!r} (one of {', '.join(VARIANTS)})")
    files = file_list(prefix)
    path = os.path.join(prefix, CORE_INFO)
    with open(path, "w") as f:
        f.write(f"slug={slug}\nvariant={variant}\nfiles={len(files)}\nfiles_sha256={list_hash(files)}\n")
    print(f"{CORE_INFO}: slug {slug}, {variant}, {len(files)} files, sha256 {list_hash(files)[:16]}")


ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME_RE = re.compile(r"[a-z][a-z0-9_]*")


def direct_requires(name, root=ROOT):
    """The add-ons addons/<name>/requires.txt names (one per line, # comments), in file order. Fails on a name that is
    not an add-on of this repository, on a repeated name and on one that does not look like an add-on's name."""
    path = os.path.join(root, "addons", name, "requires.txt")
    shown = f"addons/{name}/requires.txt"
    if not os.path.isfile(path):
        return []
    out = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.split("#", 1)[0].strip()
            if not line:
                continue
            if not NAME_RE.fullmatch(line):
                raise SystemExit(f"{shown}: '{line}' is not an add-on name")
            if not os.path.isfile(os.path.join(root, "addons", line, "deps.txt")):
                raise SystemExit(f"{shown}: unknown add-on '{line}' (there is no addons/{line}/deps.txt)")
            if line in out:
                raise SystemExit(f"{shown}: '{line}' is listed twice")
            out.append(line)
    return out


def read_requires(info):
    """The names in the `requires=` line of an add-on's .core file (read_info's dict)."""
    return [x for x in info.get("requires", "").split(",") if x]


def requires(name, root=ROOT):
    """Every add-on <name> needs, the ones that need nothing first, so that unpacking them in this order is a valid
    install order. Fails with the chain on a cycle (a requires b requires a)."""
    order = []

    def visit(n, chain):
        for r in direct_requires(n, root):
            if r in chain:
                raise SystemExit("add-on requirements form a cycle: " + " -> ".join(chain + [r]))
            visit(r, chain + [r])
            if r not in order:
                order.append(r)

    visit(name, [name])
    return order


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "requires":
        for r in requires(sys.argv[2]):
            print(r)
    elif len(sys.argv) in (4, 5) and sys.argv[1] == "core-info":
        write_core_info(*sys.argv[2:])
    elif len(sys.argv) == 3 and sys.argv[1] == "hash":
        target = sys.argv[2]
        files = archive_top_and_list(target)[1] if target.endswith((".tar.xz", ".tar.zst")) else file_list(target)
        print(list_hash(files))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
