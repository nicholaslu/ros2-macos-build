# Loaded through the CMAKE_TOOLCHAIN_FILE environment variable by build.sh and
# deps/*/build.sh, so it also reaches CMake runs they do not invoke directly
# (PySide2's setup.py, ament_vendor sub-builds).
#
# CMake's Platform/Darwin.cmake puts /opt/homebrew on the system search path on
# Apple silicon. Anything found there would be linked but not shipped, and it
# also fills in whatever the .deps prefixes lack (e.g. optional Qt modules).
foreach(_brew /opt/homebrew /usr/local "$ENV{HOMEBREW_PREFIX}")
  if(_brew)
    list(APPEND CMAKE_IGNORE_PREFIX_PATH "${_brew}")
    list(APPEND CMAKE_SYSTEM_IGNORE_PREFIX_PATH "${_brew}")
  endif()
endforeach()
unset(_brew)
