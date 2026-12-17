# ros2-macos-build — humble

ROS 2 Humble for macOS on Apple silicon, built from source into one **relocatable**
prefix: unpack it anywhere, source its setup script, and it runs without Homebrew
and without `DYLD_LIBRARY_PATH`.

Releases are built by CI (below) and published on the repository's Releases page.

## Pin

`ros2_macos.repos` is `ros2.repos` of the release in its `# ros2-release:` line,
minus `ros2-rust/rosidl_rust`, plus the repositories ros2.repos does not list but Ubuntu's
`ros-humble-desktop` / `ros-humble-desktop-full` pull in: `vision_opencv`, `rqt_image_view`, `angles`,
`xacro`, `filters`, `vision_msgs`, `diagnostics`, `image_pipeline`, `image_transport_plugins`,
`rqt_common_plugins`, `joystick_drivers` (only `joy` and `sdl2_vendor`), `teleop_twist_keyboard`,
`teleop_twist_joy`, `depthimage_to_laserscan` and `laser_filters`, at Humble's apt versions (marked
`# release-bot: follow-apt`, as in ros2-android-build). Not included: everything PCL-based (`pcl_msgs`,
`pcl_conversions`, `pcl_ros`, `perception_pcl`), Gazebo (`gz-*`, `ros_gz`, `sdformat`), and
`zstd_image_transport`, which Humble does not have.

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
Ubuntu 24.04 where possible:

| | Version | Notes |
|---|---|---|
| tinyxml2 | 10.0.0 | |
| Eigen | 3.4.0 | headers only |
| Bullet | 3.24 | core libraries only |
| OpenSSL | 3.0.22 | for Fast DDS security |
| OpenCV | 4.14.0 | main modules, bundled codecs, Accelerate; no FFmpeg |
| Qt | 5.15.19 | qtbase, qtsvg, QtUiTools; AGL removed from the mkspec (gone from the macOS 27 SDK) |
| PySide2 | 5.15.16 | see below |
| Boost headers | 1.74.0 | only what `boost/circular_buffer.hpp` (`filters`) and `boost/format.hpp` (`image_view`) include (`opt/boost`, 5 MB); nothing links Boost. `deps/boost/build.sh` compiles a test program against the subset. Licence BSL-1.0 in `opt/boost/share/licenses/boost` |
| SDL2 | 2.0.20 | for `joy`. The version `sdl2_vendor` would download in the middle of the colcon build and keep in its install space; built here instead, so `sdl2_vendor` finds it and installs nothing (`colcon.meta`), as on Ubuntu. Its `-Werror=declaration-after-statement` is turned off (current clang rejects the Cocoa sources) and `sdl2-config` (a script with the prefix in it) is not installed |
| libogg, libtheora | 1.3.5, 1.1.1 | for `theora_image_transport`. libtheora is autotools only, with a 2009 `config.guess`; `libtheoraenc` is linked against `libtheoradec` (Mach-O wants its symbols) |
| Icon themes | Yaru 22.04.5, Humanity 0.6.16, Adwaita 41 | from the Ubuntu archive, as `opt/icons`: macOS has no icon theme, and rqt's buttons for names Tango lacks would be blank. Licences: each theme's `COPYRIGHT`, with the GPL/LGPL/GFDL/CC texts in `opt/icons/share/common-licenses` (also in `opt/icons/share/licenses/icons`) |
| Graphviz | 16.1.3 | only `dot`, statically linked with its layout plugins, as `opt/graphviz/bin` on `PATH`: rqt_graph lays graphs out with it through pydot (on Ubuntu `python3-pydot` depends on `graphviz`; rosdep's macOS rule is pip's pydot, which brings no `dot`). Not Ubuntu's 2.42 (2019): nothing links against it. Licence EPL-2.0, `opt/graphviz/share/licenses/graphviz/` |

### Licences of the third-party libraries

The archive carries the licence texts of every library it ships from other projects, so a binary
release satisfies their conditions (Qt and PySide2 are LGPL-3.0: the texts, and the fact that they are
shared libraries one can replace, are part of that):

- `THIRD_PARTY_LICENSES.md` at the top of the prefix lists them: library, version, licence identifier,
  and the directory of its texts. `tools/package.py` writes it from what it ships.
- Each `opt/<name>` has its texts in `opt/<name>/share/licenses/<name>/` (the licence files of the
  project, plus those of the third-party code built into it: Qt's `src/3rdparty` libraries with their
  `qt_attribution.json`, OpenCV's libpng, libjpeg-turbo, libtiff, libwebp, ...). PySide2 and shiboken2
  (the Python packages in `site-packages`) have theirs in `share/licenses/pyside2/`.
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
(Homebrew `python@3.12` for Jazzy, `python@3.10` for Humble), and
Homebrew's `llvm` (libclang for the Shiboken generator; not shipped).

### Python version

Like Ubuntu's packages, the prefix is built for one Python minor version: the one
Ubuntu ships for the distro (Jazzy → Ubuntu 24.04 → **3.12**; Humble → 22.04 →
3.10). `setup_venv.sh` picks it from the `# ros2-release:` pin. Its extension
modules are compiled for that ABI, and against NumPy 1.26 (Ubuntu 22.04 ships 1.21.5; 1.26.4 is the newest 1.x; see
`requirements-build.txt`). Modules built against NumPy 1.x do not load with NumPy 2, so
keep the venv's numpy at the `requirements-runtime.txt` pin: a `pip install` that pulls
in NumPy 2 breaks the message packages' Python support.

PySide2 5.15 was never released for Python > 3.10 or for Apple silicon;
`deps/pyside2/build.sh` builds 5.15.16 with Debian's patch series (the same
source Ubuntu 24.04 builds its Python 3.12 PySide2 from) plus `macos.patch`.

## The archives: ros-base and desktop

The project mirrors Ubuntu's tiers, and one build gives the first two (`package.sh`, no second colcon
run):

| Archive | Contents | Ubuntu |
|---|---|---|
| `ros2-humble-ros-base-<date>-macos-arm64.tar.xz` | the packages of the `ros_base` metapackage of [ros2/variants](https://github.com/ros2/variants) (`ros_core`, `rosbag2`, `geometry2`, `kdl_parser`, `urdf`, `robot_state_publisher`, ...) and their run-time closure (`depend`, `exec_depend`, `build_export_depend`, `buildtool_export_depend`, and the RMW implementations a `group_depend` names), with headers and CMake files so workspaces can be built on it; of the third-party prefixes only what that closure needs (OpenSSL, Eigen, Bullet, TinyXML-2, Graphviz's `dot` for `tf2_tools`) | `ros-humble-ros-base` |
| `ros2-humble-<date>-macos-arm64.tar.xz` | everything the build has: ros-base plus RViz, rqt, the demos, the image pipeline, OpenCV, Qt 5, PySide2, ... | `ros-humble-desktop` |

`tools/rosbase.py` computes the ros-base file list from the build's own records
(`ws/build/<package>/install_manifest.txt`, `install.log` of the Python packages, the package's
`share/` and `opt/` directories, the colcon and ament index entries) and `tools/package.py --variant ros-base`
packages exactly those files: its relocation step fails if a file of the archive needs a library that was
left out. `variants/` holds the `package.xml` of `ros_core` and `ros_base` at the `ros2/variants` tag rosdistro
releases for the pinned release (`# ros2-variants:` in `ros2_macos.repos`; `tools/fetch_variants.sh` fetches
them: they are not in `ros2.repos`). ros-base has no demos (`demo_nodes_cpp` is in desktop on Ubuntu too).

Sizes of the `release-humble-20260914` build: ros-base 204 packages, 182 MB unpacked, 15 MB archive; desktop 397
packages, 608 MB unpacked, 63 MB archive (Python 3.10).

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
third-party prefixes it contains (`tools/rosdep-keys/<name>.txt`: `eigen`, `libopencv-dev`, `boost`,
`libboost-*-dev`, `tinyxml2`, `bullet`, `openssl`, `libssl-dev`, `libogg`, `libtheora`, `sdl2`, `qtbase5-dev`,
`libqt5-*`, `graphviz`, ...), the keys of the libraries the `*_vendor` packages in it install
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
| `ci/setup.sh` | `brew install` of `python@3.10`, `llvm`, `zstd` (for `deps/icons`) (those not yet installed), then `setup_venv.sh` |
| `ci/key.sh` | the cache key of `.deps/` (below) |
| `ci/deps.sh` | `deps/build_all.sh` for the prefixes of `.deps/` that are missing or stale |
| `ci/workspace.sh` | `prepare.sh` and `build.sh`, in an environment without Homebrew on `PATH` |
| `ci/package.sh` | `package.sh` (both archives), a second relocatability check for runner paths, `out/SHA256SUMS.txt` and `out/SHA256SUMS-ros-base-<date>.txt` |
| `ci/smoke.sh` | unpacks the archive elsewhere and runs `tools/smoke_test.sh --overlay` on it, then `tools/rosdep_test.sh`; `--ros-base` for the ros-base archive (`--variant ros-base`: only the checks that apply, an overlay without OpenCV and RViz, a venv from `requirements-ros-base.txt`) |
| `ci/meta.sh`, `ci/release-notes.sh` | names, tag/pin check, release description |

**Cache.** Qt, OpenCV, PySide2 and the other `.deps/` prefixes are the slow, rarely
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

**Releases.** Tag a commit of this branch `release-humble-<YYYYMMDD>[-<build>]`, where the
date is the `# ros2-release:` pin of `ros2_macos.repos` (the build fails if they differ; the
optional `-<build>` is for respins of the same upstream release). CI builds the tag and
publishes a GitHub release named after the upstream release, with
`ros2-humble-<YYYYMMDD>[-<build>]-macos-arm64.tar.xz`, `ros2-humble-ros-base-<YYYYMMDD>[-<build>]-macos-arm64.tar.xz`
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
| `*_vendor` packages link Homebrew's copy when one is installed | `-DFORCE_BUILD_VENDOR_PKG=ON` builds them all from source; OGRE and assimp are kept from finding Homebrew libraries |
| Every message package's `lib*__rosidl_generator_py.dylib` links the libpython it was built with | `rosidl_generator_py_no_libpython.patch` links with `-undefined dynamic_lookup` on macOS, and exports the library as `<pkg>_TARGETS__rosidl_generator_py` instead of in `<pkg>_TARGETS`: C++ code links `<pkg>_TARGETS`, and without an interpreter in the process it would abort at load time on the unresolved `_Py…` symbols |
| `pybind11_add_module(… SHARED)` links libpython (`pybind11::embed`) | `pybind11_modules_no_libpython.patch`: `MODULE` on macOS (the `rosbag2_py` modules) |
| PyKDL picks the first `python3` on `PATH` and registers an absolute `PYTHONPATH` | `build.sh` also sets `Python_EXECUTABLE`; `python_orocos_kdl_vendor_relative_hook.patch` |
| Third-party libraries come from Homebrew | built from source into `opt/<name>` (above), referenced through `@rpath` |
| Python entry points have the build venv's absolute shebang; `setup.*` try the build venv's Python first | shebangs rewritten to `#!/usr/bin/env python3`; the build Python cleared from `setup.*` |
| Qt plugins are found through Qt's compiled-in prefix | `ros2_macos_runtime` sets `QT_PLUGIN_PATH` to `opt/qt5/plugins` |
| CMake and pkg-config files carry build-machine paths | `package.py` rewrites them relative to the file (`${CMAKE_CURRENT_LIST_DIR}`, `${pcfiledir}`) |
| Workspaces built on the prefix rely on `DYLD_LIBRARY_PATH` too | an `ament_cmake_core` extras hook gives their installed binaries rpaths (`CMAKE_INSTALL_RPATH_USE_LINK_PATH` plus their own `lib/`) |

`tools/check_relocatable.py` fails on any absolute or unresolvable dependency,
non-relative rpath, Python runtime link, non-Python code linking a library that
needs the interpreter, bad signature, or absolute path in a file used at run time.
`tools/smoke_test.sh` runs the prefix under `sandbox-exec` with Homebrew (except
the venv's Python), the build tree and other ROS installs unreadable.

### Results (2026-12-14, `release-humble-20260914`, Python 3.10)

| | |
|---|---|
| Build | dependencies from source; then 385 packages (354 before the desktop additions), 0 failures, 9 min 44 s clean (MacBook Air M3, macOS 27.3, Xcode 27.1) |
| `check_relocatable.py` | 899 Mach-O files, 0 problems; 0 run-time or build-time files with build paths |
| `smoke_test.sh --gui --overlay`, prefix in a path with a space | 27/27 from the archive unpacked on the build machine (10 checks for the desktop packages); an earlier 15/15 on a second Mac (macOS 27.3) predates the rqt load check and these |
| Size | prefix 611 MB, `.tar.zst` 74 MB (now `.tar.xz`, about 10% smaller) |

Checked: rclpy, `ros2` CLI, C++↔C++ and C++↔Python pub/sub, rosbag2 record/info,
tf2, rqt plugin discovery, loading and running rqt plugins (the C++ image_view; topic, bag,
plot, graph, console) with no error in their logs, PyKDL, cv_bridge (Python),
RViz rendering; the desktop packages (xacro expansion, image_transport's compressed/theora
encoders and a Theora decoder on an `image_publisher` stream, `image_proc::RectifyNode` in a component container,
`joy_node`, `teleop_twist_joy`, `depthimage_to_laserscan` and a `laser_filters` chain starting, `teleop_twist_keyboard`,
`vision_msgs`, `diagnostic_updater`, `angles` and `camera_calibration` importing); and a workspace built on the prefix (`tools/overlay`: custom
messages, C++ and Python nodes, cv_bridge/OpenCV in C++, an RViz plugin).

Not yet clean, reported only: `setup.sh`/`package.sh`/`*.ps1` keep the build
prefix as a default for POSIX sh and PowerShell (bash/zsh locate themselves).

## Patches

| Patch | Why |
|---|---|
| `relocatable_library_lookup` | see above |
| `rosidl_generator_py_no_libpython` | see above; also `FindPythonExtra` (python_cmake_module) asks the interpreter instead of `python3-config`, which a venv lacks, and links no libpython |
| `rviz_vendor_libraries_macos` | OGRE 1.12.1: build FreeType 2.6.5 too (with the SDK's zlib), host architecture, no Homebrew libraries; SDK detection fixed for Xcode 27; scalar CPU path on arm64 (Apple builds were all treated as x86); no AGL (gone from the macOS 27 SDK); MSVC-only `pragma-patch.diff` skipped (BSD `patch` rejects its truncated hunk). assimp 4.1.0: SDK zlib |
| `fastdds_macos` | shared-memory transport (POSIX semaphores; macOS has no unnamed ones); thread-affinity errors decoded as Mach errors |
| `python_qt_binding_pyside2`, `qt_gui_cpp_macos_cpp_plugins` (also skips Humble's SIP bindings), `rqt_macos_exit_fixes`, `rqt_plot_pyside2_toolbar_icons` | rqt on PySide2 (PyQt5's SIP 4 bindings cannot be built on macOS); Shiboken given a framework search path for framework-built Qt |
| `rqt_topic_pyside2_sort` | under PySide2 `super().__lt__` in a `QTreeWidgetItem` subclass calls the Python override again: every refresh printed `RecursionError`. Compares the display text, as Qt's default does |
| `rqt_bag_plugins_optional_cairo` | a module-level `import cairo`, for a function nothing calls (still Python 2 code), kept the image timeline plugin from loading without pycairo |
| `cv_bridge_macos` | Python API without Boost.Python; no Boost or build-machine OpenCV paths in the exported CMake |
| `pybind11_modules_no_libpython` | see above |
| `python_orocos_kdl_vendor_relative_hook` | see above |
| `google_benchmark_vendor_macos` | benchmark 1.5.3 builds with `-Werror`; current Apple clang flags its Mutex wrapper (`-Wthread-safety-analysis`) |
| `image_view_boost_include_dirs` | `find_package(Boost)` without using `Boost_INCLUDE_DIRS`: `boost/format.hpp` is only found where Boost is in `/usr/include` |
| `theora_image_transport_find_libraries` | `pkg_check_modules`, which needs a `pkg-config` binary (macOS has none) and whose `-I`/`-L` flags upstream never passed on: found with `find_path`/`find_library`, include directories added |
| `diagnostic_aggregator_relocatable_example` | `example.launch.py` had the install prefix of the build written into it; it now asks the ament index |
| `tf2_ros_buffer_cancel_timer` | `Buffer::cancel()` left the request's timeout armed (not macOS-specific) |

After editing sources in `ws/src`, `tools/export_patches.py` rewrites `patches/`.

## Using the prefix

```bash
python3.10 -m venv ~/ros2-venv    # the distro's Python: python3.10 for Humble
~/ros2-venv/bin/pip install -r <prefix>/share/ros2_macos/requirements-runtime.txt
source ~/ros2-venv/bin/activate
source <prefix>/setup.zsh          # or setup.bash
```

**What the Python has to be.** The prefix needs one thing from the environment: the `python3` found on `PATH`
when the setup script is sourced must be the right CPython minor version (3.10 for Humble; the extension modules are
built for that ABI, nothing links a `libpython`) with the archive's requirements
(`share/ros2_macos/requirements-runtime.txt`) installed. A venv is the default way to get that, because it keeps the
pins away from your other projects. Any other environment that puts such a `python3` first on `PATH` works as well:
a python.org, `uv` (`uv venv --python 3.10`) or `pyenv` interpreter, with or without a venv (arm64 builds of CPython,
not x86_64). A different minor version does not.

Unpack the archive with `tar`, not by double-clicking it in the Finder: the Finder copies the
quarantine flag a browser puts on downloads to every unpacked file, and Gatekeeper then stops
the prefix's programs (ad hoc signed, not notarized) with an "Apple could not verify" dialog.
`xattr -dr com.apple.quarantine <prefix>` clears it.

To build your own workspace on top, also install `requirements-build-only.txt` (colcon, CMake, setuptools; or
`requirements-dev-tools.txt` for colcon, vcstool and rosdep) into that venv, then `colcon build` as usual: the prefix
carries the headers and CMake configs of everything it ships, including Qt 5 and OpenCV in the desktop archive.
