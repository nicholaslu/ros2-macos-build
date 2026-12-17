cmake_minimum_required(VERSION 3.14)
project(ros2_macos_runtime NONE)
find_package(ament_cmake REQUIRED)
ament_environment_hooks("${CMAKE_CURRENT_SOURCE_DIR}/env-hooks/ros2_macos_runtime.dsv.in")
ament_environment_hooks("${CMAKE_CURRENT_SOURCE_DIR}/env-hooks/ros2_macos_addon_check.sh.in")
ament_environment_hooks("${CMAKE_CURRENT_SOURCE_DIR}/env-hooks/ros2_macos_rosdep.sh.in")
# bin/ is on PATH once the prefix is sourced (ament's path hook).
install(PROGRAMS bin/ros2-macos-addon bin/ros2-macos-rosdep-init DESTINATION bin)
ament_package()
