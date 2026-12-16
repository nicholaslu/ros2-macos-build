#!/usr/bin/env bash
# Install what the build needs from Homebrew and create .venv.
#
#   ci/setup.sh
#
# Only: the distro's python@3.x (the interpreter the prefix is built for), llvm
# (libclang for PySide2's shiboken generator; not shipped) and zstd (deps/icons unpacks Ubuntu's .deb files with it).
# Everything else the prefix contains is built from source by deps/ and build.sh.
# Formulae that are already installed (a runner image may have some) are kept.
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$CI_ROOT"

export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_ANALYTICS=1 \
       HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_INSTALL_UPGRADE=1

minor="$(python_minor)"
need=()
# An add-on build (ADDON=1) does not generate PySide2 bindings: no llvm.
formulae=("python@$minor" zstd)
[[ -n "${ADDON:-}" ]] || formulae+=(llvm)
for formula in "${formulae[@]}"; do
  if brew list --formula "$formula" > /dev/null 2>&1; then
    echo "already installed: $(brew list --versions "$formula")"
  else
    need+=("$formula")
  fi
done
if [[ ${#need[@]} -gt 0 ]]; then
  group "brew install ${need[*]}"
  brew install --formula "${need[@]}"
  endgroup
fi

group "setup_venv.sh"
./setup_venv.sh
endgroup

have="$(.venv/bin/python -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
[[ "$have" == "$minor" ]] || { echo "ci/lib.sh expects Python $minor for $(ros2_distro), .venv has $have" >&2; exit 1; }
df -h "$CI_ROOT" | tail -1
