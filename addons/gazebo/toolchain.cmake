# Gazebo libraries find their plugins, media and worlds from their own location at run time
# (gz-cmake's dladdr-based getInstallPrefix), not from a compiled-in install path.
set(GZ_ENABLE_RELOCATABLE_INSTALL ON CACHE BOOL "")
