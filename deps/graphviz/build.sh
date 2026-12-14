#!/usr/bin/env bash
# Graphviz 16.1.3: just the dot program, for rqt_graph. qt_dotgraph lays the graph out
# with pydot, which runs `dot` from PATH. On Ubuntu apt installs it because
# python3-pydot depends on graphviz; rosdep's macOS rule for python3-pydot is pip's
# pydot, which brings no dot, so without this rqt_graph fails with '"dot" not found'.
#
# Not the Ubuntu version (24.04: 2.42.2, from 2019): nothing compiles or links against
# Graphviz here, pydot only pipes dot code through the executable, so the version does
# not matter to an overlay. The current release builds cleanly with current clang.
#
# One statically linked executable (dot_static, from --disable-shared --disable-ltdl)
# with the layout and core plugins built in: no plugin directory or config6 file is
# looked up at run time, so there is nothing to relocate. It links only the system's
# libexpat, libz and libc++. No cairo/pango/gd renderers: rqt_graph asks for -Tdot.
# The release tarball ships generated parsers, so no bison or flex is needed.
source "$(dirname "$0")/../common.sh"
txz="$(fetch https://gitlab.com/api/v4/projects/4207231/packages/generic/graphviz-releases/16.1.3/graphviz-16.1.3.tar.xz \
  aa41b9b8f670bc5e898b79ea450751c4f8a6c726c5e15b5a76b0e083e88fd823)"
src="$DEPS/src/graphviz" build="$DEPS/build/graphviz" prefix="$DEPS/graphviz"
unpack "$txz" "$src"
rm -rf "$build" "$prefix" && mkdir -p "$build"
cd "$build"
"$src/configure" --prefix="$prefix" \
  --disable-shared --enable-static --disable-ltdl --disable-man-pdfs \
  --disable-swig --disable-sharp --disable-go --disable-guile --disable-java --disable-lua \
  --disable-perl --disable-php --disable-python --disable-python3 --disable-r --disable-ruby \
  --disable-tcl --without-x --without-gdk --without-gdk-pixbuf --without-gtk --without-gtkgl \
  --without-gtkglext --without-gts --without-ann --without-glade --without-qt --without-quartz \
  --without-libgd --without-glut --without-webp --without-poppler --without-rsvg \
  --without-ghostscript --without-pangocairo --without-lasi --without-freetype2 --without-devil
# Only what dot_static needs, not the other tools or the docs.
make -j"$JOBS" -C lib
make -j"$JOBS" -C plugin
make -j"$JOBS" -C cmd/dot dot_static
mkdir -p "$prefix/bin"
install -m 755 cmd/dot/dot_static "$prefix/bin/dot"
# EPL-2.0 (COPYING; an earlier README said EPL-1.0), and lib/rbtree, the one third-party library linked into dot.
install_licenses "$prefix" graphviz "$src/COPYING" "$src/lib/rbtree/LICENSE"
license_info "$prefix" graphviz 16.1.3 EPL-2.0
cd "$ROOT" && rm -rf "$build"

# The executable must not depend on anything outside the system.
if otool -L "$prefix/bin/dot" | tail -n +2 | grep -v -E '^[[:space:]]+/usr/lib/|^[[:space:]]+/System/'; then
  echo "error: dot links libraries outside the system" >&2
  exit 1
fi
echo 'digraph { a -> b }' | "$prefix/bin/dot" -Tdot | grep -q 'pos=' \
  || { echo "error: dot did not lay out a test graph" >&2; exit 1; }
