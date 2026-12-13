#!/usr/bin/env python3
"""The core's identity, for add-ons (see README, "Add-ons").

    tools/addon.py core-info <prefix> <slug>     write share/ros2_macos_runtime/core.info
    tools/addon.py hash <prefix | archive.tar.zst>   print the hash of the file list

The file list of a core is every file and symlink in it (not directories), relative to the
prefix, sorted, except core.info itself; its SHA-256 identifies *this build of the core*
whatever the archive's name or compression. An add-on records it (and the core's slug,
`<distro>-<YYYYMMDD>[-<build>]` or `<distro>-<commit>`, see ci/meta.sh) and
`ros2-macos-addon check` compares the two.
"""
import hashlib
import os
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
    """(top directory, sorted file list) of a core .tar.zst, without unpacking it."""
    zstd = subprocess.Popen(["zstd", "-dc", archive], stdout=subprocess.PIPE)
    listing = subprocess.run(["tar", "-tf", "-"], stdin=zstd.stdout, capture_output=True, text=True, check=True)
    zstd.stdout.close()
    if zstd.wait() != 0:
        raise SystemExit(f"cannot decompress {archive}")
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


def write_core_info(prefix, slug):
    files = file_list(prefix)
    path = os.path.join(prefix, CORE_INFO)
    with open(path, "w") as f:
        f.write(f"slug={slug}\nfiles={len(files)}\nfiles_sha256={list_hash(files)}\n")
    print(f"{CORE_INFO}: slug {slug}, {len(files)} files, sha256 {list_hash(files)[:16]}")


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "core-info":
        write_core_info(sys.argv[2], sys.argv[3])
    elif len(sys.argv) == 3 and sys.argv[1] == "hash":
        target = sys.argv[2]
        files = archive_top_and_list(target)[1] if target.endswith(".tar.zst") else file_list(target)
        print(list_hash(files))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
