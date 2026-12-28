# ros2-macos-build

Build [ROS 2](https://docs.ros.org/) from source for macOS on Apple silicon into one
**relocatable** prefix: unpack it anywhere, source its setup script, and it runs
without Homebrew and without `DYLD_LIBRARY_PATH`.

**This branch carries no build files.** The build lives on one branch per ROS 2
distro, each self-contained: its own pinned `ros2_macos.repos`, patch set, scripts
and CI workflow. Pick the branch for the distro you want.

| Branch | Distro | Upstream pin | Python | Upstream EOL |
|---|---|---|---|---|
| [`humble`](../../tree/humble) | Humble Hawksbill | `release-humble-20260914` | 3.10 | May 2027 |
| [`jazzy`](../../tree/jazzy)   | Jazzy Jalisco    | `release-jazzy-20260618`  | 3.12 | May 2029 |
| [`lyrical`](../../tree/lyrical) | Lyrical Luth | `release-lyrical-20260807` | 3.14 | May 2031 |

Each branch's pin is the `# ros2-release:` line at the top of its `ros2_macos.repos`
and matches an official [ros2/ros2 release](https://github.com/ros2/ros2/releases)
tag. That line is the single source of truth: CI refuses to publish a release whose
tag disagrees with it. Lyrical builds with Qt 6 and PySide6, as Ubuntu 26.04 does, and has the same desktop
additions as the other two. The bot skips distros without a branch.

### New upstream releases

A [scheduled workflow](.github/workflows/ros-release-bot.yml) checks `ros2/ros2`
daily. When a distro has a published release newer than its pin, the bot updates
that branch's repos file on a `bot/<tag>` branch (repositories missing from
`ros2.repos` and marked `# release-bot: follow-apt` in the branch's repos file, such as
`vision_opencv`, `rqt_image_view`, `xacro`, `image_pipeline`, `image_transport_plugins`,
`joystick_drivers` and the other desktop packages, follow the distro's apt repository; so do those of the add-ons' `addons/<name>/addon.repos`, e.g. `navigation2`), builds it on a macOS runner, and opens a pull request into the distro
branch: ready for review if it built, a draft asking for patch fixes if it did not.
Merging and tagging stay manual. Each release is proposed once; close the pull
request to skip it. It can also be started from the Actions tab, with a dry-run
option.

The repository needs Settings > Actions > General > Workflow permissions >
**Allow GitHub Actions to create and approve pull requests**.

## Install

Most people will want a [release](../../releases) rather than a build. **Jazzy** has one, with all
its add-ons; Humble and Lyrical have none yet (build them as described under "Building"). One
command, no sudo and no Homebrew (it needs a CPython of the distro's version, for Jazzy 3.12, from
python.org, Homebrew or uv):

```bash
curl -fsSL https://raw.githubusercontent.com/nicholaslu/ros2-macos-build/main/install.sh | bash -s -- --distro jazzy
```

It downloads the newest release of the distro, checks it against its checksum files, unpacks it
into `~/ros2/<distro>`, makes a venv there with the release's Python requirements and writes
`~/ros2/<distro>/activate`; then `source ~/ros2/jazzy/activate` in any bash or zsh. Options:

| Option | |
|---|---|
| `--variant ros-base` / `desktop` / `desktop-full` | like Ubuntu's `ros-<distro>-ros-base` / `-desktop` / `-desktop-full` (default `desktop`). `desktop-full` is the desktop archive plus the `perception` and `gazebo` add-ons of the same release; a release without one of them stops it before the large download. Only Jazzy has these add-ons so far |
| `--addon nav2`, `--addon moveit` | an add-on of the same release, installed into the prefix (repeatable, not with `ros-base`; they can be added to `desktop-full`). An add-on that requires another one (`nav2` and `moveit` require `ros2_control`) brings it: the installer says so, checks that the release has its archive before the large downloads start, and unpacks it first. `--addon ros2_control` alone is possible too. Add-ons are built on `jazzy` only so far |
| `--dev-tools` | colcon, colcon-mixin, vcstool and rosdep: Ubuntu's `ros-dev-tools`, and `cmake` to build C++ packages with (the compiler comes from Xcode or its Command Line Tools: `xcode-select --install`). It also sets up rosdep for this install, in `~/.ros/rosdep` (the only thing written outside the install's own directory; an existing rosdep cache there is replaced), which downloads rosdep's index and can take several minutes |
| `--release 20260618-1`, `--prefix <dir>`, `--python <python3.X>` | a given release, place, interpreter |
| `--upgrade`, `--uninstall` | replace (the old install stays until the new one works) or remove an install it made |

By hand: each release is tagged `release-<distro>-<YYYYMMDD>[-<build>]` and carries
`ros2-<distro>-<YYYYMMDD>[-<build>]-macos-arm64.tar.xz` plus `SHA256SUMS.txt` (the ros-base archive,
`ros2-<distro>-ros-base-<release>-macos-arm64.tar.xz`, has `SHA256SUMS-ros-base-<release>.txt`; an add-on
`ros2-<distro>-<name>-<release>-macos-arm64.tar.xz` has `SHA256SUMS-<name>-<release>.txt`). Unpack it with `tar`
in a terminal, not by double-clicking it in the Finder: a browser marks what it downloads with
macOS's quarantine flag, the Finder's Archive Utility copies the flag to every file it unpacks,
and Gatekeeper then stops each program of the prefix (they are ad hoc signed, not notarized)
with an "Apple could not verify" dialog, the program waiting until it is dismissed. `tar` does
not copy the flag, and `install.sh` downloads with curl, which sets none. Unpacked it in the
Finder already? `xattr -dr com.apple.quarantine <prefix>` clears the flag.

```
shasum -a 256 -c SHA256SUMS.txt
tar -xf ros2-jazzy-20260618-1-macos-arm64.tar.xz
python3.12 -m venv ~/ros2-venv                       # 3.10 for Humble, 3.14 for Lyrical
~/ros2-venv/bin/pip install -r ros2-jazzy-20260618-1-macos-arm64/share/ros2_macos/requirements-runtime.txt
source ~/ros2-venv/bin/activate
source ros2-jazzy-20260618-1-macos-arm64/setup.bash
```

**Licence note for `gazebo`:** the Gazebo add-on (and so `desktop-full`) contains Qt Charts, which is
GPL-3.0-only, with no LGPL option; the rest of the add-on is under its own licences. Gazebo's GUI loads
it only for its plotting panels. The installer prints where its `NOTE` file is:
`<prefix>/opt/qt5/share/licenses/qtcharts/NOTE`.

## Building

```
git clone <this repository>
cd ros2-macos-build && git switch jazzy                  # or humble, lyrical
ci/build.sh                                              # the steps CI runs
```

See the branch's README for the details.

## Scope

The aim is ROS 2 on macOS that behaves like `/opt/ros/<distro>` on Ubuntu, with as few
moving parts as possible: the same library versions as Ubuntu's packages (Python, Qt 5,
OpenCV, Boost, ...), one archive with no package manager, any Python of the distro's
minor version, and a prefix that holds no absolute path, so it can be moved at any time.
The core stays close to Ubuntu's `ros-<distro>-desktop`; the most used larger stacks
(Nav2, MoveIt, Gazebo) come as add-ons that are made to work properly on macOS, rather
than many packages that are merely built.

If you need a large set of ROS packages, several platforms, or the conda ecosystem
(PyTorch and friends in the same environment), [RoboStack](https://robostack.github.io/)
is the better fit: conda packages of ROS for Linux, macOS and Windows, built against
conda-forge's libraries.

## Roadmap

The targets are Ubuntu's three tiers: `ros-base` and `desktop` as archives of their own, and
`desktop-full` as desktop plus the perception and simulation add-ons, all installable with
`install.sh`. Core prefixes follow Ubuntu's `ros-<distro>-desktop`. Larger stacks are
**add-ons**: separate archives in the same release, built against that exact core and
unpacked into it (the way apt installs into `/opt/ros/<distro>`), so a user downloads
only what they need and each add-on builds in its own CI job. Jazzy has the first release,
[`release-jazzy-20260618-1`](../../releases/tag/release-jazzy-20260618-1).

| Item | Status |
|---|---|
| Ubuntu `desktop` gap, plus the non-PCL part of `perception` (image_pipeline, image_transport_plugins, joy, teleop, xacro, ...) | done on all three distros (Lyrical too) |
| **ros-base** archive, rosdep rules for what a prefix ships (no sudo), `requirements-dev-tools.txt` | done on all three distros |
| `install.sh` (ros-base, desktop, desktop-full, add-ons, `--dev-tools`, upgrade, uninstall) | done; it needs a published release (Jazzy so far), or archives of one given with `--from-dir` |
| **ros2_control** add-on (ros2_control and the controllers of `ros-<distro>-ros2-controllers`; required by `nav2` and `moveit`, which `install.sh` brings along) | built and tested on `jazzy` only |
| **Nav2** add-on (navigation2, nav2_bringup, slam_toolbox, robot_localization, the TurtleBot 3/4 loopback simulations; no Gazebo; requires `ros2_control`) | built and tested on `jazzy` only. Humble and Lyrical later |
| **Gazebo** Harmonic add-on (simulation, for desktop-full) | built and tested on `jazzy` only. Contains Qt Charts (GPL-3.0-only), see the licence note above |
| **perception** add-on (PCL, for desktop-full) | built and tested on `jazzy` only |
| `desktop-full` (desktop + `perception` + `gazebo`) | works for Jazzy through `install.sh --variant desktop-full`. Humble and Lyrical have no add-ons yet |
| **MoveIt 2** add-on (`moveit_core`, `move_group`, OMPL, Pilz, CHOMP and STOMP, MoveIt Servo, MoveIt Py, the Setup Assistant, the RViz plugins, the Panda of `moveit_resources`; requires `ros2_control`) | built and tested on `jazzy` only. Humble and Lyrical later |
| **rmw_zenoh** add-on (Humble, Jazzy, Lyrical) | planned. Not in the core: Ubuntu's desktop does not include it either (`ros-<distro>-rmw-zenoh-cpp` is a separate package). Its build needs Rust, which stays in that add-on's CI job; select it with `RMW_IMPLEMENTATION=rmw_zenoh_cpp` |

### Future goals

- **Metal for MoveIt's mesh filter.** `moveit_ros_perception`'s mesh filter (robot
  self-filtering of depth images) renders with OpenGL. Upstream creates its context
  through freeglut, which needs X11 on macOS; the MoveIt add-on uses a windowless CGL
  context instead (OpenGL 2.1, the filter's `#version 120` shaders unchanged). A Metal
  implementation of the renderer and the depth filter is the long-term goal: it is
  needed on iOS, which has no OpenGL, and if Apple removes OpenGL from macOS; it
  belongs together with a Metal render system for RViz.
