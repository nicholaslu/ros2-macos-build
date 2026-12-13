#include <chrono>
#include <rclcpp/rclcpp.hpp>
#include <smoke_msgs/msg/probe.hpp>
#include <tf2_ros/buffer.h>
using namespace std::chrono_literals;
int main(int argc, char ** argv) {
  rclcpp::init(argc, argv);
  auto node = rclcpp::Node::make_shared("probe_pub");
  tf2_ros::Buffer buffer(node->get_clock());
  auto pub = node->create_publisher<smoke_msgs::msg::Probe>("probe", 10);
  auto timer = node->create_wall_timer(200ms, [&]() {
    smoke_msgs::msg::Probe m; m.label = "overlay"; m.position.x = 1.5; m.samples = {1, 2, 3};
    pub->publish(m);
  });
  rclcpp::spin(node);
  rclcpp::shutdown();
}
