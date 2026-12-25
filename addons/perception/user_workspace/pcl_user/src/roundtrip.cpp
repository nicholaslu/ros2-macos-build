// pcl_conversions: PointCloud2 -> pcl::PointCloud<PointXYZRGB> -> PointCloud2 with known points, and pcl_ros::transformPointCloud.
#include <pcl/point_types.h>
#include <pcl_conversions/pcl_conversions.h>
#include <pcl_ros/transforms.hpp>
#include <sensor_msgs/msg/point_cloud2.hpp>
#include <cstdio>
#include <cstdlib>

int main()
{
  pcl::PointCloud<pcl::PointXYZRGB> cloud;
  for (int i = 0; i < 100; ++i) {
    pcl::PointXYZRGB p;
    p.x = 0.5f * i; p.y = -1.0f * i; p.z = 2.0f + i;
    p.r = i; p.g = 255 - i; p.b = 7;
    cloud.push_back(p);
  }
  sensor_msgs::msg::PointCloud2 msg;
  pcl::toROSMsg(cloud, msg);
  msg.header.frame_id = "map";
  if (msg.width != 100 || msg.height != 1 || msg.data.size() != 100u * msg.point_step) {
    std::printf("bad message: %u x %u, %zu bytes\n", msg.width, msg.height, msg.data.size());
    return 1;
  }
  pcl::PointCloud<pcl::PointXYZRGB> back;
  pcl::fromROSMsg(msg, back);
  if (back.size() != 100) { std::printf("round trip: %zu points\n", back.size()); return 1; }
  for (int i = 0; i < 100; ++i) {
    const auto & p = back[i];
    if (p.x != 0.5f * i || p.y != -1.0f * i || p.z != 2.0f + i || p.r != i || p.g != 255 - i || p.b != 7) {
      std::printf("point %d differs: %f %f %f %d %d %d\n", i, p.x, p.y, p.z, p.r, p.g, p.b);
      return 1;
    }
  }
  // pcl_ros: a translation by (1, 2, 3) of the message.
  Eigen::Matrix4f t = Eigen::Matrix4f::Identity();
  t(0, 3) = 1; t(1, 3) = 2; t(2, 3) = 3;
  sensor_msgs::msg::PointCloud2 moved;
  pcl_ros::transformPointCloud(t, msg, moved);
  pcl::PointCloud<pcl::PointXYZRGB> m;
  pcl::fromROSMsg(moved, m);
  if (m.size() != 100 || m[10].x != 0.5f * 10 + 1 || m[10].y != -10.0f + 2 || m[10].z != 12.0f + 3 || m[10].g != 245) {
    std::printf("transformPointCloud: point 10 is %f %f %f\n", m[10].x, m[10].y, m[10].z);
    return 1;
  }
  std::printf("roundtrip ok: 100 points of %u bytes, transformed by pcl_ros\n", msg.point_step);
  return 0;
}
