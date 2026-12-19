#!/usr/bin/env python3
"""Make Gazebo's `gz` command-line configuration relocatable, in an add-on install tree.

    addons/gazebo/relocate_gz_tools.py <workspace install dir>

gz-tools finds subcommands through share/gz/*.yaml files whose `library_path` is the absolute
install path of each library's Ruby command file, and `gz` defaults to its install-time config
directory (Ubuntu's are fixed /usr paths). Here:
  - each library_path becomes relative to its YAML file's directory;
  - `gz` resolves a relative library_path against the YAML file's directory, and defaults to
    the share/gz directory next to itself;
  - its bash completion sources gz.completion relative to itself;
  - the Ruby wrappers run their helper programs without a shell (spaces in the install path);
  - the (deprecated) path macros of the libraries' config headers name the install directory: they become paths
    relative to the library's own prefix (opt/<package>), which is what they were relative to.
GZ_CONFIG_PATH (set by the vendor packages' environment hooks) works as before.
"""
import glob
import os
import re
import sys

install = os.path.realpath(sys.argv[1])
n = 0
for yml in glob.glob(os.path.join(install, "opt", "*", "share", "gz", "*.yaml")):
    text = open(yml).read()
    def rel(m):
        path = m.group(2)
        if not os.path.isabs(path):
            return m.group(0)
        if not path.startswith(install + os.sep):
            sys.exit(f"{yml}: library_path {path} is outside {install}")
        return m.group(1) + os.path.relpath(path, os.path.dirname(yml))
    new = re.sub(r"^(library_path:\s*)(\S+)\s*$", rel, text, flags=re.M)
    if new != text:
        open(yml, "w").write(new)
        n += 1

gz = os.path.join(install, "opt", "gz_tools_vendor", "bin", "gz")
text = open(gz).read()
text, k1 = re.subn(r"^conf_dirs = '[^']*'$",
                   "conf_dirs = File.expand_path('../share/gz/', __dir__)", text, flags=re.M)
text, k2 = re.subn(r"'library_path' => yml\['library_path'\],",
                   "'library_path' => File.expand_path(yml['library_path'], File.dirname(conf_file)),", text)
done = "conf_dirs = File.expand_path('../share/gz/', __dir__)" in text and text.count("File.dirname(conf_file))") == 2
if not done and (k1 != 1 or k2 != 2):
    sys.exit(f"{gz}: unexpected layout (conf_dirs {k1}, library_path {k2})")
open(gz, "w").write(text)

# bash completion: `source <install>/opt/gz_tools_vendor/share/gz/gz.completion`
comp = os.path.join(install, "opt", "gz_tools_vendor", "share", "bash-completion", "completions", "gz")
if os.path.exists(comp):
    text = open(comp).read()
    absolute = os.path.join(install, "opt", "gz_tools_vendor", "share", "gz", "gz.completion")
    if absolute in text:
        text = text.replace("source " + absolute,
                            'source "$(dirname "${BASH_SOURCE[0]}")/../../gz/gz.completion"')
        open(comp, "w").write(text)
# The libraries' Ruby wrappers ask their helper program for its version through a shell command
# line, which breaks at a space in the install path: call it without a shell.
fixed = 0
for rb in glob.glob(os.path.join(install, "opt", "*", "lib", "ruby", "gz", "*.rb")):
    text = open(rb).read()
    new = text.replace("`#{exe_name} --version`.strip", "IO.popen([exe_name, '--version'], &:read).to_s.strip")
    # cmdsim8.rb's "your Ruby is too old" text advises Homebrew's path: it names no path of ours.
    new = new.replace("export PATH=/usr/local/opt/ruby/bin:$PATH", "export PATH=<the bin directory of that ruby>:$PATH")
    if new != text:
        open(rb, "w").write(new)
        fixed += 1
print(f"relocate_gz_tools: {fixed} Ruby wrappers call their helper without a shell")
print(f"relocate_gz_tools: {n} YAML files made relative; gz patched")

# config.hh/config.hpp of the vendored libraries: `#define GZ_SIM_GUI_CONFIG_PATH "<install>/opt/gz_sim_vendor/share/gz/..."`
# (deprecated in favour of functions that use the library's run-time location; GZ_ENABLE_RELOCATABLE_INSTALL), and DART's
# `DART_ROOT_PATH` and `DART_DATA_PATH` of its source directory. A header cannot be relative to where it is unpacked:
# the path becomes the one inside the library's prefix, the build's source directories an empty or relative path.
ws = os.path.dirname(install)
inst_re = re.compile(r'"' + re.escape(install) + r'/opt/[^/"]+/([^"]*)"')
src_re = re.compile(r'"' + re.escape(ws) + r'/build/[^"]*?/src/[^/"]+/([^"]*)"')
headers = 0
for h in glob.glob(os.path.join(install, "opt", "*", "include", "**", "config.h*"), recursive=True):
    text = open(h).read()
    new = src_re.sub(r'"\1"', inst_re.sub(r'"\1"', text))
    if new != text:
        if install in new or ws in new:
            sys.exit(f"{h}: a build path is left after relocating the config macros")
        open(h, "w").write(new)
        headers += 1
print(f"relocate_gz_tools: {headers} config headers made relative to their library's prefix")
