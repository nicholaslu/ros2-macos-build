"""Read the load commands that matter for relocation from Mach-O files."""
import os
import subprocess
from dataclasses import dataclass, field

# Thin 64-bit Mach-O (little endian) and fat/universal headers.
_MAGICS = (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca")
SYSTEM_PREFIXES = ("/usr/lib/", "/System/")


def is_macho(path):
    if os.path.islink(path) or not os.path.isfile(path):
        return False
    try:
        with open(path, "rb") as f:
            head = f.read(8)
    except OSError:
        return False
    if head[:4] == _MAGICS[0]:
        return True
    if head[:4] in _MAGICS[1:]:
        # Java class files share 0xcafebabe; a fat header has a small arch count.
        return int.from_bytes(head[4:8], "big") < 20
    return False


def is_system(name):
    return name.startswith(SYSTEM_PREFIXES)


@dataclass
class MachO:
    path: str
    filetype: str = ""          # MH_DYLIB, MH_BUNDLE, MH_EXECUTE, ...
    install_id: str = None      # LC_ID_DYLIB
    deps: list = field(default_factory=list)    # LC_LOAD_*DYLIB names, in order
    rpaths: list = field(default_factory=list)  # LC_RPATH entries, in order


def read(path):
    out = subprocess.run(["otool", "-l", "-h", "-v", path],
                         capture_output=True, text=True, check=True).stdout
    m = MachO(path)
    lines = out.splitlines()
    for i, line in enumerate(lines):
        words = line.split()
        if not m.filetype and len(words) > 4 and words[0] == "MH_MAGIC_64":
            m.filetype = words[4]
        if not words or words[0] != "cmd":
            continue
        cmd = words[1]
        if cmd in ("LC_ID_DYLIB", "LC_LOAD_DYLIB", "LC_LOAD_WEAK_DYLIB",
                   "LC_REEXPORT_DYLIB", "LC_LOAD_UPWARD_DYLIB", "LC_RPATH"):
            for j in range(i + 1, min(i + 4, len(lines))):
                w = lines[j].split()
                if w and w[0] in ("name", "path"):
                    value = lines[j].strip().split(None, 1)[1].rsplit(" (offset", 1)[0]
                    if cmd == "LC_ID_DYLIB":
                        m.install_id = value
                    elif cmd == "LC_RPATH":
                        m.rpaths.append(value)
                    else:
                        m.deps.append(value)
                    break
    return m


def walk_machos(root):
    for dirpath, _, files in os.walk(root):
        for name in files:
            path = os.path.join(dirpath, name)
            if is_macho(path):
                yield path
