#!/usr/bin/env python3
"""The requirements-*.txt files must agree with each other.

    tools/check_requirements.py

  - the same package (and environment marker) has the same pin in every file (following -r);
  - requirements-ros-base.txt keeps only packages of requirements-runtime.txt, with its pins;
  - requirements-build-only.txt (the build tools without the run-time packages) is exactly what
    requirements-build.txt has beyond requirements-runtime.txt and the run-time pins it repeats;
  - the dev tools' pins do not clash with the build's.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def norm(name):
    return re.sub(r"[-_.]+", "-", name).lower()


def parse(path, seen=None):
    """{(name, marker): pin line} of a requirements file, with its -r files."""
    out = {}
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        for line in f:
            line = line.split("#", 1)[0].strip()
            if not line:
                continue
            if line.startswith("-r"):
                out.update(parse(line[2:].strip()))
                continue
            spec, _, marker = line.partition(";")
            m = re.match(r"([A-Za-z0-9][A-Za-z0-9._-]*)\s*(.*)", spec.strip())
            out[(norm(m.group(1)), marker.strip())] = f"{m.group(1)}{m.group(2)}".replace(" ", "")
    return out


def main():
    files = {n: parse(n) for n in ("requirements-runtime.txt", "requirements-ros-base.txt", "requirements-build.txt",
                                   "requirements-build-only.txt", "requirements-dev-tools.txt")}
    problems = []
    names = list(files)
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            for key in files[a].keys() & files[b].keys():
                if files[a][key] != files[b][key]:
                    problems.append(f"{key[0]}: {a} has {files[a][key]}, {b} has {files[b][key]}")
    extra = set(files["requirements-ros-base.txt"]) - set(files["requirements-runtime.txt"])
    problems += [f"requirements-ros-base.txt has {k[0]}, which requirements-runtime.txt lacks" for k in sorted(extra)]
    build_own = set(files["requirements-build.txt"]) - set(files["requirements-runtime.txt"])
    only = set(files["requirements-build-only.txt"])
    problems += [f"requirements-build.txt has {k[0]}, requirements-build-only.txt lacks it" for k in sorted(build_own - only)]
    problems += [f"requirements-build-only.txt has {k[0]}, requirements-build.txt lacks it" for k in sorted(only - set(files["requirements-build.txt"]))]
    if problems:
        sys.exit("\n".join(problems))
    print("requirements files agree:", ", ".join(f"{n} ({len(v)})" for n, v in files.items()))


if __name__ == "__main__":
    main()
