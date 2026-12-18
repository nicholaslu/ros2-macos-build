# The third-party prefixes in .deps/ (each built by deps/<name>/build.sh): the one list that
# deps/build_all.sh, build.sh, package.sh and CI (ci/lib.sh) read. Sourced; only sets arrays.

# Libraries the workspace builds against (CMAKE_PREFIX_PATH, pkg-config); shipped as opt/<name>.
DEPS_LIBS=(tinyxml2 eigen pybind11 orocos_kdl bullet openssl lz4 zstd libyaml yaml-cpp googletest freetype assimp opencv boost sdl2 ogg theora qt6)
# Shipped as opt/<name>, nothing builds against it: rqt's icon themes.
DEPS_DATA=(icons)
# Shipped as opt/<name> with its bin/ on PATH: programs ROS packages run (rqt_graph runs dot).
DEPS_PROGRAMS=(graphviz)
# Python bindings, shipped in the prefix's site-packages (package.sh --python-site).
DEPS_PYTHON=(pyside6)
# All of them, in build order (pyside6 builds against qt6).
DEPS_ALL=(tinyxml2 eigen pybind11 orocos_kdl bullet openssl lz4 zstd libyaml yaml-cpp googletest freetype assimp opencv boost sdl2 ogg theora icons graphviz qt6 pyside6)

_deps_listed=" ${DEPS_LIBS[*]} ${DEPS_DATA[*]} ${DEPS_PROGRAMS[*]} ${DEPS_PYTHON[*]} "
for _deps_name in "${DEPS_ALL[@]}"; do
  [[ "$_deps_listed" == *" $_deps_name "* ]] || { echo "deps/list.sh: $_deps_name is in DEPS_ALL only" >&2; return 1; }
done
[[ ${#DEPS_ALL[@]} -eq $(wc -w <<< "$_deps_listed") ]] || { echo "deps/list.sh: DEPS_ALL misses a prefix" >&2; return 1; }
unset _deps_listed _deps_name
