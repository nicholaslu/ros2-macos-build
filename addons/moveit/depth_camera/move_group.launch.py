# move_group on the Panda with a depth camera: moveit_ros_perception's DepthImageOctomapUpdater builds the octomap, and mesh_filter
# removes the robot from the image. No controllers: check.py publishes the joint states, the camera's transform and its images.
from launch import LaunchDescription
from launch_ros.actions import Node
from moveit_configs_utils import MoveItConfigsBuilder

SENSOR = {"sensor_plugin": "occupancy_map_monitor/DepthImageOctomapUpdater", "image_topic": "/octo_cam/image", "queue_size": 5,
          "near_clipping_plane_distance": 0.3, "far_clipping_plane_distance": 5.0, "shadow_threshold": 0.04, "padding_scale": 0.0,
          "padding_offset": 0.02, "max_update_rate": 0.0, "skip_vertical_pixels": 0, "skip_horizontal_pixels": 0,
          "filtered_cloud_topic": "octo_filtered", "ns": "octo"}


def generate_launch_description():
    cfg = (MoveItConfigsBuilder("moveit_resources_panda")
           .robot_description(file_path="config/panda.urdf.xacro", mappings={"ros2_control_hardware_type": "mock_components"})
           .robot_description_semantic(file_path="config/panda.srdf")
           .trajectory_execution(file_path="config/gripper_moveit_controllers.yaml")
           .planning_pipelines(pipelines=["ompl"]).to_moveit_configs())
    params = cfg.to_dict()
    params.pop("sensors", None)
    for k in [k for k in params if k.startswith(("default_sensor", "kinect"))]:
        params.pop(k)
    params.update({"sensors": ["octo_cam"], "octo_cam": SENSOR, "octomap_frame": "panda_link0", "octomap_resolution": 0.02})
    return LaunchDescription([
        Node(package="moveit_ros_move_group", executable="move_group", output="screen", parameters=[params]),
        Node(package="robot_state_publisher", executable="robot_state_publisher", parameters=[cfg.robot_description])])
