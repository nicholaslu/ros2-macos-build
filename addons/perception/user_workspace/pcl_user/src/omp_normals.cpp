// NormalEstimationOMP (OpenMP) on a known surface: points on the sphere of radius 2, whose normals point along the position
// vector. Says how many threads OpenMP gives it and checks every normal; with the argument `bench` it also times one thread
// against all of them (PCL's OpenMP classes take the number of threads as a parameter).
#include <omp.h>
#include <pcl/features/normal_3d_omp.h>
#include <pcl/point_types.h>
#include <pcl/search/kdtree.h>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstring>

static double run(const pcl::PointCloud<pcl::PointXYZ>::Ptr & cloud, unsigned threads, pcl::PointCloud<pcl::Normal> & normals)
{
  pcl::NormalEstimationOMP<pcl::PointXYZ, pcl::Normal> ne(threads);
  ne.setInputCloud(cloud);
  ne.setSearchMethod(pcl::search::KdTree<pcl::PointXYZ>::Ptr(new pcl::search::KdTree<pcl::PointXYZ>));
  ne.setKSearch(20);
  auto t0 = std::chrono::steady_clock::now();
  ne.compute(normals);
  return std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
}

int main(int argc, char ** argv)
{
  const bool bench = argc > 1 && std::strcmp(argv[1], "bench") == 0;
  const int n = bench ? 400000 : 20000;
  pcl::PointCloud<pcl::PointXYZ>::Ptr cloud(new pcl::PointCloud<pcl::PointXYZ>);
  const double golden = M_PI * (3.0 - std::sqrt(5.0));
  for (int i = 0; i < n; ++i) {   // a Fibonacci sphere: even, so that 20 neighbours give a good plane
    const double z = 1.0 - 2.0 * (i + 0.5) / n, r = std::sqrt(1.0 - z * z), a = golden * i;
    cloud->push_back({static_cast<float>(2.0 * r * std::cos(a)), static_cast<float>(2.0 * r * std::sin(a)), static_cast<float>(2.0 * z)});
  }
  pcl::PointCloud<pcl::Normal> normals;
  const int all = omp_get_max_threads();
  const double t_all = run(cloud, all, normals);
  int bad = 0;
  for (size_t i = 0; i < cloud->size(); ++i) {
    const auto & p = cloud->at(i); const auto & q = normals[i];
    const double dot = std::fabs((p.x * q.normal_x + p.y * q.normal_y + p.z * q.normal_z) / 2.0);
    if (!(dot > 0.99)) {++bad;}
  }
  std::printf("omp_normals: %zu normals, %d off the radial direction, OpenMP max threads %d\n", normals.size(), bad, all);
  if (bad != 0 || normals.size() != cloud->size()) {return 1;}
  if (bench) {
    pcl::PointCloud<pcl::Normal> one;
    const double t_one = run(cloud, 1, one);
    std::printf("bench: NormalEstimationOMP, %d points, k=20: 1 thread %.3f s, %d threads %.3f s, speed-up %.2fx\n",
      n, t_one, all, t_all, t_one / t_all);
  }
  return 0;
}
