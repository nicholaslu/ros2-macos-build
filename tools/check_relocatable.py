#!/usr/bin/env python3
"""Check that a prefix runs from any path and needs nothing outside macOS.

    tools/check_relocatable.py <prefix> [--forbid PATH ...]

Mach-O files (all must pass):
  - every dependency is part of macOS or an @rpath/@loader_path name that
    resolves to a file inside <prefix> through the file's own LC_RPATHs;
  - every LC_RPATH is @loader_path/@executable_path-relative;
  - nothing links a Python runtime;
  - code that runs without Python (executables, libraries outside
    lib/pythonX.Y) does not link a library that leaves Python symbols for the
    interpreter to provide: it would abort at load time with
    "symbol not found in flat namespace '_Py...'";
  - the code signature is valid.

Text files: absolute paths from --forbid (default: $HOME and the Homebrew prefix)
are counted. In files used at run time (Python, shell, DSV, XML, ...) any hit
fails. Reported only: build-time files (CMake config, pkg-config, headers), and
the prefix colcon/ament bake into setup.sh/package.sh/*.ps1 for POSIX sh and
PowerShell, which cannot locate a sourced file (setup.bash/zsh do not use it).

CMake and pkg-config files must not name the SDK of the Xcode they were built with
either: these fail, because on a Mac whose Xcode is elsewhere CMake refuses a target
with such an include directory (tools/package.py takes the paths out: drop_sdk_paths).
A build and a test on the same machine, or on two GitHub runners, do not notice.

Exit status 1 if anything run-time fails.
"""
import argparse
import os
import re
import subprocess
import sys
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import macho  # noqa: E402
import package  # noqa: E402

# Defaults colcon/ament bake into scripts for shells that cannot locate the file
# being sourced (POSIX sh) and for PowerShell. setup.bash/setup.zsh locate
# themselves and read the .dsv files instead, so these values go unused there.
SH_FALLBACK_NAMES = ("setup.sh", "local_setup.sh", "package.sh", "local_setup.ps1", "setup.ps1")
BUILD_TIME_SUFFIXES = (".cmake", ".pc", ".h", ".hpp", ".hh", ".hxx", ".inl", ".prl", ".la")
BUILD_TIME_DIRS = ("/include/", "/cmake/", "/pkgconfig/", "/mkspecs/")


def check_macho(prefix, path):
    problems = []
    info = macho.read(path)
    here = os.path.dirname(path)
    rpaths = []
    for rp in info.rpaths:
        if rp.startswith("@loader_path") or rp.startswith("@executable_path"):
            rpaths.append(os.path.normpath(os.path.join(here, rp.split("/", 1)[1] if "/" in rp else "")))
        else:
            problems.append(f"absolute LC_RPATH {rp}")
    for dep in info.deps:
        if "Python.framework" in dep or "/libpython" in dep:
            problems.append(f"links a Python runtime: {dep}")
        if macho.is_system(dep):
            continue
        if dep.startswith("@rpath/"):
            rest = dep[len("@rpath/"):]
            hits = [os.path.join(r, rest) for r in rpaths if os.path.exists(os.path.join(r, rest))]
            if not hits:
                problems.append(f"unresolved {dep}")
            elif not os.path.realpath(hits[0]).startswith(prefix + "/"):
                problems.append(f"{dep} resolves outside the prefix: {hits[0]}")
        elif dep.startswith("@loader_path/"):
            target = os.path.normpath(os.path.join(here, dep.split("/", 1)[1]))
            if not os.path.exists(target):
                problems.append(f"unresolved {dep}")
        else:
            problems.append(f"absolute dependency {dep}")
    if info.install_id and info.install_id.startswith("/"):
        problems.append(f"absolute install name {info.install_id}")
    r = subprocess.run(["codesign", "--verify", path], capture_output=True, text=True)
    if r.returncode != 0:
        problems.append("bad signature: " + r.stderr.strip().splitlines()[-1])
    return path, problems


def python_undefined(path):
    """True if the file expects the running interpreter to provide Python symbols."""
    r = subprocess.run(["nm", "-u", path], capture_output=True, text=True)
    return any(line.startswith(("_Py", "__Py")) for line in r.stdout.split())


def check_python_free(prefix, machos):
    """Non-Python code must not (transitively) link interpreter-dependent libraries."""
    site = os.sep + "lib" + os.sep + "python"
    with ThreadPoolExecutor(8) as pool:
        needs_py = {p for p, n in zip(machos, pool.map(python_undefined, machos)) if n}
    by_name = defaultdict(list)
    for p in machos:
        by_name[os.path.basename(p)].append(p)
    problems = []
    for p in machos:
        rel = p[len(prefix):]
        if p in needs_py or rel.startswith(site):
            continue
        for dep in macho.read(p).deps:
            if any(q in needs_py for q in by_name.get(os.path.basename(dep), [])):
                problems.append((p, f"needs no Python but links {os.path.basename(dep)}"))
                break
    return problems


def is_text(path):
    try:
        with open(path, "rb") as f:
            chunk = f.read(4096)
    except OSError:
        return False
    return b"\0" not in chunk


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("prefix")
    ap.add_argument("--forbid", action="append", default=[])
    a = ap.parse_args()
    prefix = os.path.realpath(a.prefix)
    forbid = a.forbid or [os.path.expanduser("~"), "/opt/homebrew", "/usr/local/Cellar"]

    machos = list(macho.walk_machos(prefix))
    with ThreadPoolExecutor(8) as pool:
        results = list(pool.map(lambda p: check_macho(prefix, p), machos))
    extra = defaultdict(list)
    for p, prob in check_python_free(prefix, machos):
        extra[p].append(prob)
    results = [(p, probs + extra.get(p, [])) for p, probs in results]
    bad = [(p, probs) for p, probs in results if probs]
    kinds = Counter(probs[0].split(" ")[0] for _, probs in bad)
    print(f"Mach-O: {len(machos)} files, {len(bad)} with problems")
    for p, probs in bad[:40]:
        print(f"  {p[len(prefix) + 1:]}: {'; '.join(probs[:3])}")
    if len(bad) > 40:
        print(f"  ... {len(bad) - 40} more ({dict(kinds)})")

    runtime, buildtime, fallback = defaultdict(list), defaultdict(list), defaultdict(list)
    machos_set = set(machos)
    sdk = re.compile(package.SDK_PATH.encode())
    sdk_files = []
    for dirpath, _, names in os.walk(prefix):
        for name in names:
            path = os.path.join(dirpath, name)
            if path in machos_set or os.path.islink(path) or not is_text(path):
                continue
            with open(path, "rb") as f:
                data = f.read()
            if name.endswith((".cmake", ".pc")) and sdk.search(data):
                sdk_files.append(path[len(prefix) + 1:])
            hits = [s for s in forbid if s.encode() in data]
            if not hits:
                continue
            rel = path[len(prefix) + 1:]
            build_time = rel.endswith(BUILD_TIME_SUFFIXES) or any(d in "/" + rel for d in BUILD_TIME_DIRS)
            if os.path.basename(rel) in SH_FALLBACK_NAMES:
                table = fallback
            else:
                table = buildtime if build_time else runtime
            table[hits[0]].append(rel)
    for label, table in (("run-time", runtime), ("sh/PowerShell fallback", fallback),
                         ("build-time", buildtime)):
        total = sum(len(v) for v in table.values())
        print(f"{label} text files with forbidden paths: {total}")
        for s, files in table.items():
            print(f"  {s}: {len(files)}")
            for f in files[:12 if label == "run-time" else 5]:
                print(f"    {f}")
    print(f"CMake/pkg-config files with a path into the build machine's SDK: {len(sdk_files)}")
    for f in sorted(sdk_files):
        print(f"  {f}")
    sys.exit(1 if bad or runtime or sdk_files else 0)


if __name__ == "__main__":
    main()
