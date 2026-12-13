#!/usr/bin/env python3
"""Write patches/*.patch from the changes in ws/src (after editing sources there).

Each patch is the `git diff` of the listed paths, rooted at ws/ (src/<repo>/...),
including new files. Edit PATCHES to add one.
"""
import os
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "ws", "src")

# patch name -> [(repository under ws/src, paths inside it; empty = whole repository)]
PATCHES = {
    "fastdds_macos": [("eProsima/Fast-DDS", [])],
    "relocatable_library_lookup": [("ros2/rcutils", []), ("ros2/rcpputils", [])],
    "rosidl_generator_py_no_libpython": [("ros2/rosidl_python", [])],
    "pybind11_modules_no_libpython": [("ros-perception/point_cloud_transport", []),
                                      ("ros2/ros2_tracing", [])],
    "rviz_vendor_libraries_macos": [("ros2/rviz", ["rviz_ogre_vendor", "rviz_assimp_vendor"])],
    "rosbag2_play_options_size_t": [("ros2/rosbag2", [])],
    "python_orocos_kdl_vendor_relative_hook": [("ros2/orocos_kdl_vendor", [])],
    "python_qt_binding_pyside2": [("ros-visualization/python_qt_binding", [])],
    "qt_gui_cpp_macos_cpp_plugins": [("ros-visualization/qt_gui_core", [])],
    "rqt_macos_exit_fixes": [("ros-visualization/rqt", [])],
    "rqt_plot_pyside2_toolbar_icons": [("ros-visualization/rqt_plot", [])],
    "rqt_topic_pyside2_sort": [("ros-visualization/rqt_topic", [])],
    "rqt_bag_plugins_optional_cairo": [("ros-visualization/rqt_bag", [])],
    "tf2_ros_buffer_cancel_timer": [("ros2/geometry2", [])],
    "image_proc_aruco_objdetect": [("ros-perception/image_pipeline", ["image_proc"])],
    "theora_image_transport_find_libraries": [("ros-perception/image_transport_plugins", ["theora_image_transport"])],
    "diagnostic_aggregator_relocatable_example": [("ros/diagnostics", ["diagnostic_aggregator"])],
    "cv_bridge_macos": [("ros-perception/vision_opencv", [])],
}


def git(repo, *args):
    return subprocess.run(["git", "-C", repo, *args], check=True, capture_output=True, text=True).stdout


def main():
    claimed = set()
    for name, parts in PATCHES.items():
        out = []
        for repo, paths in parts:
            path = os.path.join(SRC, repo)
            claimed.add(repo)
            untracked = git(path, "ls-files", "--others", "--exclude-standard", "--", *paths).split()
            if untracked:
                git(path, "add", "--intent-to-add", "--", *untracked)
            try:
                out.append(git(path, "diff", f"--src-prefix=a/src/{repo}/", f"--dst-prefix=b/src/{repo}/",
                               "--", *paths))
            finally:
                if untracked:
                    git(path, "reset", "-q", "--", *untracked)
        text = "".join(out)
        if not text:
            print(f"{name}: no changes")
            continue
        with open(os.path.join(ROOT, "patches", name + ".patch"), "w") as f:
            f.write(text)
        print(f"{name}: {text.count('diff --git')} files")
    # Changes in repositories no patch covers would be lost.
    for dirpath, dirs, _ in os.walk(SRC):
        if ".git" in dirs:
            repo = os.path.relpath(dirpath, SRC)
            dirs[:] = []
            if repo not in claimed and git(dirpath, "status", "--porcelain", "--untracked-files=no").strip():
                print(f"warning: {repo} has changes that no patch covers")


if __name__ == "__main__":
    main()
