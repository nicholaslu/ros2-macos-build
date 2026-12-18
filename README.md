# ros2-macos-build — lyrical

ROS 2 Lyrical for macOS on Apple silicon, built from source into one **relocatable**
prefix: unpack it anywhere, source its setup script, and it runs without Homebrew
and without `DYLD_LIBRARY_PATH`.

Releases are built by CI (below) and published on the repository's Releases page.

## Pin

`ros2_macos.repos` is `ros2.repos` of the release in its `# ros2-release:` line,
minus `ros2-rust/rosidl_rust` and `ros2/rmw_zenoh`, plus the repositories ros2.repos does not list but Ubuntu's
`ros-lyrical-desktop` / `ros-lyrical-desktop-full` pull in (marked `# release-bot: follow-apt`, as in
ros2-android-build: the release bot sets each to the version `apt install` gives): `vision_opencv`,
`rqt_image_view`, `angles`, `xacro`, `filters`, `vision_msgs`, `diagnostics`, `image_pipeline`,
`image_transport_plugins`, `rqt_common_plugins`, `joystick_drivers` (only `joy` and `sdl2_vendor`),
`teleop_twist_keyboard`, `teleop_twist_joy`, `depthimage_to_laserscan` and `laser_filters`.
Not included from the desktop closures: everything PCL-based (`pcl_msgs`, `pcl_conversions`,
`pcl_ros`, `perception_pcl`), Gazebo (`gz-*`, `ros_gz`, `sdformat`) and `rosidl_generator_rs`.

`rmw_zenoh` is not included: it builds zenoh-c with Rust, and Ubuntu's desktop package leaves
it out too (it is `ros-lyrical-rmw-zenoh-cpp`, separate). It will come as an add-on later;
`rmw_implementation` needs no change without it, and the release bot never adds repositories
that `ros2_macos.repos` does not list.

## Build

```bash
./setup_venv.sh          # .venv: the distro's Python + build tools (requirements-build.txt)
deps/build_all.sh        # third-party C/C++ dependencies from source into .deps/
./prepare.sh             # vcs import into ws/src, apply patches/
./build.sh               # colcon build into ws/install (merged, copied, Release)
./package.sh             # relocatable prefixes in out/, checks them: out/<name>.tar.xz (desktop)
                         # and out/<ros-base name>.tar.xz (ros-base), from the same build
```

### Third-party dependencies

Nothing in the prefix comes from Homebrew. `deps/build_all.sh` builds every
C/C++ library ROS needs that the SDK lacks into `.deps/<name>`, with `@rpath`
install names and relative CMake/pkg-config files, and `package.sh` ships each as
`opt/<name>` **with its headers and CMake configs** (the equivalent of Ubuntu's
`-dev` packages), so workspaces can be built on top of the prefix. Versions follow
Ubuntu 26.04 where possible (Lyrical's `ros2.repos` no longer carries the vendor
packages for libraries that are system packages there, so those are built here):

| | Version | Notes |
|---|---|---|
| tinyxml2 | 10.0.0 | Ubuntu 26.04 has 11.0.0; nothing needs it |
| Eigen | 3.4.0 | headers only |
| pybind11 | 3.0.1 | headers only; no `pybind11_vendor` in Lyrical |
| Orocos KDL, PyKDL | 1.5.1 (the commit orocos_kdl_vendor 0.8.0 pins) | no `orocos_kdl_vendor` in Lyrical; PyKDL in `opt/orocos_kdl/lib/python3.14/site-packages`, put on `PYTHONPATH` by `ros2_macos_runtime` |
| Bullet | 3.24 | core libraries only |
| OpenSSL | 3.0.22 | for Fast DDS security; Ubuntu 26.04 has 3.5.5, nothing needs it |
| LZ4, zstd | 1.10.0, 1.5.7 | `mcap_vendor`, rosbag2 compression |
| libyaml, yaml-cpp | 0.2.5, 0.8.0 | `libyaml_vendor` and `yaml_cpp_vendor` no longer build them |
| GoogleTest | 1.17.0 | static; `ament_find_gtest()` is a plain `find_package(GTest)` in Lyrical |
| FreeType, assimp | 2.14.2, 6.0.4 | OGRE's fonts, RViz's meshes; zlib from the SDK |
| OpenCV | 4.14.0 | main modules, bundled codecs, Accelerate; no FFmpeg |
| Boost headers | 1.90.0 | only what `boost/circular_buffer.hpp` includes (about 350 headers, 7 MB, `opt/boost`), for `filters`; nothing links Boost. `deps/boost/build.sh` compiles a test program against the subset. Licence BSL-1.0 |
| SDL2 | 2.32.10 | for `joy`. `sdl2_vendor` would download SDL in the middle of the colcon build and keep a copy in its install space; with this prefix on the path it installs nothing (`colcon.meta`), as on Ubuntu |
| libogg, libtheora | 1.3.6, 1.2.0 | for `theora_image_transport`. libtheora is autotools only; `libtheoraenc` is linked against `libtheoradec` (Mach-O wants its symbols) |
| Qt | 6.10.2 | qtbase (Core, Gui, Widgets, OpenGL, OpenGLWidgets, Network, Xml, PrintSupport, Concurrent, Test, Sql without drivers), qtsvg, QtUiTools; frameworks, relocatable. The qt-cmake wrappers and Qt's module-build helpers are not shipped |
| PySide6 | 6.10.2 | see below |
| Graphviz | 16.1.3 | only `dot`, statically linked with its layout plugins, as `opt/graphviz/bin` on `PATH`: rqt_graph lays graphs out with it through pydot (on Ubuntu `python3-pydot` depends on `graphviz`; rosdep's macOS rule is pip's pydot, which brings no `dot`). Not Ubuntu's 2.42 (2019): nothing links against it. Licence EPL-2.0, `opt/graphviz/share/licenses/graphviz/` |
| Icon themes | Yaru 26.04.5.1ubuntu, Humanity 0.6.16, Adwaita 41 | from the Ubuntu archive, as `opt/icons`: macOS has no icon theme, and rqt's buttons for names Tango lacks would be blank. Licences: each theme's `COPYRIGHT`, with the GPL/LGPL/GFDL/CC texts in `opt/icons/share/common-licenses` (also in `opt/icons/share/licenses/icons`) |

### Licences of the third-party libraries

The archive carries the licence texts of every library it ships from other projects, so a binary
release satisfies their conditions (Qt and PySide6 are LGPL-3.0: the texts, and the fact that they are
shared libraries one can replace, are part of that):

- `THIRD_PARTY_LICENSES.md` at the top of the prefix lists them: library, version, licence identifier,
  and the directory of its texts. `tools/package.py` writes it from what it ships.
- Each `opt/<name>` has its texts in `opt/<name>/share/licenses/<name>/` (the licence files of the
  project, plus those of the third-party code built into it: Qt's `src/3rdparty` libraries with their
  `qt_attribution.json`, OpenCV's libpng, libjpeg-turbo, libtiff, libwebp, ...). PySide6 and shiboken6
  (the Python packages in `site-packages`) have theirs in `share/licenses/pyside6/`.
- `deps/<name>/build.sh` installs them (`install_licenses`, `deps/licenses.sh`) and records the version and licence in `share/licenses/<name>/INFO`.
  `tools/package.py` **fails** if a shipped prefix has no texts or no `INFO`; the smoke test checks the result in the unpacked archive.
- The ROS packages' own licences are in their `package.xml` (`share/<package>/package.xml`). The
  `*_vendor` packages that build a library inside the workspace install it into `opt/<package>`;
  `THIRD_PARTY_LICENSES.md` lists the licence files each of those has, and which has none.

CMake's `Platform/Darwin.cmake` adds `/opt/homebrew` to the system search path on
arm64, so a missing optional dependency silently resolves to a Homebrew formula.
Every build here loads `deps/no-homebrew.cmake` (through the `CMAKE_TOOLCHAIN_FILE`
environment variable, which also reaches `setup.py` and vendor sub-builds) to
ignore Homebrew prefixes.

Build-time inputs not built by this repository: Xcode, the distro's Python
(Homebrew `python@3.14` for Lyrical, `python@3.12` for Jazzy, `python@3.10` for
Humble), and Homebrew's `llvm` (its `clang-c` headers for the Shiboken generator;
the libclang itself is Xcode's; not shipped).

### Python version

Like Ubuntu's packages, the prefix is built for one Python minor version: the one
Ubuntu ships for the distro (Lyrical → Ubuntu 26.04 → **3.14**; Jazzy → 24.04 → 3.12;
Humble → 22.04 → 3.10). `setup_venv.sh` picks it from the `# ros2-release:` pin. Its
extension modules are compiled for that ABI, and against NumPy 2 (26.04's 2.3.5).

Lyrical's `python_qt_binding` and RViz prefer Qt 6, and rosdep resolves
`python3-qt-bindings` to PySide6 there, so rqt runs on PySide6 6.10.2 (the version of
Ubuntu 26.04). `deps/pyside6/build.sh` builds it from the upstream tarball, with its
own `setuptools` in a throw-away venv (PySide6's `setup.py` wants 78.1.0) and the
libclang of Xcode: Homebrew's libclang 23 makes Shiboken6 6.10.2 resolve bare enum
names (`Flag::Default`) to the wrong class, and the generated wrappers do not compile.
The modules are `abi3`. Upstream's `qt_gui_cpp` skips its Shiboken bindings for the
C++ rqt plugins (Debian/Ubuntu packaging bugs); `qt_gui_cpp_macos_cpp_plugins` turns
them on, as the PySide6 built here has Shiboken6Tools.

## The archives: ros-base and desktop

The project mirrors Ubuntu's tiers, and one build gives the first two (`package.sh`, no second colcon
run):

| Archive | Contents | Ubuntu |
|---|---|---|
| `ros2-lyrical-ros-base-<date>-macos-arm64.tar.xz` | the packages of the `ros_base` metapackage of [ros2/variants](https://github.com/ros2/variants) (`ros_core`, `rosbag2`, `geometry2`, `kdl_parser`, `urdf`, `robot_state_publisher`, ...) and their run-time closure (`depend`, `exec_depend`, `build_export_depend`, `buildtool_export_depend`, and the RMW implementations a `group_depend` names), with headers and CMake files so workspaces can be built on it; of the third-party prefixes only what that closure needs (Bullet, Eigen, Graphviz's `dot` for `tf2_tools`, OpenSSL, TinyXML-2, and the libraries of the `*_vendor` packages and `deps/` it links: orocos_kdl, lz4, zstd, libyaml, yaml-cpp, googletest) | `ros-lyrical-ros-base` |
| `ros2-lyrical-<date>-macos-arm64.tar.xz` | everything the build has: ros-base plus RViz, rqt, the demos, the image pipeline, OpenCV, Qt 6, PySide6, ... | `ros-lyrical-desktop` |

`tools/rosbase.py` computes the ros-base file list from the build's own records
(`ws/build/<package>/install_manifest.txt`, `install.log` of the Python packages, the package's
`share/` and `opt/` directories, the colcon and ament index entries) and `tools/package.py --variant ros-base`
packages exactly those files: its relocation step fails if a file of the archive needs a library that was
left out. `variants/` holds the `package.xml` of `ros_core` and `ros_base` at the `ros2/variants` tag rosdistro
releases for the pinned release (`# ros2-variants:` in `ros2_macos.repos`; `tools/fetch_variants.sh` fetches
them: they are not in `ros2.repos`). ros-base has no demos (`demo_nodes_cpp` is in desktop on Ubuntu too).

Sizes of the `release-lyrical-20260807` build: ros-base 218 packages, 219 MB unpacked, 18 MB archive; desktop 426
packages, 699 MB unpacked, 67 MB archive (Python 3.14). The desktop-only packages (`image_pipeline`, `xacro`, `joy`, ...) are not
in ros-base's closure: it is the same 218 packages and the same files as before they were added.

Use one of the two prefixes, not both in one directory (each has its own `THIRD_PARTY_LICENSES.md`, rosdep
rules and `core.info`). Both carry the Python requirements they need, so an installer needs no checkout:

| In the archive | |
|---|---|
| `share/ros2_macos/requirements-runtime.txt` | this archive's run-time packages: `requirements-runtime.txt` for desktop, `requirements-ros-base.txt` for ros-base (the same pins; no OpenCV, matplotlib, pydot, ...) |
| `share/ros2_macos/requirements-dev-tools.txt` | colcon, vcstool, rosdep (below) |
| `share/ros2_macos/rosdep/` | the rosdep rules of the archive (below) |

## Development tools

`requirements-dev-tools.txt` is what Ubuntu's `ros-dev-tools` installs: `colcon-common-extensions`,
`colcon-mixin`, `vcstool`, `rosdep` (with `rosdistro`, `rospkg`), pinned like the other files and
agreeing with `requirements-build.txt` (`tools/check_requirements.py` checks that, and that
`requirements-ros-base.txt` keeps only packages of `requirements-runtime.txt`, with its pins).
`requirements-build-only.txt` is the build tools without the run-time packages: a workspace on the ros-base prefix
needs `requirements-ros-base.txt` and that.

```bash
~/ros2-venv/bin/pip install -r <prefix>/share/ros2_macos/requirements-dev-tools.txt
```

## rosdep

`rosdep install --from-paths src --ignore-src -y` on a workspace built on the prefix should install only what is
really missing: not Homebrew's Eigen or OpenCV next to the prefix's own, and no failure on a ROS package or a
`python3-*` key that has no macOS rule. Each archive has `share/ros2_macos/rosdep/<distro>.yaml` that maps every key it
provides to `osx: []` (nothing to install): its ROS packages and the metapackages, the system keys of the
third-party prefixes it contains (`tools/rosdep-keys/<name>.txt`: `eigen`, `libopencv-dev`,
`tinyxml2`, `bullet`, `openssl`, `libssl-dev`, `pybind11-dev`, `liborocos-kdl-dev`, `liblz4-dev`, `libzstd-dev`,
`libyaml-dev`, `gtest`, `freetype`, `assimp`, `qt6-base-dev`, `libqt6-*`, `python3-pyside6`, `graphviz`, ...), the keys of the libraries the `*_vendor` packages in it install
(`tools/rosdep-vendor-keys.txt`: `yaml-cpp`, `spdlog`, `libconsole-bridge-dev`, ...) and the `python3-*` keys of the
packages in its requirements file (`tools/rosdep-python-keys.txt`). It differs per archive: ros-base has no OpenCV,
Qt, matplotlib.

The archive cannot name its own location, so a helper writes the sources for the place the prefix is at:

```bash
source <prefix>/setup.zsh
ros2-macos-rosdep-init        # ~/.ros/rosdep/sources.list.d/10-ros2-macos.list, then `rosdep update`
rosdep install --from-paths src --ignore-src -y
```

The list has the prefix's yaml first and the default rosdistro sources after it. Sourcing the prefix sets
`ROSDEP_SOURCE_PATH` to that directory (when it has the file, and a value of yours is kept), so `sudo rosdep init` and
`/etc/ros/rosdep` are not needed. Run the helper again after moving the prefix. `tools/rosdep_test.sh` tests this
on a sample workspace (CI runs it on both archives): `--simulate` lists only the pip key and the Homebrew key that
the prefix does not provide.

`rosdep` 0.27 on Python 3 skips a `<depend>` on a key that resolves to Homebrew packages (it resolves it once per
dependency type and the lazy result is used up by the first); declare such keys with `<exec_depend>`/`<build_depend>`
until that is fixed upstream.

## CI and releases

`.github/workflows/build.yml` builds this branch on GitHub's Apple-silicon runner
(`macos-26`: 3 vCPU, 7 GB RAM, 14 GB disk, 6 h per job) for every push, every pull
request into the branch and every `release-*` tag. All the logic is in `ci/*.sh`, which
run the same way on any Mac with Homebrew and Xcode; `ci/build.sh` runs them all:

| Script | What it does |
|---|---|
| `ci/setup.sh` | `brew install` of `python@3.14`, `llvm`, `zstd` (for `deps/icons`) (those not yet installed), then `setup_venv.sh` |
| `ci/key.sh` | the cache key of `.deps/` (below) |
| `ci/deps.sh` | `deps/build_all.sh` for the prefixes of `.deps/` that are missing or stale |
| `ci/workspace.sh` | `prepare.sh` and `build.sh`, in an environment without Homebrew on `PATH` |
| `ci/package.sh` | `package.sh` (both archives), a second relocatability check for runner paths, `out/SHA256SUMS.txt` and `out/SHA256SUMS-ros-base-<date>.txt` |
| `ci/smoke.sh` | unpacks the archive elsewhere and runs `tools/smoke_test.sh --overlay` on it, then `tools/rosdep_test.sh`; `--ros-base` for the ros-base archive (`--variant ros-base`: only the checks that apply, an overlay without OpenCV and RViz, a venv from `requirements-ros-base.txt`) |
| `ci/meta.sh`, `ci/release-notes.sh` | names, tag/pin check, release description |

**Cache.** Qt, OpenCV, PySide6 and the other `.deps/` prefixes are the slow, rarely
changing part. They are cached under a key made of every file in `deps/`, the pinned build
tools, the Python patch version, Xcode and SDK versions, the llvm version, the architecture,
the deployment target and the checkout path (`ci/key.sh` prints it with its inputs).
There is no fallback key: a cache for other inputs is never reused. GitHub scopes caches
to the branch that made them, so pushes to this branch and pull requests into it share
one cache, while tag builds and `bot/*` builds start with an empty one and build `.deps/`
from scratch.

**Isolation from the runner's Homebrew.** The image has Homebrew packages preinstalled.
`ci/deps.sh` and `ci/workspace.sh` run with `PATH` reduced to the build venv and
`/usr/bin:/bin:/usr/sbin:/sbin`, with the variables that name search paths unset; CMake
ignores `/opt/homebrew` and `/usr/local` (`deps/no-homebrew.cmake`); `package.sh` fails if
any Mach-O depends on anything but macOS or the prefix, or a run-time text file names
`$HOME` or Homebrew; `ci/package.sh` repeats that check for the runner's paths.

**Releases.** Tag a commit of this branch `release-lyrical-<YYYYMMDD>[-<build>]`, where the
date is the `# ros2-release:` pin of `ros2_macos.repos` (the build fails if they differ; the
optional `-<build>` is for respins of the same upstream release). CI builds the tag and
publishes a GitHub release named after the upstream release, with
`ros2-lyrical-<YYYYMMDD>[-<build>]-macos-arm64.tar.xz`, `ros2-lyrical-ros-base-<YYYYMMDD>[-<build>]-macos-arm64.tar.xz`
and their checksum files (`SHA256SUMS.txt`, `SHA256SUMS-ros-base-<YYYYMMDD>[-<build>].txt`). Other builds
upload the same files as a workflow artifact. The release bot on `main` proposes new
upstream releases as pull requests.

The smoke test does not start `rviz2` unless the workflow is run by hand with `gui` set:
GitHub documents no display or GPU for these runners.

## What makes the prefix relocatable

| Problem in a plain colcon build | Fix |
|---|---|
| Libraries are `@rpath/…` but carry no `LC_RPATH`; everything resolves through `DYLD_LIBRARY_PATH`, which macOS strips for anything started through `/usr/bin/env`, `/bin/sh`, … | `tools/package.py` gives every Mach-O `@loader_path`-relative rpaths |
| RMW implementations are `dlopen`ed by bare file name, which searches only `DYLD_LIBRARY_PATH` | `relocatable_library_lookup.patch`: rcutils and rcpputils also look in `<prefix>/lib` of each `AMENT_PREFIX_PATH` entry |
| `*_vendor` packages link Homebrew's copy when one is installed | `-DFORCE_BUILD_VENDOR_PKG=ON` builds them all from source; OGRE is kept from finding Homebrew libraries (the libraries Lyrical expects from the system are `deps/`, above) |
| Every message package's `lib*__rosidl_generator_py.dylib` links the libpython it was built with | `rosidl_generator_py_no_libpython.patch` links with `-undefined dynamic_lookup` on macOS, and exports the library as `<pkg>_TARGETS__rosidl_generator_py` instead of in `<pkg>_TARGETS`: C++ code links `<pkg>_TARGETS`, and without an interpreter in the process it would abort at load time on the unresolved `_Py…` symbols |
| `pybind11_add_module(… SHARED)` links libpython (`pybind11::embed`) | `pybind11_modules_no_libpython.patch`: `MODULE` on macOS (point_cloud_transport_py; the others are `MODULE` upstream) |
| PyKDL registers an absolute `PYTHONPATH` | `deps/orocos_kdl` installs it into `opt/orocos_kdl`; `ros2_macos_runtime` puts that on `PYTHONPATH` relative to the prefix |
| Third-party libraries come from Homebrew | built from source into `opt/<name>` (above), referenced through `@rpath` |
| Python entry points have the build venv's absolute shebang; `setup.*` try the build venv's Python first | shebangs rewritten to `#!/usr/bin/env python3`; the build Python cleared from `setup.*` |
| Qt plugins are found through Qt's compiled-in prefix | `ros2_macos_runtime` sets `QT_PLUGIN_PATH` to `opt/qt6/plugins` |
| CMake and pkg-config files carry build-machine paths | `package.py` rewrites them relative to the file (`${CMAKE_CURRENT_LIST_DIR}`, `${pcfiledir}`) |
| Workspaces built on the prefix rely on `DYLD_LIBRARY_PATH` too | an `ament_cmake_core` extras hook gives their installed binaries rpaths (`CMAKE_INSTALL_RPATH_USE_LINK_PATH` plus their own `lib/`) |

`tools/check_relocatable.py` fails on any absolute or unresolvable dependency,
non-relative rpath, Python runtime link, non-Python code linking a library that
needs the interpreter, bad signature, or absolute path in a file used at run time.
`tools/smoke_test.sh` runs the prefix under `sandbox-exec` with Homebrew (except
the venv's Python), the build tree and other ROS installs unreadable.

### Results (2026-12-19, `release-lyrical-20260807`, Python 3.14)

| | |
|---|---|
| Build | dependencies from source (about 12 min; Qt 3.5 min); then 405 packages (373 before the desktop additions), 0 failures, nothing skipped, 16 min 3 s (Apple M4, 16 GB, macOS 27.3, Xcode 27.3) |
| `check_relocatable.py` | 913 Mach-O files (384 in ros-base), 0 problems; 0 run-time or build-time files with build paths |
| `smoke_test.sh --overlay`, prefix unpacked from the archive in a path with a space, fresh Python 3.14 venv | desktop 30/30 (10 checks for the desktop packages); ros-base 16/16 (`--variant ros-base`); `--gui` and a second Mac not tried on this build |
| `rosdep_test.sh` | desktop 23/23, ros-base 14/14 |
| Size | desktop prefix 699 MB, `.tar.xz` 67 MB; ros-base 219 MB, 18 MB |

Checked: rclpy, `ros2` CLI and `ros2 launch`, C++↔C++ and C++↔Python pub/sub, rosbag2
record/info, tf2, rqt plugin discovery (Python and C++ plugins), loading and running
the rqt plugins (the C++ image_view; topic, bag, plot, graph, console) with no error in
their logs, rqt icons, PyKDL, cv_bridge (Python); the desktop packages (xacro expansion, image_transport's
compressed/zstd/theora encoders and a Theora decoder on an `image_publisher` stream, `image_proc::RectifyNode` in a component container,
`joy_node`, `teleop_twist_joy`, `depthimage_to_laserscan` and a `laser_filters` chain starting, `teleop_twist_keyboard`,
`vision_msgs`, `diagnostic_updater`, `angles` and `camera_calibration` importing); and a workspace built on
the prefix (`tools/overlay`: custom messages, C++ and Python nodes, cv_bridge/OpenCV in
C++, an RViz plugin on Qt 6). RViz rendering (`--gui`) was not run on this build.

**Not yet clean.** As on the other branches, `setup.sh`/`package.sh`/`*.ps1` (and the
per-package `local_setup.fish` of ament_package) keep the build prefix as a default for
POSIX sh, PowerShell and fish (bash/zsh locate themselves).

## Patches

| Patch | Why |
|---|---|
| `relocatable_library_lookup` | see above |
| `rosidl_generator_py_no_libpython` | see above |
| `rviz_macos` | OGRE: host architecture only, no Homebrew libraries, SDK detection fixed for Xcode 27 (`execute_process` passed `\| head -n 1` to `xcodebuild` as arguments); `rviz_visual_testing_framework` links `GTest::gtest` (it relied on `GTEST_INCLUDE_DIRS`, which only the old FindGTest module sets) |
| `fastdds_macos` | shared-memory transport (POSIX semaphores; macOS has no unnamed ones); thread-affinity errors decoded as Mach errors |
| `qt_gui_cpp_macos_cpp_plugins` | rqt's C++ plugins on PySide6: upstream's Shiboken6 branch is switched on (it was unreachable behind `return()`, and its `QT_VERSION_MAJOR` and `tinyxml2` include were never exercised), Qt's framework directory handed to Shiboken, the SIP (PyQt) bindings not built on macOS; the theme fallback to `opt/icons`; no double delete of the providers on exit |
| `rqt_bag_plugins_optional_cairo` | a module-level `import cairo`, for a function nothing calls, kept the image timeline plugin from loading without pycairo |
| `rqt_macos_exit_fixes` | `rqt` leaves with `os._exit` after the GUI is closed (pluginlib's loaders would throw during static destruction) |
| `cv_bridge_macos` | Python API without Boost.Python; no Boost or build-machine OpenCV paths in the exported CMake |
| `pybind11_modules_no_libpython` | see above |
| `rosbag2_play_options_size_t` | `size_t` is not `uint64_t` on macOS |
| `rcutils_atomic_init` | clang 21 (Xcode 27) rejects a braced initializer for a scalar `_Atomic` |
| `rcl_yaml_param_parser_no_c11_threads` | macOS has no C11 `<threads.h>`: `pthread_once` instead of `call_once` |
| `image_proc_aruco_objdetect` | `image_proc::TrackMarkerNode` includes `opencv2/aruco.hpp`, from opencv_contrib; since OpenCV 4.7 ArUco is in `objdetect` (`ArucoDetector`) and `estimatePoseSingleMarkers` is gone, so the pose is solved with `solvePnP(SOLVEPNP_IPPE_SQUARE)` (what OpenCV's documentation suggests). Ubuntu's OpenCV 4.6 + contrib keeps the old path |
| `theora_image_transport_find_libraries` | `pkg_check_modules`, which needs a `pkg-config` binary (macOS has none) and whose `-I`/`-L` flags upstream never passed on: found with `find_path`/`find_library`, include directories added |
| `diagnostic_aggregator_relocatable_example` | `example.launch.py` had the install prefix of the build written into it; it now asks the ament index |
| `tf2_ros_buffer_cancel_timer` | `Buffer::cancel()` left the request's timeout armed (not macOS-specific) |

Dropped from Jazzy's set: `python_qt_binding_pyside2` (upstream's `python_qt_binding` 2.5.5 selects PySide on
macOS and PySide6 for Qt 6), `rqt_plot_pyside2_toolbar_icons` (a PySide2 bug; matplotlib's toolbar
icons keep their `devicePixelRatio` through PySide6), `python_orocos_kdl_vendor_relative_hook` (no such
package; see `deps/orocos_kdl`), the `rviz_assimp_vendor` hunk (no such package), the `ros2_tracing` hunk of
`pybind11_modules_no_libpython` (`lttngpy` is `MODULE` upstream) and the `wait()` hunk of `rqt_macos_exit_fixes`
(upstream passes the timeout positionally).

After editing sources in `ws/src`, `tools/export_patches.py` rewrites `patches/`.

## Using the prefix

```bash
python3.14 -m venv ~/ros2-venv    # the distro's Python: python3.14 for Lyrical
~/ros2-venv/bin/pip install -r <prefix>/share/ros2_macos/requirements-runtime.txt
source ~/ros2-venv/bin/activate
source <prefix>/setup.zsh          # or setup.bash
```

**What the Python has to be.** The prefix needs one thing from the environment: the `python3` found on `PATH`
when the setup script is sourced must be the right CPython minor version (3.14 for Lyrical; the extension modules are
built for that ABI, nothing links a `libpython`) with the archive's requirements
(`share/ros2_macos/requirements-runtime.txt`) installed. A venv is the default way to get that, because it keeps the
pins away from your other projects. Any other environment that puts such a `python3` first on `PATH` works as well:
a python.org, `uv` (`uv venv --python 3.14`) or `pyenv` interpreter, with or without a venv (arm64 builds of CPython,
not x86_64). A different minor version does not.

Unpack the archive with `tar`, not by double-clicking it in the Finder: the Finder copies the
quarantine flag a browser puts on downloads to every unpacked file, and Gatekeeper then stops
the prefix's programs (ad hoc signed, not notarized) with an "Apple could not verify" dialog.
`xattr -dr com.apple.quarantine <prefix>` clears it.

To build your own workspace on top, also install `requirements-build-only.txt` (colcon, CMake, setuptools; or
`requirements-dev-tools.txt` for colcon, vcstool and rosdep) into that venv, then `colcon build` as usual: the prefix
carries the headers and CMake configs of everything it ships, including Qt 6 and OpenCV in the desktop archive.
