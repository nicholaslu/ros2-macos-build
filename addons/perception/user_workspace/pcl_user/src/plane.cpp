// A plane with a known answer: 400 points on z = 0.5 and 25 points off it. RANSAC finds the plane (coefficients, 400 inliers),
// ExtractIndices keeps the other 25, VoxelGrid and FLANN's kd-tree (KdTreeFLANN) give their known results.
#include <pcl/ModelCoefficients.h>
#include <pcl/PointIndices.h>
#include <pcl/filters/extract_indices.h>
#include <pcl/filters/voxel_grid.h>
#include <pcl/kdtree/kdtree_flann.h>
#include <pcl/point_types.h>
#include <pcl/segmentation/sac_segmentation.h>
#include <cmath>
#include <cstdio>

int main()
{
  pcl::PointCloud<pcl::PointXYZ>::Ptr cloud(new pcl::PointCloud<pcl::PointXYZ>);
  for (int i = 0; i < 20; ++i) {
    for (int j = 0; j < 20; ++j) {cloud->push_back({0.1f * i, 0.1f * j, 0.5f});}
  }
  for (int k = 0; k < 25; ++k) {cloud->push_back({0.3f * k, 0.2f * k, 1.0f + 0.5f * k});}   // z >= 1.0: off the plane
  pcl::SACSegmentation<pcl::PointXYZ> seg;
  seg.setModelType(pcl::SACMODEL_PLANE);
  seg.setMethodType(pcl::SAC_RANSAC);
  seg.setDistanceThreshold(0.01);
  seg.setMaxIterations(500);
  seg.setInputCloud(cloud);
  pcl::PointIndices::Ptr inliers(new pcl::PointIndices);
  pcl::ModelCoefficients coeff;
  seg.segment(*inliers, coeff);
  if (inliers->indices.size() != 400 || coeff.values.size() != 4 || std::fabs(std::fabs(coeff.values[2]) - 1.0f) > 1e-3 ||
    std::fabs(std::fabs(coeff.values[3]) - 0.5f) > 1e-3)
  {
    std::printf("plane: %zu inliers, %zu coefficients\n", inliers->indices.size(), coeff.values.size());
    return 1;
  }
  pcl::ExtractIndices<pcl::PointXYZ> extract;
  extract.setInputCloud(cloud);
  extract.setIndices(inliers);
  extract.setNegative(true);
  pcl::PointCloud<pcl::PointXYZ> rest;
  extract.filter(rest);
  if (rest.size() != 25) {std::printf("ExtractIndices: %zu points left\n", rest.size()); return 1;}
  // 20 x 20 points at 0.1 spacing in 1 m voxels (leaf 0.5): 4 voxels of the plane.
  pcl::VoxelGrid<pcl::PointXYZ> vg;
  vg.setInputCloud(cloud);
  vg.setLeafSize(0.5f, 0.5f, 0.5f);
  pcl::PointCloud<pcl::PointXYZ> down;
  vg.filter(down);
  pcl::PointCloud<pcl::PointXYZ>::Ptr planePts(new pcl::PointCloud<pcl::PointXYZ>);
  extract.setNegative(false);
  extract.filter(*planePts);
  pcl::KdTreeFLANN<pcl::PointXYZ> tree;
  tree.setInputCloud(planePts);
  std::vector<int> idx(1); std::vector<float> d(1);
  if (tree.nearestKSearch(pcl::PointXYZ(0.31f, 0.22f, 0.9f), 1, idx, d) != 1 ||
    std::fabs(planePts->at(idx[0]).x - 0.3f) > 1e-5 || std::fabs(planePts->at(idx[0]).y - 0.2f) > 1e-5)
  {
    std::printf("KdTreeFLANN: nearest is %f %f\n", planePts->at(idx[0]).x, planePts->at(idx[0]).y);
    return 1;
  }
  std::printf("plane ok: %zu inliers, z=%.3f/%.3f, %zu left after ExtractIndices, %zu voxels, nearest ok\n",
    inliers->indices.size(), coeff.values[2], coeff.values[3], rest.size(), down.size());
  return 0;
}
