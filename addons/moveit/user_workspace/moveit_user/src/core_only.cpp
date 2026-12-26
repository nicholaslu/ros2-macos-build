// Only moveit_core: load the Panda's URDF and SRDF, forward kinematics, a PlanningScene with a collision object (FCL), and a path check.
// Prints the results and exits 0 when they are what they must be.
#include <fstream>
#include <iostream>
#include <sstream>

#include <ament_index_cpp/get_package_share_directory.hpp>
#include <geometric_shapes/shapes.h>
#include <moveit/collision_detection/collision_common.hpp>
#include <moveit/planning_scene/planning_scene.hpp>
#include <moveit/robot_model/robot_model.hpp>
#include <moveit/robot_state/robot_state.hpp>
#include <srdfdom/model.h>
#include <urdf/model.h>

static std::string slurp(const std::string& path)
{
  std::ifstream in(path);
  std::stringstream ss;
  ss << in.rdbuf();
  return ss.str();
}

int main()
{
  const std::string desc = ament_index_cpp::get_package_share_directory("moveit_resources_panda_description");
  const std::string conf = ament_index_cpp::get_package_share_directory("moveit_resources_panda_moveit_config");
  auto urdf_model = std::make_shared<urdf::Model>();
  if (!urdf_model->initString(slurp(desc + "/urdf/panda.urdf")))
  {
    std::cerr << "cannot parse the URDF\n";
    return 1;
  }
  auto srdf_model = std::make_shared<srdf::Model>();
  if (!srdf_model->initString(*urdf_model, slurp(conf + "/config/panda.srdf")))
  {
    std::cerr << "cannot parse the SRDF\n";
    return 1;
  }
  auto model = std::make_shared<moveit::core::RobotModel>(urdf_model, srdf_model);
  std::cout << "robot " << model->getName() << ", " << model->getVariableCount() << " variables, group panda_arm has "
            << model->getJointModelGroup("panda_arm")->getVariableCount() << "\n";

  moveit::core::RobotState state(model);
  state.setToDefaultValues();
  state.setToDefaultValues(model->getJointModelGroup("panda_arm"), "ready");
  state.update();
  const Eigen::Isometry3d& tip = state.getGlobalLinkTransform("panda_link8");
  std::cout << "panda_link8 at " << tip.translation().transpose() << "\n";
  bool ok = tip.translation().norm() > 0.1 && tip.translation().norm() < 1.5;

  auto scene = std::make_shared<planning_scene::PlanningScene>(model);
  scene->getCurrentStateNonConst().setToDefaultValues(model->getJointModelGroup("panda_arm"), "ready");
  collision_detection::CollisionRequest req;
  collision_detection::CollisionResult free_result;
  scene->checkCollision(req, free_result);
  std::cout << "the ready state collides: " << free_result.collision << "\n";
  ok = ok && !free_result.collision;

  // a box where the hand is
  moveit_msgs::msg::CollisionObject obj;
  obj.id = "box";
  obj.header.frame_id = "panda_link0";
  shape_msgs::msg::SolidPrimitive box;
  box.type = box.BOX;
  box.dimensions = { 0.2, 0.2, 0.2 };
  geometry_msgs::msg::Pose pose;
  pose.position.x = tip.translation().x();
  pose.position.y = tip.translation().y();
  pose.position.z = tip.translation().z();
  pose.orientation.w = 1.0;
  obj.primitives.push_back(box);
  obj.primitive_poses.push_back(pose);
  obj.operation = obj.ADD;
  scene->processCollisionObjectMsg(obj);
  collision_detection::CollisionResult hit;
  scene->checkCollision(req, hit);
  std::cout << "with a box at the tip it collides: " << hit.collision << "\n";
  ok = ok && hit.collision;
  return ok ? 0 : 1;
}
