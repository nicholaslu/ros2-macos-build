// One side of the two-OpenMP-runtimes test (addons/perception/smoke.sh): a library of a user that runs a parallel region through
// PCL, hence through the add-on's libomp. omp_side_a() returns the number of finite normals NormalEstimationOMP computed.
#include <pcl/features/normal_3d_omp.h>
#include <pcl/point_types.h>
#include <pcl/search/kdtree.h>
#include <cmath>

extern "C" int omp_side_a()
{
  pcl::PointCloud<pcl::PointXYZ>::Ptr cloud(new pcl::PointCloud<pcl::PointXYZ>);
  for (int i = 0; i < 2000; ++i) {   // a plane z = 0 on a 50 x 40 grid: every normal is (0, 0, +-1)
    cloud->push_back({static_cast<float>(i % 50) * 0.1f, static_cast<float>(i / 50) * 0.1f, 0.f});
  }
  pcl::NormalEstimationOMP<pcl::PointXYZ, pcl::Normal> ne(2);
  ne.setInputCloud(cloud);
  ne.setSearchMethod(pcl::search::KdTree<pcl::PointXYZ>::Ptr(new pcl::search::KdTree<pcl::PointXYZ>));
  ne.setKSearch(10);
  pcl::PointCloud<pcl::Normal> normals;
  ne.compute(normals);
  int finite = 0;
  for (const auto & n : normals) {if (std::isfinite(n.normal_z) && std::fabs(std::fabs(n.normal_z) - 1.f) < 1e-3f) {++finite;}}
  return finite;
}
