#!/usr/bin/env bash
# Write the GitHub release's description to stdout.
#
#   ci/release-notes.sh
#
# Takes DISTRO, UPSTREAM, ARCHIVE, ROSBASE_ARCHIVE and SLUG from the environment (the outputs of ci/meta.sh).
# The build configuration is read from the machine and the repository, so the notes
# cannot drift from what was built.
set -euo pipefail
# shellcheck source=ci/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

: "${DISTRO:?}" "${UPSTREAM:?}" "${ARCHIVE:?}" "${ROSBASE_ARCHIVE:?}" "${SLUG:?}"
release="${SLUG#"${DISTRO}"-}"   # the slug without the distro: what the add-on archives carry
minor="$(python_minor)"
target="${MACOSX_DEPLOYMENT_TARGET:-14.0}"
xcode="$(xcodebuild -version | tr '\n' ' ' | sed 's/ *$//')"
sdk="$(xcrun --show-sdk-version)"
pcl="$(sed -n 's/^PCL_VERSION=//p' "$CI_ROOT/addons/perception/deps/pcl/build.sh")"   # the perception add-on's PCL

cat <<EOF
ROS 2 \`${DISTRO}\` for macOS on Apple silicon, built from source into one relocatable
prefix: unpack it anywhere, source its setup script, and it runs without Homebrew and
without \`DYLD_LIBRARY_PATH\`.

## Upstream

Package versions match [\`${UPSTREAM}\`](https://github.com/ros2/ros2/releases/tag/${UPSTREAM}),
except for a small set of macOS patches (see \`patches/\` on the \`${DISTRO}\` branch), the
packages ROS releases but \`ros2.repos\` does not list (\`vision_opencv\`, \`rqt_image_view\`:
the version \`apt install\` gives on Ubuntu), and the omission of \`rosidl_rust\`.

## Build configuration

| | |
|---|---|
| Architecture | $(uname -m) |
| macOS deployment target | ${target} |
| Built with | ${xcode}, macOS SDK ${sdk} |
| Python | ${minor} (the version Ubuntu ships for ${DISTRO}) |

## Use

\`\`\`
shasum -a 256 -c SHA256SUMS.txt
tar -xf ${ARCHIVE}.tar.xz
python${minor} -m venv ~/ros2-venv
~/ros2-venv/bin/pip install -r ${ARCHIVE}/share/ros2_macos/requirements-runtime.txt   # ros-base: its own file, in its archive
source ~/ros2-venv/bin/activate
source ${ARCHIVE}/setup.bash      # or setup.zsh
\`\`\`

Unpack with \`tar\` as above, not by double-clicking in the Finder: the Finder passes the
quarantine flag of a browser download on to every file, and Gatekeeper then stops the
prefix's programs (ad hoc signed, not notarized). \`xattr -dr com.apple.quarantine <prefix>\`
clears it.

Any arm64 CPython ${minor} works (python.org, Homebrew, uv); the extension modules are
built for its ABI. See the \`${DISTRO}\` branch's README, "Using the prefix".

## Assets

- \`${ARCHIVE}.tar.xz\`: the desktop prefix (Ubuntu's \`ros-${DISTRO}-desktop\`: RViz, rqt, the demos, image
  pipeline, ...), with Qt, OpenCV, PySide2, Bullet, OpenSSL and the headers and CMake files of each,
  so workspaces can be built on top of it.
- \`${ROSBASE_ARCHIVE}.tar.xz\`: the ros-base prefix (Ubuntu's \`ros-${DISTRO}-ros-base\`: the packages of
  \`ros2/variants\`' \`ros_base\` and what they need, headers and CMake files included; no Qt, OpenCV,
  RViz or rqt), made from the same build. Its venv takes \`requirements-ros-base.txt\`. Use one of the
  two prefixes, not both in one directory.
- \`SHA256SUMS.txt\`, \`SHA256SUMS-ros-base-${release}.txt\`: checksums of the two archives.

Verify downloads against the checksum files. Each archive carries its Python requirements
(\`share/ros2_macos/requirements-runtime.txt\`, and \`requirements-dev-tools.txt\` for colcon, vcstool and rosdep) and
its rosdep rules (\`share/ros2_macos/rosdep\`, \`ros2-macos-rosdep-init\`), so installing needs no checkout.

## Add-ons

Big stacks are separate archives of this release, for this exact core: \`ros2-${DISTRO}-<name>-${release}-macos-$(uname -m).tar.xz\`
(checksums in \`SHA256SUMS-<name>-${release}.txt\`; \`${release}\` is the release's date). Unpack one into the directory the core is in; it adds files to the
core's prefix and never replaces one. \`ros2-macos-addon list | check | remove <name>\` manages them;
see "Add-ons" in the \`${DISTRO}\` branch's README. Its Python packages go into the venv too:
\`pip install -r <prefix>/share/ros2_macos_addons/<name>.requirements.txt\`. This release has:

- \`ros2_control\`: ros2_control (controller_manager, hardware_interface with the mock hardware, ...) and the controllers of Ubuntu's
  \`ros-${DISTRO}-ros2-controllers\` (joint_trajectory_controller, diff_drive_controller, position/velocity/effort and forward command controllers, the
  broadcasters, the gripper and steering controllers, admittance_controller). Required by \`nav2\` and \`moveit\`.
- \`nav2\`: Nav2 with BehaviorTree.CPP, slam_toolbox and robot_localization. **Requires \`ros2_control\`** (unpack that archive too).
- \`moveit\`: MoveIt 2 (\`moveit_core\`, \`move_group\`, OMPL, Pilz, CHOMP and STOMP planners, KDL and cached IK, MoveIt Servo, MoveIt Py, the hybrid planner,
  the Setup Assistant and the RViz plugins), the Panda of \`moveit_resources\`, and the packages it needs that the core and \`ros2_control\` lack (MoveIt's
  message packages, srdfdom, geometric_shapes, ruckig, warehouse_ros with SQLite, ...), with FCL, OMPL, octomap and OSQP built from source. **Requires \`ros2_control\`.**
  Without OpenGL: no \`mesh_filter\` and no depth-image octomap updater.
- \`gazebo\`: Gazebo Harmonic (the \`gz_*_vendor\` packages) and \`ros_gz\` (\`ros_gz_sim\`, \`ros_gz_bridge\`, \`ros_gz_image\`,
  \`ros_gz_interfaces\`), rendering with Ogre-next on Metal.
- \`perception\`: PCL ${pcl} with VTK (Cocoa and OpenGL, with Qt support), OpenMP (LLVM's runtime), FLANN and Qhull, and the PCL
  packages of Ubuntu's \`ros-${DISTRO}-perception\`: \`pcl_conversions\`, \`pcl_ros\`, \`pcl_msgs\`, \`perception_pcl\`. Without the
  OpenNI, OpenNI2 and libusb grabbers (no driver for Kinect-type cameras), CUDA and the vendor SDKs.

All add-ons can be unpacked into one prefix, in either order, and removed in either order, except that an add-on which requires another
(\`nav2\` and \`moveit\`: \`ros2_control\`; \`ros2-macos-addon list\` says so) is unpacked after it and removed before it (\`remove\` refuses otherwise). Core + \`gazebo\` + \`perception\` covers
Ubuntu's \`ros-${DISTRO}-desktop-full\`, except for its metapackages). **Licence note for \`gazebo\`:** the \`gazebo\` add-on contains Qt Charts 5.15, which is GPL-3.0-only
  (no LGPL option; the rest of the add-on is under its own licences). Gazebo's GUI loads it only when a plotting panel is
  opened; whoever does not want it can delete its files, which are listed in the archive in
  \`opt/qt5/share/licenses/qtcharts/NOTE\` (only those two panels stop working).
  The source of the LGPL and GPL libraries (tarball, sha256, repository and commit of the build script) is named in the SOURCE file in
  \`opt/<name>/share/licenses/<name>/\`.

**Licence note for \`moveit\`:** nothing in it is GPL. One source file pair of MoveIt (the mimic-joint solver of \`moveit_kinematics\`' KDL plugin, derived from Orocos KDL) is LGPL-2.1-or-later and is
compiled into the plugin library \`libmoveit_kdl_kinematics_plugin.dylib\`; the Panda description of \`moveit_resources\` is Apache-2.0 although its \`package.xml\` says BSD. The
add-on lists these and the rest in \`share/licenses/moveit/NOTES.md\`.
EOF
