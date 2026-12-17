cmake_minimum_required(VERSION 3.14)
project(ros2_macos_runtime NONE)
find_package(ament_cmake REQUIRED)
# PyKDL (opt/orocos_kdl, deps/orocos_kdl) lives in a directory named after the Python
# minor version the prefix is built for.
find_package(Python3 REQUIRED COMPONENTS Interpreter)
set(ROS2_MACOS_PYTHON_VERSION "${Python3_VERSION_MAJOR}.${Python3_VERSION_MINOR}")
ament_environment_hooks("${CMAKE_CURRENT_SOURCE_DIR}/env-hooks/ros2_macos_runtime.dsv.in")
ament_environment_hooks("${CMAKE_CURRENT_SOURCE_DIR}/env-hooks/ros2_macos_rosdep.sh.in")
# bin/ is on PATH once the prefix is sourced (ament's path hook).
install(PROGRAMS bin/ros2-macos-rosdep-init DESTINATION bin)
ament_package()
