# ros2-macos-build — jazzy

ROS 2 Jazzy for macOS on Apple silicon, built from source into one **relocatable**
prefix: unpack it anywhere, source its setup script, and it runs without Homebrew
and without `DYLD_LIBRARY_PATH`.

Releases are built by CI (below) and published on the repository's Releases page.

## Pin

`ros2_macos.repos` is `ros2.repos` of the release in its `# ros2-release:` line,
minus `ros2-rust/rosidl_rust`, plus the repositories ros2.repos does not list but Ubuntu's
`ros-jazzy-desktop` / `ros-jazzy-desktop-full` pull in (marked `# release-bot: follow-apt`, as
in ros2-android-build: the release bot sets each to the version `apt install` gives): `vision_opencv`,
`rqt_image_view`, `angles`, `xacro`, `filters`, `vision_msgs`, `diagnostics`, `image_pipeline`,
`image_transport_plugins`, `rqt_common_plugins`, `joystick_drivers` (only `joy` and `sdl2_vendor`),
`teleop_twist_keyboard`, `teleop_twist_joy`, `depthimage_to_laserscan` and `laser_filters`.
Not included from the desktop closures (they are add-ons, see "Add-ons"): everything PCL-based (`pcl_msgs`, `pcl_conversions`,
`pcl_ros`, `perception_pcl`: the perception add-on) and Gazebo (`gz-*`, `ros_gz`, `sdformat`: the Gazebo add-on); and `rosidl_generator_rs`.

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
| Boost | 1.83.0 | all headers (`opt/boost/include`, 178 MB) and the compiled libraries the core's add-ons link, shared, as `libboost_<name>.dylib`: atomic, chrono, date_time, filesystem, program_options, regex, serialization (and wserialization), system, thread (1.9 MB). Used in the core only by `filters` (`circular_buffer`, header-only); OMPL, slam_toolbox and the other add-ons link the libraries, so an add-on never ships a second Boost. A library missing here (log, iostreams, ...) is added to `LIBS` in `deps/boost/build.sh`. `build.sh` compiles and runs a program against it through its CMake package. Licence BSL-1.0 in `opt/boost/share/licenses/boost` |
| SDL2 | 2.30.0 | for `joy`. `sdl2_vendor` would download SDL 2.0.20 in the middle of the colcon build and keep a copy in its install space; with this prefix on the path it installs nothing (`colcon.meta`), as on Ubuntu |
| libogg, libtheora | 1.3.5, 1.1.1 | for `theora_image_transport` (same versions on Ubuntu 22.04 and 24.04). libtheora is autotools only, with a 2009 `config.guess`; `libtheoraenc` is linked against `libtheoradec` (Mach-O wants its symbols) |
| Icon themes | Yaru 24.04.2, Humanity 0.6.16, Adwaita 41 | from the Ubuntu archive, as `opt/icons`: macOS has no icon theme, and rqt's buttons for names Tango lacks would be blank. Licences: each theme's `COPYRIGHT`, with the GPL/LGPL/GFDL/CC texts in `opt/icons/share/common-licenses` (also in `opt/icons/share/licenses/icons`) |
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
- `deps/<name>/build.sh` installs them (`install_licenses`, `deps/licenses.sh`, the same helper the
  add-ons use) and records the version and licence in `share/licenses/<name>/INFO`.
  `tools/package.py` **fails** if a shipped prefix has no texts or no `INFO`, as `tools/package_addon.py`
  does for add-ons; the smoke test checks the result in the unpacked archive.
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
modules are compiled for that ABI, and against NumPy 1.26 (Ubuntu 24.04 ships 1.26.4; see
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
| `ros2-jazzy-ros-base-<date>-macos-arm64.tar.xz` | the packages of the `ros_base` metapackage of [ros2/variants](https://github.com/ros2/variants) (`ros_core`, `rosbag2`, `geometry2`, `kdl_parser`, `urdf`, `robot_state_publisher`) and their run-time closure (`depend`, `exec_depend`, `build_export_depend`, `buildtool_export_depend`, and the RMW implementations a `group_depend` names), with headers and CMake files so workspaces can be built on it; of the third-party prefixes only what that closure needs (OpenSSL, Eigen, Bullet, TinyXML-2, Graphviz's `dot` for `tf2_tools`) | `ros-jazzy-ros-base` |
| `ros2-jazzy-<date>-macos-arm64.tar.xz` | everything the build has: ros-base plus RViz, rqt, the demos, the image pipeline, OpenCV, Qt 5, PySide2, ... | `ros-jazzy-desktop` |
| desktop-full (later) | desktop plus the `perception` and `gazebo` add-ons (below; `ros-jazzy-desktop-full` is `desktop` + `perception` + `ros-gz-sim-demos` + `simulation`) | `ros-jazzy-desktop-full` |

`tools/rosbase.py` computes the ros-base file list from the build's own records
(`ws/build/<package>/install_manifest.txt`, `install.log` of the Python packages, the package's
`share/` and `opt/` directories, the colcon and ament index entries) and `tools/package.py --variant ros-base`
packages exactly those files: its relocation step fails if a file of the archive needs a library that was
left out. `variants/` holds the `package.xml` of `ros_core` and `ros_base` at the `ros2/variants` tag rosdistro
releases for the pinned release (`# ros2-variants:` in `ros2_macos.repos`; `tools/fetch_variants.sh` fetches
them: they are not in `ros2.repos`). ros-base has no demos (`demo_nodes_cpp` is in desktop on Ubuntu too).

Sizes of the `release-jazzy-20260618` build: ros-base 209 packages, 213 MB unpacked, 18 MB archive; desktop 403
packages, 831 MB unpacked, 80 MB archive.

Use one of the two prefixes, not both in one directory (each has its own `THIRD_PARTY_LICENSES.md`, rosdep
rules and `core.info`). Both carry the Python requirements they need, so an installer needs no checkout:

| In the archive | |
|---|---|
| `share/ros2_macos/requirements-runtime.txt` | this archive's run-time packages: `requirements-runtime.txt` for desktop, `requirements-ros-base.txt` for ros-base (the same pins; no OpenCV, matplotlib, pydot, ...) |
| `share/ros2_macos/requirements-dev-tools.txt` | colcon, vcstool, rosdep (below) |
| `share/ros2_macos/rosdep/` | the rosdep rules of the archive (below) |

## Development tools

`requirements-dev-tools.txt` is what Ubuntu's `ros-dev-tools` installs: `colcon-common-extensions`,
`colcon-mixin`, `vcstool`, `rosdep` (with `rosdistro`, `rospkg`), and `cmake` (on Ubuntu a dependency of ROS' own
packages), pinned like the other files and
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

The list has the prefix's yaml first, then one yaml for each add-on unpacked into the prefix, then the default rosdistro sources. Sourcing the prefix sets
`ROSDEP_SOURCE_PATH` to that directory (when it has the file, and a value of yours is kept), so `sudo rosdep init` and
`/etc/ros/rosdep` are not needed. Run the helper again after moving the prefix. `tools/rosdep_test.sh` tests this
on a sample workspace (CI runs it on both archives): `--simulate` lists only the pip key and the Homebrew key that
the prefix does not provide.

**Add-ons.** Each add-on archive has a yaml of its own, `share/ros2_macos/rosdep/addons/<name>.yaml` (it is in the add-on's
manifest: no two archives share a file, and `ros2-macos-addon remove` deletes it). `tools/package_addon.py` writes it from what the
archive really adds: its ROS packages; the keys of `tools/rosdep-keys/addons/<name>/<dep>.txt` for each third-party library it ships
(`libpcl-all-dev`, `libvtk9-dev`, `libflann-dev`, `libceres-dev`, `libzmq3-dev`, `libfreeimage-dev`, `libqt5-quick`, `qml-module-*`, ...); the vendor keys
(`gz-common5`, `gz-math7`, ... of `tools/rosdep-vendor-keys.txt`, only those rosdistro has) and the `python3-*` keys of the add-on's requirements
(`python3-transforms3d`, ...). **A key is listed only if a user's build can use what the add-on ships**: the packager fails unless
`opt/<dep>` has headers, a shared library (or, header-only, CMake or pkg-config files), so a static-only, header-less or build-only
dependency is not a key. Without the yaml `libpcl-all-dev`, `libflann-dev`, `libqhull`, `libomp-dev` and `suitesparse` would
install Homebrew's `pcl`, `flann`, ... next to the prefix's (with Homebrew's VTK, Qt and Boost), and `libvtk9-dev`, `libceres-dev`, `libzmq3-dev`
and `libfreeimage-dev` have no macOS rule at all, so `rosdep install` stops. Not listed on purpose, because no add-on ships them in a usable form:
`suitesparse` (Ceres is built without it), `libomp-dev` (the add-on's `libomp.dylib` is for PCL: a package that asks for `libomp-dev` gets Homebrew's `libomp`,
which is a second OpenMP runtime, see "The perception add-on"), `libboost-iostreams-dev` and the rest of what only an add-on's own build needed.
They resolve to Homebrew as before.

**After unpacking or removing an add-on, run `ros2-macos-rosdep-init` again**: the list names the add-on yaml files that were there, and rosdep
answers from the cache `rosdep update` made. If a yaml is gone and the list was not rewritten, `rosdep update` says `unable to process source`
and exits with 1 (the other sources are updated); if an add-on is new, its keys are not in the list yet. `ros2-macos-addon remove <name>` does
this itself when the list is this prefix's (`ros2-macos-rosdep-init --refresh`: rewrite the list, `rosdep update`; a failed update is a message).
`tools/rosdep_test.sh <prefix> <venv> desktop --addon <name>` (CI runs it for each add-on, `ci/addon-smoke.sh`) checks all this: every key of the
yaml resolves to nothing to install (`rosdep resolve`, not only `--simulate`, which skips some keys), the same keys do **not** resolve to nothing
with the default sources alone (so the check can fail), `suitesparse` and `libomp-dev` still go to Homebrew, a missing yaml, a rewritten list
and `ros2-macos-addon remove`.

`rosdep` 0.27 on Python 3 skips a `<depend>` on a key that resolves to Homebrew packages (it resolves it once per
dependency type and the lazy result is used up by the first); declare such keys with `<exec_depend>`/`<build_depend>`
until that is fixed upstream.

## CI and releases

`.github/workflows/build.yml` builds this branch on GitHub's Apple-silicon runner
(`macos-26`: 3 vCPU, 7 GB RAM, 6 h per job; GitHub documents 14 GB of disk, the Gazebo job's run 51653597223 of 2026-12-24 had about 90 GB free) for every push, every pull
request into the branch and every `release-*` tag. All the logic is in `ci/*.sh`, which
run the same way on any Mac with Homebrew and Xcode; `ci/build.sh` runs them all:

| Script | What it does |
|---|---|
| `ci/setup.sh` | `brew install` of `python@3.12`, `llvm`, `zstd` (for `deps/icons`) (those not yet installed), then `setup_venv.sh` |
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

**Releases.** Tag a commit of this branch `release-jazzy-<YYYYMMDD>[-<build>]`, where the
date is the `# ros2-release:` pin of `ros2_macos.repos` (the build fails if they differ; the
optional `-<build>` is for respins of the same upstream release). CI builds the tag and
publishes a GitHub release named after the upstream release, with
`ros2-jazzy-<YYYYMMDD>[-<build>]-macos-arm64.tar.xz`, `ros2-jazzy-ros-base-<YYYYMMDD>[-<build>]-macos-arm64.tar.xz`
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
| `pybind11_add_module(… SHARED)` links libpython (`pybind11::embed`) | `pybind11_modules_no_libpython.patch`: `MODULE` on macOS (point_cloud_transport_py, lttngpy) |
| PyKDL picks the first `python3` on `PATH` and registers an absolute `PYTHONPATH` | `build.sh` also sets `Python_EXECUTABLE`; `python_orocos_kdl_vendor_relative_hook.patch` |
| Third-party libraries come from Homebrew | built from source into `opt/<name>` (above), referenced through `@rpath` |
| Python entry points have the build venv's absolute shebang; `setup.*` try the build venv's Python first | shebangs rewritten to `#!/usr/bin/env python3`; the build Python cleared from `setup.*` |
| Qt plugins are found through Qt's compiled-in prefix | `ros2_macos_runtime` sets `QT_PLUGIN_PATH` to `opt/qt5/plugins` |
| CMake and pkg-config files carry build-machine paths | `package.py` rewrites them relative to the file (`${CMAKE_CURRENT_LIST_DIR}`, `${pcfiledir}`), and takes out the paths into the SDK of the Xcode it was built with (CMake refuses a target whose include directory does not exist, and a user's Xcode is elsewhere) |
| Workspaces built on the prefix rely on `DYLD_LIBRARY_PATH` too | an `ament_cmake_core` extras hook gives their installed binaries rpaths (`CMAKE_INSTALL_RPATH_USE_LINK_PATH` plus their own `lib/`) |

`tools/check_relocatable.py` fails on any absolute or unresolvable dependency,
non-relative rpath, Python runtime link, non-Python code linking a library that
needs the interpreter, bad signature, absolute path in a file used at run time, or path
into the build machine's SDK in a CMake or pkg-config file.
`tools/smoke_test.sh` runs the prefix under `sandbox-exec` with Homebrew (except
the venv's Python), the build tree and other ROS installs unreadable.

### Results (2026-12-14, `release-jazzy-20260618`, Python 3.12)

| | |
|---|---|
| Build | dependencies from source (Qt ≈ 5 min); then 403 packages (371 before the desktop additions), 0 failures, 16 min 41 s clean (MacBook Air M3, macOS 27.3, Xcode 27.1) |
| `check_relocatable.py` | 870 Mach-O files, 0 problems; 0 run-time or build-time files with build paths |
| `smoke_test.sh --gui --overlay`, prefix in a path with a space | 27/27 from the archive unpacked on the build machine (10 checks for the desktop packages); an earlier 15/15 on a second Mac (macOS 27.2.1, no Qt/OpenCV installed) predates the rqt load check and these |
| Size | prefix 657 MB, `.tar.zst` 81 MB (now `.tar.xz`, about 10% smaller) |

Checked: rclpy, `ros2` CLI, C++↔C++ and C++↔Python pub/sub, rosbag2 record/info,
tf2, rqt plugin discovery, loading and running rqt plugins (the C++ image_view; topic, bag,
plot, graph, console) with no error in their logs, PyKDL, cv_bridge (Python),
RViz rendering; the desktop packages (xacro expansion, image_transport's compressed/zstd/theora
encoders and a Theora decoder on an `image_publisher` stream, `image_proc::RectifyNode` in a component container,
`joy_node`, `teleop_twist_joy`, `depthimage_to_laserscan` and a `laser_filters` chain starting, `teleop_twist_keyboard`,
`vision_msgs`, `diagnostic_updater`, `angles` and `camera_calibration` importing); and a workspace built on the prefix (`tools/overlay`: custom
messages, C++ and Python nodes, cv_bridge/OpenCV in C++, an RViz plugin).

Not yet clean, reported only: `setup.sh`/`package.sh`/`*.ps1` keep the build
prefix as a default for POSIX sh and PowerShell (bash/zsh locate themselves).

## Add-ons

Big stacks ship as separate archives of the same release, built on top of that exact core
prefix and installed **into** it, like `apt install ros-jazzy-navigation2` adds files to
`/opt/ros/jazzy`. The core archive stays as it is.

| Add-on | Archive | Contents |
|---|---|---|
| `ros2_control` | `ros2-jazzy-ros2_control-<release>-macos-arm64.tar.xz` | ros2_control (controller_manager, hardware_interface with `mock_components`, ...) and the controllers of Ubuntu's `ros-jazzy-ros2-controllers` (27 packages), joint_state_publisher; required by `nav2` and `moveit`; see "The ros2_control add-on" |
| `nav2` | `ros2-jazzy-nav2-<release>-macos-arm64.tar.xz` | Nav2 (all packages but the Gazebo ones), `nav2_bringup`, BehaviorTree.CPP, bond, robot_localization, slam_toolbox, the TurtleBot 3/4 robot descriptions; **requires `ros2_control`**; see "The Nav2 add-on" |
| `moveit` | `ros2-jazzy-moveit-<release>-macos-arm64.tar.xz` | MoveIt 2.12.4 (`moveit_core`, `move_group`, the OMPL, Pilz, CHOMP and STOMP planners, KDL and cached IK, MoveIt Servo, MoveIt Py, the hybrid planner, the Setup Assistant, the RViz plugins), the Panda of `moveit_resources`, ruckig, warehouse_ros and 14 more packages it needs; FCL, OMPL, octomap, OSQP, Qhull and libccd built from source; **requires `ros2_control`**; see "The MoveIt add-on" |
| `gazebo` | `ros2-jazzy-gazebo-<release>-macos-arm64.tar.xz` | Gazebo Harmonic (the `gz_*_vendor` packages: Gazebo Sim with DART and Bullet physics, Ogre-next rendering on Metal, the Qt Quick GUI), `ros_gz` (`ros_gz_sim`, `ros_gz_bridge`, `ros_gz_image`, `ros_gz_interfaces`) and its message packages; see "The Gazebo add-on" |
| `perception` | `ros2-jazzy-perception-<release>-macos-arm64.tar.xz` | PCL 1.14 (every module of Ubuntu's `libpcl-dev`, shared) with VTK 9.1 (Cocoa/OpenGL, Qt 5 support), OpenMP (LLVM's runtime), FLANN and Qhull, and `perception_pcl` 2.6.6 (`pcl_conversions`, `pcl_ros`) with `pcl_msgs`; see "The perception add-on" |

**Archive names.** `ros2-<distro>-<addon>-<release>-macos-<arch>.tar.xz`, where `<release>` is the core's slug without the distro (`20260618`, `20260618-1` for a respin, the commit's 7 hex digits on a branch build): the add-on says which core it belongs to; checksums in `SHA256SUMS-<addon>-<release>.txt`. `ci/meta.sh --addon <name>` is the one place that builds the names.

**Install, check, remove.** An add-on archive has the same top directory as the core's, so
unpacking it next to the core puts its files into the core's `lib/`, `share/`, `include/` and
`opt/`. The core's own `setup.bash` finds them (the colcon and ament indexes just gain entries):

```bash
tar -xf ros2-jazzy-20260618-macos-arm64.tar.xz          # the core, once
tar -xf ros2-jazzy-nav2-20260618-macos-arm64.tar.xz     # into the same directory
source ros2-jazzy-20260618-macos-arm64/setup.bash
ros2-macos-addon list      # nav2   Nav2 1.3.14 ...   ok
ros2-macos-addon check     # exit status 1 unless every add-on matches this core and is complete
ros2-macos-addon remove nav2   # deletes exactly the files of share/ros2_macos_addons/nav2.files
```

rosdep: each add-on brings the keys it provides (`share/ros2_macos/rosdep/addons/<name>.yaml`); after unpacking, run
`ros2-macos-rosdep-init` again (`remove` does it itself), see "rosdep" above.

Also install the add-on's Python packages into the venv; the archive carries the list (`install.sh` does this itself):

```bash
~/ros2-venv/bin/pip install -r <prefix>/share/ros2_macos_addons/nav2.requirements.txt
```

An add-on that needs none beyond the core's (`gazebo`, `perception`) ships a list without packages. An add-on that requires another one
(below) needs that one's list as well: `install.sh` does all of it.

**What the rules are**, and where they are enforced:

- *An add-on only adds files.* `tools/package_addon.py` compares every path of the overlay and
  of its third-party prefixes with the core archive's file list and fails on a collision; it also
  hashes every core file before and after, so no step can have touched one. Libraries both the
  core and an add-on need (Boost, Eigen) are the core's, found through `opt/<name>`. **Add-ons are independent of each other, with one exception: an add-on
  can say that it requires another** (`addons/<name>/requires.txt`; `nav2` and `moveit` require `ros2_control`, the others require none). Two add-ons that do not
  require each other can be unpacked and removed alone, in any order, and the files of two add-ons never overlap (`ros2-macos-addon remove` deletes the
  manifest's files and nothing else). A library two add-ons need but the core does not has a name of its own in each (unless one requires the other, which
  then provides it):
  Gazebo's `opt/gz_zeromq` and `opt/gz_fmt` (Nav2's own is `opt/zeromq`; the `opt/fmt` of ros2_control is not shared with Gazebo), and the perception add-on's `opt/pcl_png` (libpng; Nav2 has `opt/png`) and `opt/pcl_boost` (Boost.Iostreams, which the core's Boost lacks), `opt/pcl_openmp` (same versions, separate files, each with its
  own `*_macos_dep` pseudo-package and licence texts).
- *An add-on may require another one.* `addons/<name>/requires.txt` lists the add-ons (one name per line; one level is what exists today, a chain works, a cycle
  or an unknown name fails with the names in the message: `tools/addon.py requires <name>`). The required add-on's archive is unpacked into the scratch core
  before the dependent one is built (`ci/addon-core.sh <core archive> <addon>`) and `tools/package_addon.py --require <name>=<archive>` treats its files as it treats
  the core's: never overwritten (a path in both archives is a collision that fails the packaging), hashed before and after, its libraries found there and not listed in the
  new add-on's manifest. The new add-on's `<name>.core` records `requires=<name>` and `requires_<name>_files_sha256=` (the hash of that add-on's manifest, as the core is
  recorded by its file list). `ros2-macos-addon list` and `check` say when a required add-on is missing or is not the one this one was built against; `remove <name>` refuses (and
  changes nothing) while an installed add-on requires it, and names that add-on; sourcing `setup.bash` warns for either. `install.sh --addon nav2` brings `ros2_control` by itself
  (said in its output, not recorded as your choice). *Not* affected: the core's files and `core.info`, `ros2-macos-addon`'s other rules, and the rule that add-ons only add files.
  Files an add-on needs *inside* a prefix of the core (Gazebo's Qt Quick modules: new files under the core's `opt/qt5`)
  are new files there like any other: a path the core has is still a collision.
- *Everything is relative to one prefix.* The add-on's Mach-O files get `@loader_path` rpaths
  exactly as the core's (`tools/package.py`), pointing into the same prefix.
- *An add-on is bound to its core.* The core records its slug (`<distro>-<YYYYMMDD>[-<build>]`
  or `<distro>-<commit>`, as in the archive name) and a hash of its file list in
  `share/ros2_macos_runtime/core.info`, with its variant (`desktop` or `ros-base`: add-ons are
  built on desktop and refuse ros-base by name); the add-on records them in
  `share/ros2_macos_addons/<name>.core`. `ros2-macos-addon check` compares them, and sourcing
  the core's `setup.bash` prints a warning for an add-on built for another core. Use the add-on
  of the release you have the core of.
- *Built the way a user would.* `ci/addon-*.sh` unpack the core archive into a path with a
  space, build the add-on's workspace as a colcon overlay on it (`addons/build.sh`), package it
  (`tools/package_addon.py`), and smoke-test from both archives unpacked into one directory
  with a space in it, in a fresh venv (`tools/smoke_test.sh --addon nav2` runs the core's
  checks, then `addons/nav2/smoke.sh`, in the same sandbox).

**Making an add-on**: `addons/<name>/` holds `addon.repos` (sources; entries marked
`# release-bot: follow-apt` follow Ubuntu's apt through the release bot), `deps.txt` and
`deps/<lib>/build.sh` (third-party libraries, built against the unpacked core by
`addons/build_deps.sh`), `patches/`, `ignore.txt` (packages not built), `colcon.meta`,
`requirements.txt`, `requires.txt` (the add-ons it requires), `requirements-build.txt` (build tools run from the build venv, pinned: `addons/build_deps.sh` and
`addons/build.sh` install it, the latter also those of the add-ons it requires), `pre_build.sh` (optional: run by `addons/build.sh` with the unpacked core before the colcon build, for what a prefix names next to itself in the archive's layout and `.deps/` does not have) and `smoke.sh`; plus a job like `addon-nav2` in `.github/workflows/build.yml` (an add-on that requires another one `needs:` its job and downloads its artifact).
A dependency prefix may carry `share/macos_dep.dsv` (lines `prepend-non-duplicate-if-exists;GDAL_DATA;share/gdal`: an
environment variable and a path inside the prefix; the packager makes them the prefix's colcon hook, relative to the
install prefix) and a `.merge-into-core` marker (a path such as `opt/qt5`: its files are added to that prefix of the core,
for the workspace build by `addons/build.sh` and in the archive by `tools/package_addon.py`, instead of an `opt/<name>` of
their own). Everything generic is in `addons/*.sh`, `tools/package_addon.py`, `tools/addon.py` and `ci/addon-*.sh`.

### The ros2_control add-on

ros2_control and the controllers of Ubuntu's `ros-jazzy-ros2-controllers` 4.43.1. It was part of the Nav2 add-on; it is its own archive now because MoveIt needs the same
packages (`moveit_ros_control_interface`, `moveit_simple_controller_manager` execute on `joint_trajectory_controller`), and so that a user of
one of the two does not get the other's 270 MB. **`nav2` and `moveit` require it** (`addons/<name>/requires.txt`).

`addons/ros2_control/addon.repos` pins what Ubuntu's apt has for jazzy (`# release-bot: follow-apt`, 14 repositories): **ros2_control** 4.50.0
(controller_manager, controller_interface, hardware_interface with `mock_components`, controller_manager_msgs, joint_limits, transmission_interface,
ros2controlcli, rqt_controller_manager), **ros2_controllers** 4.43.1, and what they need: realtime_tools, control_msgs 5.11.0, control_toolbox 4.11.1,
generate_parameter_library (with parameter_traits), rsl 1.3.0, pal_statistics 2.8.2, cpp_polyfills 1.3.2 (tl_expected, tcb_span), ros2_control_cmake 0.4.0,
backward_ros 1.0.8, joint_state_publisher and joint_state_publisher_gui 2.4.3 (the GUI works with PySide2), and, new with this add-on, kinematics_interface 1.7.3
(`admittance_controller`) and ackermann_msgs 2.0.2 (`tricycle_controller`). 55 ROS packages, 4334 files, archive 4.0 MB. The versions are the ones the
Nav2 add-on had (`realtime_tools` 3.14.1 and `generate_parameter_library` 0.7.7; apt has moved on to 3.15.0 and 0.7.8: the release bot bumps them with the next run).

**Every package the `ros-jazzy-ros2-controllers` metapackage depends on is built** (28: `ackermann_steering_controller`, `admittance_controller`, `battery_state_broadcaster`, `bicycle_steering_controller`, `chained_filter_controller`, `diff_drive_controller`, `effort_controllers`, `force_torque_sensor_broadcaster`, `forward_command_controller`, `gpio_controllers`, `gps_sensor_broadcaster`, `gripper_controllers`, `imu_sensor_broadcaster`, `joint_state_broadcaster`, `joint_trajectory_controller`, `magnetometer_broadcaster`, `mecanum_drive_controller`, `omni_wheel_drive_controller`, `parallel_gripper_controller`, `pid_controller`, `pose_broadcaster`, `position_controllers`, `range_sensor_broadcaster`, `state_interfaces_broadcaster`, `steering_controllers_library`, `tricycle_controller`, `tricycle_steering_controller`, `velocity_controllers`; `ros2_controllers_test_nodes`, which the metapackage does not name, is built too). Not built (`addons/ros2_control/ignore.txt`): `kinematics_interface_pinocchio` (needs Pinocchio and its dependencies, heavy libraries nothing else here uses), `motion_primitives_controllers` (not in the
metapackage, not released for jazzy) and `rqt_joint_trajectory_controller` (needs `rospkg`; not in the metapackage); ros2_control's test packages.
Python packages for running it: `addons/ros2_control/requirements.txt` (`filelock`, `graphviz`); building it needs `addons/ros2_control/requirements-build.txt`
(`jinja2` and `typeguard`: generate_parameter_library's generator runs while compiling, also in workspaces of your own that use it).

Third-party libraries (`addons/ros2_control/deps/`): {fmt} 9.1.0 (`opt/fmt`; controller_interface, controller_manager, hardware_interface, control_toolbox) and tl::expected 1.1.0 (`opt/expected`; RSL and control_toolbox, as the CMake package
`tl-expected` which Ubuntu's libexpected-dev provides), both MIT/CC0, a few seconds each. Boost and Eigen are the core's.

ros2_control on macOS: realtime_tools already has macOS code paths in jazzy (`SCHED_FIFO` through `pthread_setschedparam`, which works
unprivileged here: "Successful set up FIFO RT scheduling policy with priority 50"; memory locking and CPU affinity are reported as unsupported
and the controller manager goes on), so nothing needed patching for it. Patches (`addons/ros2_control/patches/`):

| Patch | Why |
|---|---|
| `backward_ros_apple_linker` | backward_ros's CMake hook put `-Wl,--no-as-needed ... -Wl,--as-needed` into every executable of every package that finds it; Apple's linker rejects those (even CMake's FindThreads check in `nav2_route`). **It also put the library paths in unquoted**: with the library in a core prefix whose path has a space (which this repository's smoke tests use), `find_package(Threads)` of any package that finds backward_ros failed. Spaces are escaped now (so a user's workspace on such a prefix works as well) |
| `pal_statistics_find_boost_on_apple` | `pal_statistics`' public headers include Boost (`boost/bimap.hpp`, `boost/lockfree/queue.hpp`); its CMakeLists finds Boost on Windows only and relies on `/usr/include` elsewhere. Found through CMake on macOS too (the prefix's `opt/boost`) |
| `kinematics_interface_kdl_no_sign_conversion` | `-Werror` with `-Wconversion` (which includes `-Wsign-conversion` on Apple Clang, not on GCC) stopped `kinematics_interface_kdl` on an `int`/`size_t` comparison; the flag is not passed for it |

Smoke checks (`addons/ros2_control/smoke.sh`): the add-on and its packages; every controller plugin of the 26 packages is registered with pluginlib and its library loads; `controller_manager` with mock hardware
(a URDF with `mock_components/GenericSystem`) loads and activates `joint_state_broadcaster` and `diff_drive_controller`, a stamped `cmd_vel` makes `/joint_states` move; a mock two-joint arm with
`joint_trajectory_controller` follows a `FollowJointTrajectory` goal and ends at it; `rqt_controller_manager` loads under PySide2; `joint_state_publisher_gui` starts under PySide2.
Results (built from scratch at one commit, then `ci/addon-smoke.sh ros2_control` on the core and the add-on in a path with a space, then `tools/rosdep_test.sh`): **43 passed, 0 failed, 0 skipped.**
Build on a 10-core Mac shared with other jobs (3 colcon workers): the two libraries 6 s, the workspace 191 s, packaging 62 s, the smoke test 291 s.

### The Nav2 add-on

`addons/nav2/addon.repos` pins what Ubuntu's apt has for jazzy (the release bot follows it, 8 repositories):

- **Nav2**: navigation2 1.3.14 (every package but `nav2_system_tests`), BehaviorTree.CPP 4.11.0, bond_core 4.2.0 (bond, bondcpp,
  bondpy, smclib), robot_localization 3.8.4, slam_toolbox 2.8.5 (with karto_sdk), geographic_msgs 1.0.6, backward_ros 1.0.8,
  tf_transformations 1.1.1.
- **ros2_control**, `diff_drive_controller` and `joint_state_broadcaster` (what `nav2_bringup` names): the `ros2_control` add-on's (see "The ros2_control add-on"); Nav2 **requires** it and is built on it.
- **Robot descriptions and tools**: joint_state_publisher and joint_state_publisher_gui 2.4.3 (the GUI works with PySide2),
  nav2_minimal_tb4_description and nav2_minimal_tb3_sim 1.0.1.

56 ROS packages (and 10 `*_macos_dep` pseudo-packages for the libraries below), 6839 files, archive 18.8 MB (it was 24.8 MB with ros2_control inside, which is now its own 4.0 MB archive; the core's is unchanged) (`ros2-macos-addon list` shows `Nav2 1.3.14`). It needs the Python packages of `addons/nav2/requirements.txt`
(`transforms3d`) in the venv; `filelock` and `graphviz` are the ros2_control add-on's next to `requirements-runtime.txt`; *building* it needs the build requirements of `ros2_control` too (`jinja2` and `typeguard` for generate_parameter_library's generator, also for
workspaces of your own that use it).

Left out: `nav2_system_tests`; `nav2_minimal_tb4_sim` and the Gazebo half of the TurtleBot 3 package (`nav2_minimal_tb3_sim` is installed for its URDF and
meshes; its Gazebo launch files need `ros_gz`, which is the Gazebo add-on's); `ros_gz_*` and `sdformat_urdf` (hardware_interface exec-depends on it for SDF
robot descriptions; it pulls sdformat and Gazebo): the Gazebo add-on's; ros2_control's test packages; `geodesy` (needs pyproj;
`robot_localization` needs only `geographic_msgs`). Of `nav2_bringup`'s launch files `bringup_launch.py`, `localization_launch.py`, `navigation_launch.py`,
`slam_launch.py`, `rviz_launch.py`, **`tb3_loopback_simulation.launch.py` and `tb4_loopback_simulation.launch.py`** (a whole simulated robot without
Gazebo; publish an initial pose, as RViz's "2D Pose Estimate" does) work; `tb3_simulation_launch.py`, `tb4_simulation_launch.py`,
`cloned_multi_tb3_simulation_launch.py` and `unique_multi_tb3_simulation_launch.py` need `ros_gz`, which the Gazebo add-on has (Nav2 does not depend on it, and it does not depend on Nav2; running these launch files with both is **not tested**).

Third-party libraries, from source into `.deps/<name>` (`addons/nav2/deps/<name>/build.sh`) and shipped as `opt/<name>`,
Ubuntu 24.04's versions unless noted. Build times: 10 cores, against the unpacked core.

| | Version | Shipped | Build | Used by |
|---|---|---|---|---|
| libpng | 1.6.43 | 0.6 MB | 1 s | GraphicsMagick (PNG maps); not on the task's list |
| GraphicsMagick (Magick++) | 1.3.42 | 3.5 MB | 19 s | `nav2_map_server`. PGM/PBM/PPM, BMP, TGA and PNG; no JPEG, TIFF or other delegates |
| libzmq, cppzmq | 4.3.5, 4.10.0 | 1.0 MB | 9 s | BehaviorTree.CPP's Groot2 publisher; no CURVE (libsodium) |
| xtl, xsimd, xtensor | 0.7.7, 12.1.1, 0.25.0 | 4.4 MB | 2 s | `nav2_mppi_controller` (headers; xtensor without its own xsimd option, which asks for xsimd 11) |
| nanoflann | 1.5.4 | 0.1 MB | 1 s | `nav2_route` |
| nlohmann/json | 3.11.3 | 1.0 MB | 1 s | `nav2_route`, `nav2_smac_planner` |
| GeographicLib | 2.3 | 2.5 MB | 5 s | `robot_localization` |
| oneTBB | 2021.11.0 | 2.2 MB | 4 s | karto_sdk / `slam_toolbox`; not on the task's list |
| Ceres Solver | 2.2.0 | 9.1 MB | 42 s | `nav2_constrained_smoother`, `slam_toolbox`; sparse algebra from Apple's Accelerate (`ACCELERATE_SPARSE`) and Eigen (`EIGEN_SPARSE`), LAPACK from Accelerate, miniglog instead of glog+gflags. **No SuiteSparse**: its CHOLMOD supernodal code is GPL and nothing GPL is shipped |
| OMPL | 1.7.0 | 17.1 MB | 38 s | `nav2_smac_planner`; the version of ROS jazzy's `ompl` package (Ubuntu's own is 1.5.2). The MoveIt add-on has a copy of its own (`opt/moveit_ompl`), see "The MoveIt add-on" |

Boost (1.83.0) and Eigen are the core's (`opt/boost`, `opt/eigen`): OMPL, `slam_toolbox` and `robot_localization` link
the core's `libboost_*.dylib`. The SDK's sqlite, zlib and libuuid (`uuid_generate_random` is in libSystem) are used as they are.

Patches (`addons/nav2/patches/`; `backward_ros_apple_linker` and `pal_statistics_find_boost_on_apple` are the ros2_control add-on's now; the first four come from the user's macOS/iOS tree, checked against jazzy's sources):

| Patch | Why |
|---|---|
| `nav2_util_apple_realtime_priority` | `setSoftRealTimePriority()` called `sched_setscheduler`, which Apple platforms lack: `pthread_setschedparam` on the calling thread |
| `nav2_werror_gcc_only` | `nav2_package()` and `nav2_rviz_plugins` compile with `-Werror -Wextra`; Apple Clang warns about more (unused parameters in `nav2_smac_planner`, an override not marked `override` in RViz's headers). `-Werror` with GCC only, as Nav2 is developed |
| `nav2_route_template_keyword` | `node->template create_client<SrvT>`: Clang requires `template` on a call through a dependent type |
| `nav2_rviz_plugins_undefined_methods` | `CostmapCostTool::updateAutoDeactivate()` and `DockingPanel::onStartup()` were declared and one connected, never defined; a Linux shared library leaves that to run time, a Mac one does not link. Defined empty, which is what they did |
| `nav2_behavior_tree_template_keyword` | the same `template` keyword, for `blackboard->template set<std::chrono::milliseconds>(...)` in `bt_action_server_impl.hpp` (jazzy only; the iOS tree is a newer snapshot) |
| `nav2_mppi_controller_apple_clang` | `CMAKE_CXX_COMPILER_ID STREQUAL "Clang"` is false for Apple's Clang (`AppleClang`), so GCC's `-fconcepts` was passed to it |
| `nav2_smac_planner_unused_omp_header` | `a_star.cpp` includes `<omp.h>` and uses nothing from it; Apple Clang has no OpenMP, and a libomp is not worth shipping for an unused include |
| `slam_toolbox_no_suitesparse`, `nav2_constrained_smoother_no_suitesparse` | `find_package(Ceres COMPONENTS SuiteSparse)`, `find_package(CHOLMOD)` and `find_package(CSparse)` (neither CHOLMOD nor CXSparse is used directly): this add-on ships no SuiteSparse, because CHOLMOD's supernodal code is GPL. Ceres still finds a sparse library (Accelerate or Eigen) |
| `slam_toolbox_ceres_sparse_library` | `ceres_solver.cpp` hard-coded `SUITE_SPARSE` and `dynamic_sparsity = true`. Now: SuiteSparse if this Ceres has it (`IsSparseLinearAlgebraLibraryTypeAvailable`, so Linux behaves as upstream), else **`EIGEN_SPARSE` with dynamic sparsity**. On Cartographer's public 2D backpack bag (`addons/nav2/bench/`) the 16 loop-closure solves took 3.7 ms on average with that, 5.0 ms with `ACCELERATE_SPARSE` (which Ceres cannot combine with dynamic sparsity), and both draw the same floor plan. New parameters `ceres_sparse_library` (`AUTO`, `SUITE_SPARSE`, `EIGEN_SPARSE`, `ACCELERATE_SPARSE`) and `ceres_dynamic_sparsity` (`AUTO`, `true`, `false`) override it |
| `nav2_mppi_controller_savitzky_golay_sum` | **MPPI threw `std::bad_alloc` on its first control computation**: `xt::sum(data * filter, {0}, immediate)` of a 1-D array fails with `std::bad_array_new_length` under xtensor 0.25.0 and libc++ (with and without xsimd; a negative size reaches `posix_memalign`), where it works with libstdc++. Summing over all axes is the same thing for a 1-D array. Found by the TB4 loopback goal; the planners and the lifecycle bring-up never call the controller |
| `nav2_bringup_quote_xacro_path` | `Command(['xacro', ' ', path])` splits the command at spaces: a prefix in a path with a space (this smoke test's) made `tb4_loopback_simulation.launch.py` fail with "expected exactly one input file". The path is quoted (also in `tb4_simulation_launch.py`) |
| `slam_toolbox_no_pkgconfig_g2o` | `find_package(PkgConfig REQUIRED)` and `find_package(G2O REQUIRED)`, neither used (there is no `pkg-config` on macOS, and no g2o on Ubuntu's dependency list either) |

Licences. Every `opt/<name>` of the add-on carries its texts in `opt/<name>/share/licenses/<name>/` (the core's Boost in
`opt/boost/share/licenses/boost/`); `tools/package_addon.py` fails on one without, and the smoke test checks it:
Boost BSL-1.0; libpng (libpng licence v2); GraphicsMagick (its `Copyright.txt`: MIT-like); libzmq MPL-2.0 and cppzmq MIT; xtl, xsimd, xtensor BSD-3-Clause;
nanoflann BSD-2/3-style; nlohmann/json MIT; GeographicLib MIT; oneTBB Apache-2.0; Ceres BSD-3-Clause; OMPL BSD-3-Clause. No GPL code: no SuiteSparse (the smoke test
checks that no library of the add-on is, or links, CHOLMOD, SPQR, CXSparse or UMFPACK). The ROS packages (their `package.xml` `<license>` tags) are Apache-2.0 (49), BSD-3-Clause/BSD (26), MIT (5), BSL-1.0 (`tcb_span`), CC0-1.0 (`tl_expected`), MPL-1.1 (`smclib`), and LGPL (`slam_toolbox`, `nav2_amcl`).

`addons/build.sh` links the overlay with **`-Wl,-dead_strip_dylibs`**, Apple's `--as-needed` (Ubuntu's gcc passes `--as-needed`; Apple's linker keeps every
library it is given): Nav2 packages link all libraries `nav2_costmap_2d` exports, including `layers`, which is a *plugin* library. Kept as a dependency it is loaded at start-up, its
plugins register with the wrong class loader, and in a composed container (the default of `bringup_launch.py` and the loopback launch files) pluginlib failed with "no factory exists for
nav2_costmap_2d::VoxelLayer" when configuring the costmaps. A workspace of your own that loads plugins into component containers needs the same flag.

The iOS tree's `behaviortree_cpp_without_examples` is not a patch here: `addons/nav2/colcon.meta` passes
`-DBTCPP_EXAMPLES=OFF -DBTCPP_BUILD_TOOLS=OFF` to that package (a per-package `cmake-args` entry is appended to
the global ones, unlike a second `--cmake-args`). Its Groot2 link stays: libzmq is a dependency above. BehaviorTree.CPP's
own vendored cppzmq, JSON and tinyxml2 are used; the ZeroMQ prefix serves libzmq. `addons/build.sh` also puts the add-on's
`.deps/*/include` on `CPATH` while it builds: `nav2_route` includes `<nanoflann.hpp>` and `<nlohmann/json.hpp>` without
finding them through CMake, expecting `/usr/include` (a workspace that includes `nav2_route`'s headers needs the same).

Results (2026-12-14, a fresh clone, 10 cores, M3 MacBook Air; the core is `jazzy-<commit>`): core `.tar.zst` 91 MB (now `.tar.xz`, about 10% smaller) (it grew by the
real Boost, 180 MB unpacked), add-on `.tar.zst` 24.8 MB (now `.tar.xz`, about 10% smaller) (9998 files, 82 ROS packages + 12 `*_macos_dep`); unpacking the core takes 5 s; the add-on's
libraries 141 s, its colcon overlay 415 s (clean), packaging 48 s; `check_relocatable` on core + add-on: 1214 Mach-O files, 0 problems, 0 run-time files
with build paths, and the packaging step verified that all 60410 core files are unchanged. Smoke test from both archives unpacked into a path with a space,
fresh venv: 26 core checks + 38 add-on checks (64; 65 with `--gui`), all green.

The smoke checks (`addons/nav2/smoke.sh`) run, in the core's sandbox and without `DYLD_*`: `ros2-macos-addon`;
`nav2_map_server` publishing `/map` from a PGM and from a PNG; `nav2_bringup`'s own `navigation_launch.py` with its
own `nav2_params.yaml` (MPPI controller, route, docking, bt_navigator with all of Nav2's BT plugins ...) activated
by its lifecycle manager over a static map, static TF and a fake `/odom`, then `ros2 action send_goal
/compute_path_to_pose` with NavFn, SmacPlannerHybrid (OMPL) and SmacPlanner2D, and `/smooth_path` with the Ceres-based
constrained smoother; `robot_localization`'s EKF fusing an odometry; slam_toolbox, AMCL and the costmap node starting;
every `nav2_*_bt_node` library loading; and, with `--gui`, `rviz2 -d nav2_default_view.rviz` creating Nav2's panels.
With ros2_control (the Nav2 smoke checks that it is there; the ros2_control checks are the ros2_control add-on's): `controller_manager` with mock hardware (a URDF with `mock_components/GenericSystem`, published by robot_state_publisher) loads and activates
`joint_state_broadcaster` and `diff_drive_controller` (`ros2 control list_controllers` shows both active), and a stamped `cmd_vel` makes `/joint_states` move;
the ros2_control libraries load; `rqt_controller_manager` loads under PySide2; `joint_state_publisher_gui` starts under PySide2; `tb4_loopback_simulation.launch.py` and
`tb3_loopback_simulation.launch.py` (headless, composed, with MPPI) come up, take an initial pose, and a `NavigateToPose` goal succeeds.

### The MoveIt add-on

MoveIt 2.12.4 (Ubuntu's `ros-jazzy-moveit`), scripts only, every input pinned: `addons/moveit/addon.repos` (`# release-bot: follow-apt`, 19 repositories), `deps/<name>/build.sh` for the
third-party libraries (pinned by sha256), `patches/`. **Requires `ros2_control`** (`joint_trajectory_controller` runs the trajectories; unpack that archive first: `install.sh --addon moveit` does it).
54 ROS packages, 6826 files, about 145 MB unpacked, archive 13.6 MB; `ros2-macos-addon list` shows `MoveIt 2.12.4`.

**Contents** (what Ubuntu's `ros-jazzy-moveit` brings that the core and `ros2_control` do not have, checked against Ubuntu's package index; and the other packages Ubuntu builds from the moveit2
repository except the test-only ones):

- **moveit2** 2.12.4: `moveit_core`, `moveit_common`, `moveit_msgs`'s consumers `moveit_ros_*` (planning, planning_interface, move_group, warehouse, visualization, perception, occupancy_map_monitor,
  robot_interaction, benchmarks, manipulation, moveit_cpp, hybrid_planning), `moveit_kinematics` (KDL, cached IK, `srv` and IKFast plugins), `moveit_planners` (OMPL, Pilz industrial motion planner, CHOMP, STOMP), `moveit_plugins`
  (`moveit_simple_controller_manager`, `moveit_ros_control_interface`), `moveit_servo`, `moveit_py`, `moveit_setup_assistant` (and the `moveit_setup_*` packages it loads), `moveit_runtime` and the other metapackages.
- **Dependencies**: moveit_msgs 2.6.0, srdfdom 2.0.7, geometric_shapes 2.3.4, eigen_stl_containers 1.1.0, random_numbers 2.0.5, object_recognition_msgs 2.0.0, octomap_msgs 2.0.1, ruckig 0.9.2, osqp_vendor 0.2.0, stomp 0.1.2 (with
  ros_industrial_cmake_boilerplate 0.7.5), warehouse_ros 2.0.9, warehouse_ros_sqlite 1.0.9, urdfdom_py (`urdf_parser_py`) 1.2.1, launch_param_builder 0.1.1, topic_tools 1.3.4, py_binding_tools 2.1.4.
- **moveit_resources** 3.1.0: `moveit_resources_panda_description` and `moveit_resources_panda_moveit_config` only (what MoveIt's own tutorials and the smoke test use). Left out: PR2 (48 MB), Fanuc, the dual-arm Panda and the metapackage.

**Left out, and why.** `moveit_setup_simulation` (the Setup Assistant's Gazebo step; Ubuntu's `ros-jazzy-moveit-setup-assistant` does not contain it either), the test-only packages (`pilz_industrial_motion_planner_testutils`,
the PRBT test configurations, `moveit_ros/tests`). Nothing of Ubuntu's `ros-jazzy-moveit` is missing.

**Depth cameras.** Both octomap updaters are in: from point clouds (`PointCloudOctomapUpdater`, on the CPU) and from depth images (`DepthImageOctomapUpdater`). The latter uses `mesh_filter`, which draws the robot with OpenGL to take it out of the image.
Upstream opens a hidden window for that through FreeGLUT, which needs X11 on macOS. Here (`moveit_ros_perception_cgl_optional_openmp`) it makes a windowless CGL context instead, OpenGL 2.1 of the system, without FreeGLUT, GLEW or X11; the shaders and the
drawing are upstream's, unchanged. Upstream's own `mesh_filter_test` (disabled there; 24 cases, every pixel against a computed ground truth, `float` and 16-bit images) passes; it was run by hand, the smoke test has an end-to-end check with `move_group`. Apple has
deprecated OpenGL but still ships it; without any OpenGL renderer `move_group` ends with "Unable to create an OpenGL context" when a depth-image updater is configured, and only then.
Two things in MoveIt 2.12.4 itself, the same on Ubuntu and left as they are: `near_clipping_plane_distance`, `far_clipping_plane_distance`, `shadow_threshold`, `padding_scale` and `padding_offset` of a `DepthImageOctomapUpdater` **have no effect**
(the updater hands them to the filter before it reads the parameters: 0.3 m, 5 m, 0.04 m, 0 and 0.02 m always apply); and `move_group` always runs in its debug mode, so the filtered image topic carries each image twice, as `32FC1` and as `16UC1`.

**OpenMP.** Only `moveit_ros_perception` and `moveit_planners_ompl` ask for OpenMP (`find_package(OpenMP REQUIRED)`), and the only `#pragma omp` in the whole moveit2 repository is an `omp sections` in
`lazy_free_space_updater.cpp` that is outside a `parallel` region (it runs on one thread with or without OpenMP); in `shape_mask.cpp` it is commented out; `ompl_interface` only links the flags. So MoveIt is **built without OpenMP**
(`moveit_ros_perception_cgl_optional_openmp`, `moveit_planners_ompl_optional_openmp`): there is no runtime cost, because there is no parallel region, and nothing for a user to get wrong:
the perception add-on has LLVM's `libomp`, and a process that loads both that and a second OpenMP runtime aborts ("OMP: Error #15"); this add-on links none (the smoke test checks that no library of it links an OpenMP runtime).

**Third-party libraries**, from source into `.deps/moveit_<name>` (`addons/moveit/deps/`) and shipped as `opt/moveit_<name>`; every name starts with `moveit_` so that no other add-on's copy (`opt/ompl` of Nav2, `opt/fcl` and `opt/libccd`
of Gazebo, `opt/qhull` of perception) shares a file with it, and each add-on's libraries load their own copy:

| | Version | Used by |
|---|---|---|
| Boost.Iostreams, Boost.Random (`opt/moveit_boost`) | 1.83.0 (the core's version; the core's Boost has neither) | `moveit_ros_planning` (warehouse), `random_numbers`; `Boost::iostreams` and `Boost::random` CMake targets |
| Qhull (`opt/moveit_qhull`) | 2020.2 | `geometric_shapes` (convex hulls) |
| libccd (`opt/moveit_libccd`) | 2.1 | FCL |
| octomap (`opt/moveit_octomap`) | 1.9.8 | `moveit_core`, FCL, `octomap_msgs` |
| FCL (`opt/moveit_fcl`) | 0.7.0, with octomap | `moveit_core` collision checking |
| OMPL (`opt/moveit_ompl`) | 1.7.0 (ROS jazzy's `ompl` package) | `moveit_planners_ompl` |
| OSQP and QDLDL (`opt/moveit_osqp`) | 0.6.2 | `moveit_core`'s online signal smoothing (`osqp::osqp`, through `osqp_vendor`) |

A workspace that does `find_package(ompl)`, `find_package(fcl)` or `find_package(octomap)` finds them in the add-on's prefixes (`CMAKE_PREFIX_PATH` has them: the smoke test builds a user workspace that does, and checks
that nothing is found in Homebrew). What happens with Nav2's `opt/ompl` and Gazebo's `opt/fcl` and `opt/libccd` installed as well: see "Combined prefix" below.

**Licences.** Everything is BSD, MIT or Apache-2.0 apart from what `share/licenses/moveit/NOTES.md` of the archive (`addons/moveit/LICENSE-NOTES.md`) lists: the **LGPL-2.1+** KDL-derived solver
(`chainiksolver_vel_mimic_svd` in `libmoveit_kdl_kinematics_plugin`, a plugin library loaded at run time), the **Apache-2.0** Panda meshes whose `package.xml` says BSD, the Apache-2.0 IKFast template (no generated solver is shipped),
and ruckig's MIT licence file (which upstream does not install). **Nothing GPL**: octomap's GPL-2.0 `octovis` and libccd's LGPL test suite are not built. Each `opt/moveit_*` has its licence texts and an `INFO` (checked by `tools/package_addon.py`), and
the libraries are in `THIRD_PARTY_LICENSES-moveit.md`.

**Combined prefix.** `ci/addon-smoke.sh moveit,nav2,gazebo,perception` unpacks the core, `ros2_control` and the four add-ons into one prefix (a path with a space), runs the core's checks once and the smoke
test of every add-on, then `tools/rosdep_test.sh` with all of them (**152 passed, 0 failed, 1 skipped**, the skip being the MoveItPy exit below); `tools/addon_combination_test.sh` checks that no file is in two archives, that removing
`ros2_control` is refused while Nav2 or MoveIt is there (and changes nothing), that removing the others in any allowed order leaves the rest complete, and that removing all of them gives the core's files again.
What the third-party copies do when several add-ons are there: Nav2 ships `opt/ompl` and MoveIt `opt/moveit_ompl` (both OMPL 1.7.0), Gazebo `opt/fcl` and `opt/libccd` and MoveIt `opt/moveit_fcl` and `opt/moveit_libccd` (FCL 0.7.0, libccd 2.1), perception `opt/qhull`
and MoveIt `opt/moveit_qhull` (2020.2). They are different files with different install names, so each add-on's libraries resolve their own through their `@rpath` (checked with `otool -l` on every image of the prefix) and nothing
is shared or overwritten. `find_package(ompl)` / `find_package(fcl)` of a user workspace find *one* of them, whichever comes first on `CMAKE_PREFIX_PATH`; they are the same version, so the user's build works either way
(the smoke test builds `moveit_user` in the combined prefix: `fcl` and `octomap` came from `opt/moveit_*`, `ompl` from Nav2's `opt/ompl`; with MoveIt alone all three are MoveIt's; none is ever Homebrew's). A process that loads
libraries of two add-ons does load **two copies of the same version** of such a library (FCL: Gazebo's and MoveIt's, checked: `dlopen` of MoveIt libraries, a Gazebo DART library, a Nav2 library and a PCL library in one process; the check fails on two *versions* of one
library). Each image binds to its own copy (macOS two-level namespaces), so the copies do not clash; the cost is disk and memory, and that C++ objects of one copy (an `fcl::CollisionObject`) must not be handed to code linked against the other
(none of the add-ons does). To have a single copy the add-ons would have to share one `opt/` library (a requirement between add-ons): not done, so that every add-on works with the core alone.

**Patches** (`addons/moveit/patches/`):

| Patch | Why |
|---|---|
| `srdfdom_find_boost_headers`, `geometric_shapes_link_boost_headers`, `warehouse_ros_link_boost_headers` | public headers include Boost, which Ubuntu finds in `/usr/include`; here it is the core's `opt/boost` (the `Boost::headers` target) |
| `moveit_core_bullet_include_dir` | `#include <bullet/btBulletCollisionCommon.h>`: the core's Bullet has its headers in `include/bullet`, so its parent is added |
| `moveit_ros_perception_cgl_optional_openmp` | `mesh_filter` with a windowless CGL context instead of FreeGLUT, GLEW and X11 (see "Depth cameras"); OpenMP only where it exists; `moveit_semantic_world` links OpenCV, which it used through a transitive dependency |
| `moveit_planners_ompl_optional_openmp`, `moveit_ros_occupancy_map_monitor_no_x11` | OpenMP and X11 only where they exist |
| `moveit_ros_link_fmt_target` | `target_link_libraries(... fmt)` is a library *name* that Linux finds in `/usr/lib`; `fmt::fmt` is the CMake target |
| `pilz_industrial_motion_planner_link_limits` | a Linux shared library may leave symbols undefined, a macOS one may not: `joint_limits_common` is linked where it is used |
| `moveit_py_utils_macos_link_and_includes` | Python extension modules are linked with `-undefined dynamic_lookup` as Python's own are, and the build machine's Python include path no longer lands in an installed CMake file (`check_relocatable` found it) |
| `moveit_py_join_executor_thread` | **MoveItPy crashed (SIGSEGV in `~CallbackGroup`) at the end of every script**: it spun its node on a detached thread and destroyed the node while the thread was still inside the executor; the thread is joined first |
| `osqp_vendor_find_osqp` | `osqp_vendor` cloned OSQP from GitHub with an ExternalProject at build time; it now finds the add-on's own `opt/moveit_osqp` |

**Known issue: MoveItPy at exit.** A Python script that uses `MoveItPy` and then ends normally gets SIGSEGV while Python finalizes the `moveit` modules (after all its work is done and its output printed): the crash reports show
`~MoveItCpp` -> `~TrajectoryExecutionManager` -> `~Node` -> `~CallbackGroup` freeing memory of a plugin library that was unloaded first. `moveit_py_join_executor_thread` removed one cause (the node was destroyed under its spinning thread) but not this one.
`move_group`, and `rviz2` and `static_transform_publisher` of the core, also segfault or abort when they are stopped with SIGTERM during the same kind of teardown (macOS may then say that the program quit unexpectedly), so it is a general rclcpp/plugin-unloading order problem, not one of this add-on's alone. Use `os._exit(0)` after flushing, or
`rclpy`'s shutdown and a process that is ended by the caller. The smoke test does that and reports a SKIP with this text; it is not hidden.

**Build time and CI.** From scratch on a 10-core Mac that other jobs were using (load 5 to 15; 3 colcon workers with 2 compile jobs each, `nice`, so about 6 busy cores): the seven libraries 145 s, the workspace 562 s, packaging 63 s,
the smoke test 471 s (the `ros2_control` add-on: 6 s, 191 s, 62 s, 291 s; Nav2: 227 s, 433 s, 73 s, 373 s). The `addon-moveit` job (`.github/workflows/build.yml`) has 3 cores on a hosted runner, half of what these builds used,
so the compile steps take at most twice as long: **estimated 5 minutes for the libraries (none when `.deps` comes from the cache, keyed by `ci/key.sh`), 20 minutes for the workspace, 2 for packaging, 10 to 15 for the smoke test (much of it is waiting for
nodes, which does not scale with cores), and about 5 for setup and the downloads of the core and `ros2_control` archives: 45 to 60 minutes in all, against the 350 the job may use.** The runner's disk (about 14 GB) holds
the core and `ros2_control` unpacked (about 1 GB), `.deps/moveit_*` (30 MB), the workspace (0.8 GB) and the archives, well inside it. This is an estimate: **the CI job cannot be run here** (there is no runner and `origin` is fetch-only);
each of its steps was run, in order, with the same scripts.

**A workspace of your own.** `addons/moveit/user_workspace/moveit_user` has two nodes: `core_only` (`moveit_core` alone: it loads the Panda's URDF and SRDF, computes forward kinematics, and builds a `PlanningScene`
in which a box collides with the arm, with FCL) and `move_group_client` (`MoveGroupInterface` plans to a named state of the Panda and executes it on a running `move_group`). The smoke test builds it as a separate colcon workspace
against the unpacked prefix (a path with a space, no build tree of the add-on) and runs both.

**Smoke checks** (`addons/moveit/smoke.sh`): the add-on, its `requires`, every package and library; every plugin (OMPL, Pilz, CHOMP, STOMP, KDL, FCL, Bullet, the ruckig smoothing adapter, `Ros2ControlManager`, ...) is registered
and loads through pluginlib; no library links Homebrew, a build tree or an OpenMP runtime; one copy of every third-party library in a process that has loaded `moveit_core` and `move_group`; the licence files; then, with
`move_group` and ros2_control's mock hardware on the Panda (`moveit_demo.launch.py` of the smoke test), planning and execution: a joint goal and a pose goal with OMPL (`/joint_states` ends at the goal, within 1 mm and
2 mm), a plan around a collision object that differs from the one without it (the plan without it has 10 waypoints in collision with the object, the one around it none), a goal inside the object refused, a pose goal 3 m away refused, **Pilz LIN** (23 points; largest distance
from the straight line 2 micrometres; the PTP plan between the same two poses leaves it by 9 mm, so the check can fail), CHOMP and STOMP, `moveit_servo` moving `panda_joint1`, MoveIt Py importing and planning,
a **depth camera** (`addons/moveit/depth_camera`: a made-up image of the arm, a wall and an obstacle; the arm's pixels go, the others stay, the arm's pose is free and the one in the obstacle collides with the octomap; when the arm turns away and the image stays, its old pose collides),
the Setup Assistant starting off-screen, with `--gui` RViz's MotionPlanning display in a window, connected to `move_group` (RViz cannot run off-screen on macOS, nor on a machine without accelerated OpenGL such as GitHub's runners, so CI counts it as a SKIP), the RViz plugins registered and loadable, and the user workspace built and run (`core_only`, `move_group_client`).

### The Gazebo add-on

`addons/gazebo/addon.repos` pins what Ubuntu's apt has for jazzy (`# release-bot: follow-apt`, 21 repositories):

- **Gazebo Harmonic** as the `gz_*_vendor` packages of gazebo-release: gz_tools 0.0.8, gz_msgs 0.0.8, gz_transport 0.0.9, gz_common 0.0.10,
  gz_plugin 0.0.5, gz_fuel_tools 0.0.6, gz_physics 0.0.10, gz_rendering 0.0.8, gz_sensors 0.0.7, gz_gui 0.0.5, gz_sim 0.0.13,
  gz_launch 0.0.6, sdformat 0.0.14, gz_ogre_next 0.0.5 (Ogre-next 2.3) and gz_dartsim 0.0.3 (DART 6.13). `gz_cmake`, `gz_math` and `gz_utils` are the core's
  (`opt/gz_*_vendor`, for `rviz_default_plugins` and others). Gazebo Sim 8.x with the DART and Bullet (featherstone) physics engines, ogre2 rendering on Metal, the Qt Quick GUI.
- **ros_gz** 1.0.25: `ros_gz` (metapackage), `ros_gz_bridge`, `ros_gz_image`, `ros_gz_interfaces`, `ros_gz_sim`, `ros_gz_sim_demos`
  and their message packages **actuator_msgs** 0.0.1, **gps_msgs** 3.1.1 (of gps_umd), **marine_acoustic_msgs** and **marine_sensor_msgs** 2.1.0,
  **simulation_interfaces** 1.5.1 and **sdformat_urdf** 1.0.2.

Ubuntu's `ros-jazzy-simulation` (0.11.0) is `ros-jazzy-ros-base` plus `ros_gz_bridge`, `ros_gz_image`, `ros_gz_interfaces` and `ros_gz_sim`: **all four are in**
(ros-base is the core's), with what they need. Of Ubuntu's `ros-jazzy-ros-gz` the packages are in, except `ros_gz_point_cloud` (not an apt package, nor a dependency of the
other six); `test_ros_gz_bridge` is not built. Not in: `gps_tools` and `gpsd_client` (need libgps), the `gz.sim` Python bindings and Python-written systems (no pybind11, see the patches), WebEngine. (Qt Charts *is* in, as a separate dependency: GPL-3.0-only, see Licences.)

27 ROS packages (and 19 `*_macos_dep` pseudo-packages for the libraries below), 14732 files, 422 MB unpacked, archive 56.1 MB
(`ros2-macos-addon list` shows `Gazebo Harmonic (ros_gz 1.0.25)`; 2390 of the files are Qt Quick's and 342 Qt Charts', new files under the core's `opt/qt5`). Running it needs only the core's venv
(`addons/gazebo/requirements.txt` has no packages); *building* it needs `meson`, `ninja` and `pkgconf` in the build venv
(`addons/gazebo/requirements-build.txt`, installed by `addons/build_deps.sh`): GLib's build runs meson, GTS and FFmpeg look for `pkg-config`, and nothing comes from Homebrew.

The `gz` command is a Ruby script that runs with the macOS `ruby` (`/usr/bin/ruby`, 2.6) and calls the helper programs of the libraries (`gz-sim-server`, `gz-transport-topic`, ...);
`addons/gazebo/relocate_gz_tools.py` makes it independent of the install path (paths with a space; the libraries' YAML files and the deprecated path macros in
their `config.hh`, which become paths relative to the library). `GZ_ENABLE_RELOCATABLE_INSTALL` is on, so the libraries find their plugins and data from where they are loaded.
Gazebo Transport discovers peers by multicast: on a machine where that fails ("Exception sending a multicast message: No route to host", a VPN or several interfaces)
set `GZ_IP=127.0.0.1` (the smoke test does).

Third-party libraries, from source into `.deps/<name>` (`addons/gazebo/deps/<name>/build.sh`) and shipped as `opt/<name>`, Ubuntu 24.04's versions;
each is fetched with a pinned sha256. Build times: 10 cores, against the unpacked core. Sizes are the installed prefix (`du`).

| | Version | Installed | Build | Used by |
|---|---|---|---|---|
| protobuf | 3.21.12 | 8.7 MB | 19 s | gz-msgs, gz-transport (the version Gazebo Harmonic is built against) |
| libzmq, cppzmq (`opt/gz_zeromq`) | 4.3.5, 4.10.0 | 1.0 MB | 11 s | gz-transport; no CURVE. Nav2's own copy is `opt/zeromq` |
| jsoncpp | 1.9.5 | 0.4 MB | 3 s | gz-sim, gz-fuel-tools |
| libzip | 1.7.3 | 0.2 MB | 10 s | gz-fuel-tools; no encryption backends, no lzma/zstd |
| gflags | 2.2.2 | 0.4 MB | 3 s | gz-fuel-tools, gz-launch |
| RapidJSON | 1.1.0 | 0.6 MB | 1 s | Ogre-next's HLMS JSON materials (headers) |
| zziplib | 0.13.72 | 0.2 MB | 4 s | Ogre-next (zip archives) |
| {fmt} (`opt/gz_fmt`) | 9.1.0 | 0.7 MB | 2 s | gz-transport, DART. Nav2's own copy is `opt/fmt` |
| PCRE2 | 10.42 | 1.8 MB | 6 s | GLib |
| GLib | 2.80.0 | 7.3 MB | 31 s | GTS. Meson runs with `--wrap-mode=nodownload`: libintl is proxy-libintl (commit c03e1a74, the `0.4` tag, fetched as a tarball with a pinned sha256) and gvdb (commit 0854af0f, sha256) is unpacked into its `subprojects/`; libffi is macOS's own (`/usr/lib/libffi.dylib`, headers from the SDK), so none is shipped; `libgirepository` is not installed (nothing needs it) |
| GTS | 0.7.6 | 0.5 MB | 12 s | gz-common graphics (mesh CSG, triangulation) |
| FreeImage | 3.18.0 | 7.2 MB | 17 s | gz-common graphics (images, heightmaps), Ogre-next; its bundled codecs, as upstream ships them (Ubuntu links system ones); `Makefile.gnu` linked into one dylib |
| libccd | 2.1 | 0.1 MB | 2 s | FCL |
| FCL | 0.7.0 | 8.5 MB | 21 s | DART collision |
| ODE | 0.16.2 | 1.3 MB | 9 s | DART's `collision-ode` component, which gz-physics' dartsim plugin requires; double precision as Ubuntu |
| PROJ | 9.4.0 | 13.4 MB | 29 s | GDAL; `PROJ_DATA` is set by the add-on's colcon hook |
| GDAL | 3.8.4 | 13.3 MB | 44 s | gz-common geospatial (heightmaps from DEM files), which gz-rendering requires; `GDAL_DATA` set by a hook; always-built drivers plus GeoTIFF, no Python |
| FFmpeg | 6.1.1 | 20.4 MB | 55 s | gz-common av (gz-sim's video recorder); **LGPL, shared libraries**, FFmpeg's own codecs plus VideoToolbox, no x264/x265, nothing GPL or nonfree (the configure log is checked) |
| CLI11 | 2.4.1 | 0.5 MB | 2 s | ros_gz_sim (header-only) |
| Qt Quick | 5.15.19 | 46.8 MB | 243 s | gz-gui and gz-sim's GUI: qtdeclarative (QtQml, QtQuick), quickcontrols (1 and 2), graphicaleffects, location; built with the core's `qmake` against its Qt 5.15.19; **new files under `opt/qt5`** |
| Qt Charts | 5.15.19 | 3.6 MB | 32 s | gz-gui's `TransportPlotting` and gz-sim's `Plotting` panels (`import QtCharts` in QML that is compiled into the libraries as Qt resources, so no installed `.qml` file shows it); **GPL-3.0-only, a dependency of its own** (`addons/gazebo/deps/qtcharts`), **new files under `opt/qt5`** |

Qt Quick and Qt Charts are built in a copy of the core's `opt/qt5` (qmake does not cope with a space in its prefix and resolves symlinks; the Qt Charts copy also has Qt Quick's files,
which gz-gui's QML needs next to it), the files each adds are copied to `.deps/qtquick` and `.deps/qtcharts` (the shared code is `addons/gazebo/deps/qt_modules.sh`), and `tools/package_addon.py`
puts them into the core's `opt/qt5` of the archive: a file the core already has is an error, and the packager hashes all 60539 files of the core before and after (the check printed
`all 60539 core files are unchanged`). Qt Charts is exactly what the module adds to the core plus Qt Quick (342 manifest entries: the framework with its headers, the QML plugin `qml/QtCharts`, a pkg-config file,
CMake and qmake module files, the licence directory). No WebEngine. Both modules' source tarballs are checked against Qt's published sha256 (Qt Charts: `6cbe053a...a943f1`) and
each `opt/qt5/share/licenses/<name>/SOURCE` says where the corresponding source is (URL, sha256, the build script of this repository); the same file exists for the other LGPL and GPL libraries.

Patches (`addons/gazebo/patches/`):

| Patch | Why |
|---|---|
| `gz_ogre_next_vendor_macos` | the vendor package's CMake had no macOS branch: Metal render system, no Vulkan/GLX/EGL, dylibs with `@rpath` install names, FreeType and zlib from what the add-on has |
| `gz_ogre_next_vendor_xcode_patches` | the two patches Ogre-next needs for current Xcode (the OSRF backport of "support for Xcode 16.3" and finding the SDK with `xcrun`), applied by the vendor package's own patch step |
| `gz_rendering_vendor_skip_ogre1` | gz-rendering would build its legacy Ogre 1 plugin on the OGRE 1.12 found from `rviz_ogre_vendor`; only ogre2 here (`-DSKIP_ogre=TRUE`, also OptiX) |
| `gz_dartsim_vendor_no_werror` | DART turns warnings into errors for a git checkout; current Apple Clang warns in its bundled imgui |
| `gz_sim_vendor_no_pybind11` | libgz-sim would embed one Python (a link to a libpython) and tie the relocatable install to one Python installation: no `gz.sim` Python bindings and no Python systems. The C++ API is unchanged |
| `ros_gz_sim_quote_gz_path` | `ros_gz_sim`'s launch file built `ruby <path to gz>` as a shell string: quoted, for a prefix in a path with a space |
| `ros_gz_sim_demos_relative_resource_path` | the colcon hook of `ros_gz_sim_demos` had the build's install prefix in `GZ_SIM_RESOURCE_PATH`: relative to the prefix |

Licences. Every `opt/<name>` carries its texts in `opt/<name>/share/licenses/<name>/` (Qt Quick's and Qt Charts': `opt/qt5/share/licenses/qtquick/` and `.../qtcharts/`), and
`THIRD_PARTY_LICENSES-gazebo.md` lists library, version and licence; the smoke test checks both. For the LGPL and GPL libraries (GLib with its libintl and gvdb, GTS, FFmpeg, zziplib, FreeImage,
Qt Quick, Qt Charts, GDAL's and FreeImage's bundled codecs) the directory also has a `SOURCE` file: the tarball's URL, its sha256, the repository (`https://github.com/nicholaslu/ros2-macos-build`), the build script in it (with the patches next
to it) and the full commit the archive was packaged from (written by `tools/package_addon.py`, with a note if the tree had uncommitted changes) and, where a library is a separate piece (libintl, gvdb), which one. The **LGPL libraries are shipped as shared libraries**
(replaceable by the user): GLib (LGPL-2.1+; `libintl.8.dylib` is proxy-libintl, LGPL-2+, its COPYING ships; libgio contains gvdb, LGPL-2.1+, COPYING ships), GTS (LGPL-2+), FFmpeg (LGPL-2.1+, built without `--enable-gpl` and `--enable-nonfree`; the smoke test asks `avutil_license()` and
checks that nothing links x264, x265, libpostproc ...), Qt Quick (LGPL-3.0), zziplib (LGPL-2+ or MPL-1.1). protobuf, libzip, gflags, CLI11, libccd, FCL, PCRE2 BSD;
jsoncpp, RapidJSON, {fmt}, PROJ, GDAL MIT (GDAL's bundled libtiff, libgeotiff, giflib, libpng, LERC ... have their texts in `opt/gdal/share/licenses/gdal/bundled-*`); ZeroMQ MPL-2.0 (cppzmq MIT).
Choices between licences, and doubts: **FreeImage** is offered and passed on here under GPL-2.0, GPL-3.0 or the FreeImage Public License (FIPL), at the recipient's choice (all three texts ship);
its bundled LibRaw is LGPL-2.1 or CDDL-1.0, also at the recipient's choice (linked statically into `libfreeimage.dylib`; if you take the CDDL, its terms for the source apply, see `opt/freeimage/share/licenses/freeimage/`);
the FIPL is not an OSI licence. **ODE** is LGPL-2.1+ or BSD-3-Clause, at the recipient's choice, and its bundled OPCODE and ODER's Utilities Library (LGPL-3+, BSD or zlib) ship their texts too.
The `*_vendor` packages' bundled code that sits deeper in their sources (Remotery, VHACD, nedmalloc, the elevator's afsm, DART's externals ...) has its texts in the package's licence directory
(`addons/gazebo/vendor_bundled.txt`; DART's copy of Dear ImGui carries none, which is said there).

**Qt Charts is the one GPL-only library of this add-on**: GPL-3.0 (or a later version approved by the KDE Free Qt Foundation) or a commercial licence from The Qt Company; there is no LGPL option
(the other Qt modules here are LGPL-3.0, GPL-2.0 or GPL-3.0 at your choice). Gazebo's GUI loads it only when a plotting panel (`TransportPlotting`, `Plotting`) is opened. Being in the same
archive does not relicense the other packages: each keeps its own licence. Whoever distributes a program that uses Qt Charts has to meet the GPL for it (that includes a
program of their own that does `import QtCharts` or links `QtCharts.framework`). Whoever does not want it can delete (the list is also in `opt/qt5/share/licenses/qtcharts/NOTE`) `opt/qt5/lib/QtCharts.framework`, `opt/qt5/qml/QtCharts`, `opt/qt5/lib/cmake/Qt5Charts`,
`opt/qt5/lib/pkgconfig/Qt5Charts.pc`, `opt/qt5/mkspecs/modules/*charts*.pri` and `opt/qt5/share/licenses/qtcharts`; only the two plotting panels stop working (`ros2-macos-addon check` then lists the
files as missing). The smoke test checks that nothing but Qt Charts' own files links it. This is a description of the files, not legal advice. The ROS packages carry
their `package.xml` licence (Apache-2.0, BSD-3-Clause, and the gz-* libraries' Apache-2.0).

Fetched at build time: the add-on's libraries are fetched by sha256 (GLib's two meson subprojects by commit and sha256, `--wrap-mode=nodownload`). The `gz_*_vendor` and `sdformat_vendor` packages
fetch their library with `git` by *tag*, not by hash (`VCS_VERSION` in the vendor package's CMake, which is upstream's); the commits the tags were at for this build are in the report.

**Nav2 and Gazebo in one prefix.** Neither add-on needs the other, and their file lists have nothing in common (checked on the two archives: no common path, and the
core's Qt is the only place where an add-on adds files to a prefix the core owns). Both use ZeroMQ and fmt: Gazebo's are `opt/gz_zeromq` and `opt/gz_fmt`, Nav2's `opt/zeromq` and `opt/fmt`; the libraries are loaded through
`@rpath` of their own add-on's prefix, so both can be in one process (same versions, so two copies do no harm). `ros2-macos-addon remove` of either one, in either order,
leaves the other complete (`ros2-macos-addon check`). Together they were tested by hand (one local run of both add-ons' smoke tests in one prefix, and the removal tests); the CI job of each add-on tests it alone.

Results (2026-12-21, M-series Mac with 10 cores, the core built from the same branch; other people's work ran on the Mac too): core `.tar.xz` 80.4 MB; add-on `.tar.xz` 56.1 MB, 14732 files,
27 ROS packages + 19 `*_macos_dep`, 422 MB unpacked; the add-on's libraries 542 s (21 libraries, Qt Quick 243 s and Qt Charts 32 s of it), its colcon overlay 615 s (28 packages including
`gz_ogre_next_vendor`, `gz_dartsim_vendor` and `gz_sim_vendor`, 6 workers), packaging 152 s. `check_relocatable` on core + add-on: 1362 Mach-O files, 0 problems, 0 run-time files with build paths; the packaging step
verified that all 60539 core files are unchanged. Smoke test from both archives unpacked into a path with a space, fresh venv: 30 core checks + 16 add-on checks (46), all green; with the Nav2 add-on
unpacked too (`--addon nav2 --addon gazebo`): 30 core + 39 Nav2 + 17 Gazebo checks (86; the 17th is the check that both add-ons are present), all green. `ros2-macos-addon remove` of either add-on, in either order, leaves a prefix identical
(file list and contents) to a core with the other add-on alone, and removing both leaves the core's file list; the same holds when the add-ons were unpacked in the other order. The two archives share no file.
Disk (sizes added up from this run, for a runner with only the 14 GB GitHub documents; about 90 GB were free in run 51653597223): the job peaks at about 6 GB when the archive is made, and a smoke test after that would add 1.7 GB; `ci/addon-package.sh` removes the workspace's `build/`, `install/` and `src/`,
the scratch core and `.deps` once the archive is made when `GITHUB_ACTIONS` or `CI_CLEAN=1` is set, and a local run leaves everything.

The smoke checks (`addons/gazebo/smoke.sh`) run, in the core's sandbox and without `DYLD_*`: `ros2-macos-addon`; the add-on's files, `opt/` libraries, Qt Quick and Qt Charts files under `opt/qt5`;
the licence texts (and, for the LGPL and GPL libraries, `SOURCE`) and `THIRD_PARTY_LICENSES-gazebo.md`; FFmpeg's `avutil_license()`, that nothing GPL is linked and that nothing but Qt Charts' own files links Qt Charts; that no libffi is shipped; `GDAL_DATA` and `PROJ_DATA` and the data they point to; the message packages in Python;
`gz sim --version`; a server with **DART** and with **Bullet** (featherstone) in which a sphere dropped from 3 m must be a metre lower within 30 s (the pose topic, read over Gazebo Transport);
`ros2 launch ros_gz_sim gz_sim.launch.py`, `ros_gz_bridge` carrying `/clock` into ROS 2, and `ros_gz_sim create` spawning a model that then appears in the world; a **camera sensor rendered by ogre2 on Metal**
in a headless server whose 64x48 image must show the red box (more than 5 % red pixels); the **plotting panels** (`gz gui -s TransportPlotting` and gz-sim's `Plotting` with `QT_QPA_PLATFORM=offscreen`) must load their QML, which imports QtCharts, without an error (against the archive without Qt Charts this check fails with `module "QtCharts" is not installed`). Everything the script starts runs in a process group of its own and is stopped by pid; it never kills by name. Without a Metal device (`MTLCreateSystemDefaultDevice()` returns nothing, as on a virtual machine) this check is reported as `SKIP` with that reason
and counted, never a pass. With `--gui`, `gz sim -g` starts against a server, loads its plugins (MinimalScene's 3D view among them) and stays up without errors; this 17th check passed on the Mac the add-on was built on (a window opens; not part of the counts above). Every wait has a timeout
and a failure prints the failing step and the end of the log; a check on empty input fails.

### The perception add-on

PCL 1.14 (every module of Ubuntu's `libpcl-dev`) with VTK 9.1 and an OpenMP runtime, and the ROS packages built on it: `perception_pcl` 2.6.6
(`pcl_conversions`, `pcl_ros`) and `pcl_msgs` 1.0.0. Core + this add-on + the Gazebo add-on has every package of `ros-jazzy-desktop-full`.
What a user needs comes first; how it is built and what was checked follows ("Details" below).

**Install.** Unpack the archive next to the core, like the other add-ons ("Install, check, remove" above); `ros2-macos-addon list` then shows
`perception`. If you use rosdep, run `ros2-macos-rosdep-init` again (see "rosdep": `libpcl-all-dev`, `libvtk9-dev` and the others then install nothing). No pip package is needed.

**Build your own node** in a separate colcon workspace (a path with a space is fine; nothing of the add-on's build is needed):

```cmake
find_package(PCL REQUIRED COMPONENTS common io filters segmentation features search sample_consensus kdtree visualization)
find_package(pcl_conversions REQUIRED)
find_package(pcl_ros REQUIRED)
add_executable(x src/x.cpp)
target_link_libraries(x ${PCL_LIBRARIES})
ament_target_dependencies(x pcl_conversions pcl_ros)
```

With the prefix sourced, `PCLConfig.cmake` finds the Boost, Eigen, FLANN, Qhull, VTK and OpenMP of the prefix (`opt/<name>`), never Homebrew's.
`addons/perception/user_workspace/pcl_user` is a complete example, which the smoke test builds and runs. CMake 3.30 and later print policy
warnings (CMP0167, CMP0144) from `PCLConfig.cmake` and its `FindFLANN.cmake`; they are PCL 1.14's own and harmless.

**OpenMP, and PyTorch in the same process.** PCL's parallel code (`NormalEstimationOMP`, ...) runs on the add-on's OpenMP runtime,
`opt/pcl_openmp/lib/libomp.dylib`, and is 4.4 times faster on 10 cores. Two OpenMP runtimes cannot live in one process, and pip's `torch` brings a `libomp.dylib` of its own (other pip packages
may too; not tested). Measured with torch 2.16.0 on Python 3.12.16: each alone works; when both run a
parallel region the process aborts with `OMP: Error #15: Initializing libomp.dylib, but found libomp.dylib already initialized` (exit status 134),
in either order; and if a PCL library has only been *loaded* and torch's first parallel operation comes after it, torch crashes with a segmentation fault.
**What to do:** keep them in separate processes (ROS nodes are separate processes: a torch node and a PCL node never meet); or, in one process, make
torch use the add-on's runtime by replacing `torch/lib/libomp.dylib` in your venv with a symbolic link to `<prefix>/opt/pcl_openmp/lib/libomp.dylib`
(tried once with the versions above: all orders worked; a torch upgrade undoes it, and torch was not built for this libomp, so it is unsupported).
This add-on does not set `KMP_DUPLICATE_LIB_OK=TRUE` for you: LLVM calls it unsafe, and with it set a test process ran both regions and then did not exit.

#### Details

`addons/perception/addon.repos` pins what Ubuntu's apt has for jazzy (`# release-bot: follow-apt`): **perception_pcl** 2.6.6 (`pcl_conversions`, `pcl_ros`, the `perception_pcl` metapackage) and **pcl_msgs** 1.0.0.
Ubuntu's `ros-jazzy-perception` (0.11.0) depends on image_common, image_pipeline, image_transport_plugins, laser_filters, laser_geometry, perception_pcl, ros_base and vision_opencv; checked package by package
against the core (232 packages in the closure), the four PCL packages are the only ones it lacks (the metapackages `perception`, `ros_base`, `ros_core` and `rosidl_generator_rs` are the core's choice, see above). With this add-on
and the Gazebo one, core + `perception` + `gazebo` has every package of `ros-jazzy-desktop-full` (= `desktop` + `perception` + `ros-gz-sim-demos` + `simulation`).
`pcl_ros` 2.6.6 builds what upstream builds: the filter components (`ExtractIndices`, `PassThrough`, `ProjectInliers`, `RadiusOutlierRemoval`, `StatisticalOutlierRemoval`, `CropBox`, `VoxelGrid`, each also as `filter_*_node`),
`pcl_ros_tf` (`transformPointCloud`) and the tools `pcd_to_pointcloud`, `pointcloud_to_pcd` and `combined_pointcloud_to_pcd` (its io, features, segmentation and surface nodelets are commented out upstream).

Third-party libraries, from source into `.deps/<name>` (`addons/perception/deps/<name>/build.sh`) and shipped as `opt/<name>`, each fetched with a pinned sha256 (build times: 10-core Mac, the core unpacked; sizes are the installed prefix):

| | Version | Installed | Build | Notes |
|---|---|---|---|---|
| FLANN (`opt/flann`) | 1.9.2 | 14 MB | 30 s | Ubuntu's version; its LZ4 is the core's (`opt/liblz4_vendor`, found as the sibling directory); no OpenMP, no Python/MATLAB bindings |
| Qhull (`opt/qhull`) | 2020.2 | 2 MB | 2 s | shared libraries |
| Boost.Iostreams (`opt/pcl_boost`) | 1.83.0 | 1 MB | 23 s | the one compiled Boost library PCL needs that the core's Boost does not have (`libpcl_boost_iostreams.dylib` and a `boost_iostreams-config.cmake`; built from the core's Boost version, headers are the core's; the core is unchanged) |
| LLVM OpenMP runtime (`opt/pcl_openmp`) | 21.1.8 | 1 MB | 7 s | `libomp.dylib` and `omp.h`; the release of the Xcode's Clang (21): that compiler emits `__kmpc_dispatch_deinit`, which LLVM 18's runtime (Ubuntu's `libomp-dev`) lacks |
| libpng (`opt/pcl_png`) | 1.6.43 | 1 MB | 10 s | Nav2's `opt/png` is a library of its own add-on |
| VTK (`opt/vtk`) | 9.1.0 | 133 MB | 298 s | Ubuntu's version; Cocoa and OpenGL (`RenderingOpenGL2`), Qt 5 support (`GUISupportQt`, `RenderingQt`, `ViewsQt`: the core's Qt; no Qt Quick, which the core does not have), all default modules; no MPI, Java, Tcl/Tk, database or Python wrappers (`pip install vtk` is the way to VTK in Python: it brings its own VTK, which does not see this one); bundled third-party libraries, with their licences |
| PCL (`opt/pcl`) | 1.14.0 | 122 MB | 221 s | every module of Ubuntu's `libpcl-dev` (see below) |

VTK 9.1.0 builds with the current Xcode with two small patches (`addons/perception/deps/vtk/patches/`: `vtk_png_no_fp_h` — its bundled libpng includes `<fp.h>`, a header macOS has not had for years; `vtk_octree_member_typo` — a misspelt member in code Clang now
checks before it is instantiated) and one compiler flag: the bundled HDF5, NetCDF and CGNS fail on Clang 16 and later with `-Wincompatible-function-pointer-types` as an error, which is downgraded to a warning (`-Wno-error=…`). That is a run-time risk only for those three file readers, which PCL does not use.
The build (Ninja, 6 jobs) peaks at about 2.1 GB of disk and its build tree (313 MB) is deleted right after the install. A CI runner (3 cores, 7 GB) builds it with 3 jobs.

PCL 1.14.0 is built as shared libraries against the core's Boost 1.83 and Eigen 3.4, the add-on's FLANN, Qhull, libpng, VTK and OpenMP, the SDK's libpcap and zlib: **common, kdtree, octree, search, sample_consensus, filters, features, keypoints, ml, segmentation, io, surface, registration, recognition, tracking, stereo, people, outofcore, visualization** and the **apps** library (all 19 modules and the apps library
of Ubuntu's `libpcl-dev`; 21 libraries, `libpcl_io_ply` included). No SSE or `-march=native` flags (the archive runs on every Apple silicon Mac). The programs: `pcl_viewer` (a bundle, with `bin/pcl_viewer` that starts it) and 25 converters and small tools
(`pcl_pcd2ply`, `pcl_ply2pcd`, `pcl_pcd2vtk`, `pcl_vtk2pcd`, `pcl_obj2pcd`, `pcl_convert_pcd_ascii_binary`, `pcl_transform_point_cloud`, ...); the other 80 programs (`pcl_icp`, `pcl_voxel_grid`, the examples of Ubuntu's `pcl-tools`) are built and not shipped. `opt/pcl/bin` is on the `PATH` of the sourced prefix.
**Left out** (no driver for them on macOS, or a vendor SDK): OpenNI and OpenNI2 (`OpenNIGrabber`, `OpenNI2Grabber`, the ONI file grabber, the `openni_camera` classes), libusb (`DinastGrabber`), Ensenso (`EnsensoGrabber`), DAVID SDK (`DavidSDKGrabber`), DepthSense (`DepthSenseGrabber`), RealSense and RealSense2 (`RealSenseGrabber`, `RealSense2Grabber`) and CUDA (`pcl::gpu`, `pcl::cuda`); their headers are not installed and the programs that use them are not built. Every other grabber is in:
`PCDGrabber`, `ImageGrabber`, `HDLGrabber` and `VLPGrabber` (libpcap, the SDK's), `TimGrabber` and `RobotEyeGrabber` (`fotonic_grabber.h` is installed, and `#error`s: PCL dropped the FZ-API). Nothing is detected from Homebrew: the configure log, the CMake cache and `otool -L` of every library were checked, and the smoke test asks `PCLConfig.cmake` where it finds Boost, Eigen, FLANN, Qhull, VTK, libpng and the OpenMP runtime.

Patches (`addons/perception/deps/pcl/patches/`):

| Patch | Why |
|---|---|
| `poisson4_dead_template_code` | the Poisson reconstruction's bundled sources have member functions that name members which do not exist (`center`, `offset`, `m_N`, `Rows()` ...); no call instantiates them, current Clang rejects them where they are defined. Rewritten to the members that exist |
| `registration_feature_container_class_name` | `CorrespondenceRejectorFeatures::FeatureContainer` calls `getClassName()`, which is its outer class's: the error message names the class |
| `pclconfig_macos` | `PCLConfig.cmake` for the user's build: finds the OpenMP runtime next to PCL (`opt/pcl_openmp`, see below); defines `QHULL::QHULL` and puts the library directory on the link path for whoever asks PCL for a few components, because `pcl_ros` (built against every component) names both in its link interface |

**OpenMP.** Apple Clang compiles `#pragma omp` with `-Xpreprocessor -fopenmp` but ships neither `omp.h` nor a runtime, and Homebrew's `libomp` is not used here. PCL is built against the add-on's `libomp.dylib` (`opt/pcl_openmp`), and the patched
`PCLConfig.cmake` finds it for the users of PCL: `find_package(PCL)` followed by `find_package(OpenMP COMPONENTS CXX)` (PCL does the second call itself) gives `OpenMP::OpenMP_CXX` with `-Xpreprocessor -fopenmp`, the include directory of `omp.h` and
`opt/pcl_openmp/lib/libomp.dylib`; nothing is set by the user (the smoke test builds a package that calls `omp_get_max_threads()` and `pcl::NormalEstimationOMP`, in a path with a space, and reads the compile and link lines). **Gain**: `NormalEstimationOMP`, 400000 points, k = 20:
1 thread 0.540 s, 10 threads 0.123 s, 4.38 times faster (the smoke test requires more than 1.3 on four or more cores). A package that asks rosdep for `libomp-dev` is *not* satisfied by the add-on (Homebrew's `libomp` would be installed: a second runtime).

**Two OpenMP runtimes in one process, measured.** The smoke test uses a stand-in (a library linked to a copy of the add-on's runtime under another path, both orders: Error #15, exit 134, each side alone works). Once, outside the smoke test, with the real
pip `torch` 2.16.0 (Python 3.12.16, its own `torch/lib/libomp.dylib`; the venv was deleted afterwards) and a library running `pcl::NormalEstimationOMP` through the add-on's libomp 21.1.8; "P load" is `ctypes.CDLL` of the PCL library, "P op" its parallel region, "T import" `import torch`, "T op" a parallel torch operation (`torch.set_num_threads(4)`, a sum over 20 million floats):

| Order in one process | Result |
|---|---|
| T op; P op | abort, `OMP: Error #15`, exit 134 (torch's region ran) |
| P op; T op | abort, `OMP: Error #15`, exit 134 (PCL's region ran) |
| T import; P op | abort, `OMP: Error #15` |
| P load; T op | **segmentation fault** at torch's first parallel operation (no Error #15) |
| T import; P load · P load; T import · T op; P load | fine (the second runtime was loaded but not used, and torch's operation did not come after a loaded PCL library) |
| T op or P op alone | fine |
| the same orders with `torch/lib/libomp.dylib` replaced by a symbolic link to the add-on's `libomp.dylib` | all nine orders fine, results right (2000 finite normals; the sum 60000000) |

`OMP_NUM_THREADS=1` does not help (the runtime registers itself when it initializes). `KMP_DUPLICATE_LIB_OK=TRUE` is the unsupported override: in an
earlier stand-in test both regions ran, and the process then did not exit (observed once, killed after two minutes). It is not set by the add-on.

**Building your own node**: the example above; `PCLConfig.cmake` is patched (`pclconfig_macos`) so that a package that finds PCL with only some components also works with `pcl_ros` (which is built against all of them and names `QHULL::QHULL` and the other `pcl_<module>` targets in its link interface).

**Licences.** `opt/pcl/share/licenses/pcl/` has PCL's BSD-3-Clause text and what PCL bundles: the openNURBS sources of the surface module (McNeel's terms: free use of the source, "AS IS", the full text in `opennurbs-readme.txt`; its bundled zlib and R-tree, "entirely free for all uses"), the Poisson reconstruction (Kazhdan and Bolitho, BSD-3-Clause),
METSlib (the copy PCL relicensed as BSD-3-Clause; the upstream project is GPL-3.0 or EPL-1.0 and is **not** used), cJSON (MIT) and LZF (BSD-style); nothing GPL-only is built. VTK's directory has its own texts and those of the bundled libraries; the ones with a choice: FreeType (FTL or GPL-2.0, both texts ship, the FTL is meant), gl2ps
(LGPL-2.0-or-later or the GL2PS licence) and Eigen (MPL-2.0: the `SOURCE` file says where the source is: the tarball of the build script). The LLVM runtime is Apache-2.0 with the LLVM exception (its ITT-notify sources are BSD-3-Clause or GPL-2.0-only, at the choice of the recipient: BSD). `THIRD_PARTY_LICENSES-perception.md` lists library, version and licence. This is a description of the files, not legal advice.

**Perception and the other add-ons.** No file is in two archives (checked); each library two add-ons could need has a name of its own here (`opt/pcl_png`, `opt/pcl_boost`, `opt/pcl_openmp`; Nav2's libpng is `opt/png`). Perception can be removed first or last (`ros2-macos-addon remove perception`). Not in this add-on: other packages that need PCL (`octomap_server`, `pointcloud_to_laserscan`, sensor drivers such as velodyne).

**Not tested**: the CI job (it cannot run here); other pip packages than torch 2.16.0 with their own OpenMP runtime (scikit-learn, ...), and the torch table above is a one-off, not part of the smoke test; X11/OSMesa/EGL rendering (not built); `pcl_viewer` and the interactive windows beyond `--gui` (a window opens for 8 seconds; the render test is off-screen); every grabber with hardware; the GPU and CUDA code; PCL's own unit tests (not built: `BUILD_global_tests=OFF`); Qt-based PCL apps; VTK's Python wrappers.

Smoke checks (`addons/perception/smoke.sh`, 30 add-on checks and the core's 30): `ros2-macos-addon` and the packages; all libraries of the 19 modules and the apps library; no Homebrew, Xcode or build path in any library of the add-on; what `PCLConfig.cmake` finds; licence texts, `SOURCE` and `THIRD_PARTY_LICENSES-perception.md`;
the user's package built and run (a `pcl_conversions` round trip of 100 known points and `pcl_ros::transformPointCloud`; RANSAC plane segmentation (400 inliers) with `ExtractIndices` (the 25 others), `VoxelGrid` and `KdTreeFLANN`; `NormalEstimationOMP` on a sphere; the compile and link lines); the `VoxelGrid` filter as a node and as a component in a container (a 10 x 10 x 10 grid in, 8 centroids out; another leaf size,
one point) and the other components' registration; `pcd_to_pointcloud` and `pointcloud_to_pcd` with a small file; the programs (`pcl_pcd2ply`, `pcl_ply2pcd`, `pcl_convert_pcd_ascii_binary`, `pcl_pcd2vtk`); the OpenMP speed-up; the two-runtimes test in both orders; a `PCLVisualizer` rendering off-screen into an image whose pixels are counted (without a usable OpenGL, as on a virtual machine, it is a SKIP that says so, never a pass).
Negative checks: the voxel test refuses a wrong expected count and a missing node, the rendering test refuses wrong colours. With `--gui`, `pcl_viewer` opens a window on a small cloud.

## Patches

| Patch | Why |
|---|---|
| `relocatable_library_lookup` | see above |
| `rosidl_generator_py_no_libpython` | see above |
| `rviz_vendor_libraries_macos` | OGRE: build FreeType too (as on Windows, with the SDK's zlib), host architecture only, no Homebrew libraries; SDK detection fixed for Xcode 27 (`execute_process` passed `\| head -n 1` to `xcodebuild` as arguments). assimp: SDK zlib (the bundled one breaks on current SDKs), no `-Werror` |
| `fastdds_macos` | shared-memory transport (POSIX semaphores; macOS has no unnamed ones); thread-affinity errors decoded as Mach errors |
| `python_qt_binding_pyside2`, `qt_gui_cpp_macos_cpp_plugins`, `rqt_macos_exit_fixes`, `rqt_plot_pyside2_toolbar_icons` | rqt on PySide2 (PyQt5's SIP 4 bindings cannot be built on macOS); Shiboken given a framework search path for framework-built Qt |
| `rqt_topic_pyside2_sort` | under PySide2 `super().__lt__` in a `QTreeWidgetItem` subclass calls the Python override again: every refresh printed `RecursionError`. Compares the display text, as Qt's default does |
| `rqt_bag_plugins_optional_cairo` | a module-level `import cairo`, for a function nothing calls (still Python 2 code), kept the image timeline plugin from loading without pycairo |
| `cv_bridge_macos` | Python API without Boost.Python; no Boost or build-machine OpenCV paths in the exported CMake |
| `pybind11_modules_no_libpython` | see above |
| `python_orocos_kdl_vendor_relative_hook` | see above |
| `rosbag2_play_options_size_t` | `size_t` is not `uint64_t` on macOS |
| `image_proc_aruco_objdetect` | `image_proc::TrackMarkerNode` includes `opencv2/aruco.hpp`, from opencv_contrib; since OpenCV 4.7 ArUco is in `objdetect` (`ArucoDetector`) and `estimatePoseSingleMarkers` is gone, so the pose is solved with `solvePnP(SOLVEPNP_IPPE_SQUARE)` (what OpenCV's documentation suggests). Ubuntu's 4.6 + contrib keeps the old path |
| `theora_image_transport_find_libraries` | `pkg_check_modules`, which needs a `pkg-config` binary (macOS has none) and whose `-I`/`-L` flags upstream never passed on: found with `find_path`/`find_library`, include directories added |
| `diagnostic_aggregator_relocatable_example` | `example.launch.py` had the install prefix of the build written into it; it now asks the ament index |
| `tf2_ros_buffer_cancel_timer` | `Buffer::cancel()` left the request's timeout armed (not macOS-specific) |
| `addons/nav2/patches/…` | the Nav2 add-on's, in "The Nav2 add-on" above |
| `addons/gazebo/patches/…` | the Gazebo add-on's, in "The Gazebo add-on" above |
| `addons/perception/deps/{pcl,vtk}/patches/…` | the perception add-on's, in "The perception add-on" above |

After editing sources in `ws/src`, `tools/export_patches.py` rewrites `patches/`.

## Using the prefix

```bash
python3.12 -m venv ~/ros2-venv    # the distro's Python: python3.10 for Humble, python3.14 for Lyrical
~/ros2-venv/bin/pip install -r <prefix>/share/ros2_macos/requirements-runtime.txt
source ~/ros2-venv/bin/activate
source <prefix>/setup.zsh          # or setup.bash
```

**What the Python has to be.** The prefix needs one thing from the environment: the `python3` found on `PATH`
when the setup script is sourced must be the right CPython minor version (3.12 for Jazzy; the extension modules are
built for that ABI, nothing links a `libpython`) with the archive's requirements
(`share/ros2_macos/requirements-runtime.txt`) installed. A venv is the default way to get that, because it keeps the
pins away from your other projects. Any other environment that puts such a `python3` first on `PATH` works as well:
a python.org, `uv` (`uv venv --python 3.12`) or `pyenv` interpreter, with or without a venv (arm64 builds of CPython,
not x86_64). A different minor version does not.

Unpack the archive with `tar`, not by double-clicking it in the Finder: the Finder copies the
quarantine flag a browser puts on downloads to every unpacked file, and Gatekeeper then stops
the prefix's programs (ad hoc signed, not notarized) with an "Apple could not verify" dialog.
`xattr -dr com.apple.quarantine <prefix>` clears it.

To build your own workspace on top, also install `requirements-build-only.txt` (colcon, CMake, setuptools; or
`requirements-dev-tools.txt` for colcon, vcstool and rosdep) into that venv, then `colcon build` as usual: the prefix
carries the headers and CMake configs of everything it ships, including Qt 5 and OpenCV in the desktop archive.
