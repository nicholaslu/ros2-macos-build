// MoveGroupInterface on a running move_group: plan to a joint goal (and, with `execute` as the argument, execute it).
#include <iostream>
#include <memory>
#include <thread>

#include <moveit/move_group_interface/move_group_interface.hpp>
#include <rclcpp/rclcpp.hpp>

int main(int argc, char** argv)
{
  rclcpp::init(argc, argv);
  rclcpp::NodeOptions options;
  options.automatically_declare_parameters_from_overrides(true);
  auto node = std::make_shared<rclcpp::Node>("move_group_client", options);
  rclcpp::executors::SingleThreadedExecutor executor;
  executor.add_node(node);
  std::thread spinner([&executor]() { executor.spin(); });

  moveit::planning_interface::MoveGroupInterface group(node, "panda_arm");
  group.setPlanningTime(20.0);
  // The planning scene monitor of the client needs a /joint_states message first: plan from a state that was received, not from a default one.
  if (!group.getCurrentState(30.0))
  {
    std::cerr << "no /joint_states within 30 s\n";
    rclcpp::shutdown();
    spinner.join();
    return 2;
  }
  const bool execute = argc > 1 && std::string(argv[1]) == "execute";
  bool ok = true;
  // Two named states of the Panda's SRDF, one after the other: from wherever the arm is to "extended", then back to "ready".
  for (const char* target : { "extended", "ready" })
  {
    group.setStartStateToCurrentState();
    group.setNamedTarget(target);
    moveit::planning_interface::MoveGroupInterface::Plan plan;
    const bool planned = static_cast<bool>(group.plan(plan));
    std::cout << "planned to '" << target << "': " << planned << ", " << plan.trajectory.joint_trajectory.points.size()
              << " points\n";
    ok = ok && planned;
    if (ok && execute)
    {
      const bool executed = static_cast<bool>(group.execute(plan));
      std::cout << "executed '" << target << "': " << executed << "\n";
      ok = ok && executed;
    }
  }
  rclcpp::shutdown();
  spinner.join();
  return ok ? 0 : 1;
}
