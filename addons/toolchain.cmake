# Loaded through CMAKE_TOOLCHAIN_FILE by addons/build.sh, so it also reaches ament_vendor sub-builds,
# which do not get the colcon --cmake-args (-DPython3_EXECUTABLE=...).
include("${CMAKE_CURRENT_LIST_DIR}/../deps/no-homebrew.cmake")
# The venv's Python, not the first one FindPython3 finds (a Homebrew framework Python of another version):
# Gazebo's vendor packages build pybind11 modules (sdformat, gz-math, gz-transport, gz-sim).
if(DEFINED ENV{ADDON_PYTHON})
  set(Python3_EXECUTABLE "$ENV{ADDON_PYTHON}" CACHE FILEPATH "")
  set(Python_EXECUTABLE "$ENV{ADDON_PYTHON}" CACHE FILEPATH "")
  set(Python3_FIND_FRAMEWORK NEVER CACHE STRING "")
  set(Python_FIND_FRAMEWORK NEVER CACHE STRING "")
endif()
# Executables an add-on builds and then runs during the build (gz-msgs' protoc plugin, run by gz-sim's
# message generation) need to find the add-on's, the core's and the workspace's libraries: build-time
# absolute rpaths (ADDON_BUILD_RPATH, set by addons/build.sh). tools/package_addon.py replaces every rpath
# with @loader_path-relative ones when packaging.
if(DEFINED ENV{ADDON_BUILD_RPATH})
  string(REPLACE ":" ";" _addon_rpaths "$ENV{ADDON_BUILD_RPATH}")
  foreach(_rp IN LISTS _addon_rpaths)
    string(APPEND CMAKE_EXE_LINKER_FLAGS_INIT " -Wl,-rpath,\"${_rp}\"")
  endforeach()
  unset(_rp)
  unset(_addon_rpaths)
endif()
# CMake's install step deletes the build rpaths it added for linked libraries (which also removes a
# same-path one from the flags above); keep the linked libraries' directories in installed binaries.
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH TRUE CACHE BOOL "")
# An add-on's own settings (addons/<name>/toolchain.cmake), for every package and vendored sub-build.
if(DEFINED ENV{ADDON_TOOLCHAIN_EXTRA})
  include("$ENV{ADDON_TOOLCHAIN_EXTRA}")
endif()
