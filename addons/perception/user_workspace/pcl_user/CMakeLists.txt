cmake_minimum_required(VERSION 3.16)
project(pcl_user)
set(CMAKE_CXX_STANDARD 17)
find_package(ament_cmake REQUIRED)
find_package(PCL REQUIRED COMPONENTS common io filters segmentation features search sample_consensus kdtree visualization)
find_package(pcl_conversions REQUIRED)
find_package(pcl_ros REQUIRED)
find_package(rclcpp REQUIRED)
find_package(sensor_msgs REQUIRED)

# pcl_conversions and pcl_ros: PointCloud2 <-> pcl::PointCloud, and pcl_ros_tf's transformPointCloud.
add_executable(roundtrip src/roundtrip.cpp)
target_include_directories(roundtrip PRIVATE ${PCL_INCLUDE_DIRS})
target_link_libraries(roundtrip ${PCL_LIBRARIES})
ament_target_dependencies(roundtrip pcl_conversions pcl_ros sensor_msgs)

# RANSAC plane segmentation, ExtractIndices, VoxelGrid, FLANN's kd-tree.
add_executable(plane src/plane.cpp)
target_include_directories(plane PRIVATE ${PCL_INCLUDE_DIRS})
target_link_libraries(plane ${PCL_LIBRARIES})

# A class that uses OpenMP (NormalEstimationOMP): the flags and the runtime come from PCLConfig.cmake.
add_executable(omp_normals src/omp_normals.cpp)
target_include_directories(omp_normals PRIVATE ${PCL_INCLUDE_DIRS})
find_package(OpenMP REQUIRED COMPONENTS CXX)   # PCLConfig.cmake has done this already; a user who calls omp_get_max_threads() asks for it too
target_link_libraries(omp_normals ${PCL_LIBRARIES} OpenMP::OpenMP_CXX)

# A library of a user that runs PCL's OpenMP code, for the test with a second OpenMP runtime in the same process.
add_library(omp_side_a SHARED src/omp_side_a.cpp)
target_include_directories(omp_side_a PRIVATE ${PCL_INCLUDE_DIRS})
target_link_libraries(omp_side_a ${PCL_LIBRARIES})

# pcl_visualization and VTK: a cloud rendered off-screen.
add_executable(render src/render.cpp)
target_include_directories(render PRIVATE ${PCL_INCLUDE_DIRS})
target_link_libraries(render ${PCL_LIBRARIES})

install(TARGETS roundtrip plane omp_normals render omp_side_a DESTINATION lib/${PROJECT_NAME})
ament_package()
