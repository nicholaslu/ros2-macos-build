# A depth camera 2 m in front of the arm. Its image is made here: a wall behind the arm, an obstacle beside it, and the arm itself at its own
# depth, as a real camera sees it. mesh_filter must take the arm out of the image and nothing else: then the pose the arm is in is free, and
# the same arm turned by 90 degrees, into the obstacle, collides with the octomap. Control: the arm turns, the image stays. The arm in the
# image is now a thing that stands there, nothing may remove it, and the first pose collides.
import math, sys, time
import numpy as np
import rclpy
from rclpy.duration import Duration
from rclpy.node import Node
from rclpy.qos import qos_profile_sensor_data
from geometry_msgs.msg import TransformStamped
from moveit_msgs.msg import RobotState
from moveit_msgs.srv import GetPositionFK, GetStateValidity
from sensor_msgs.msg import CameraInfo, Image, JointState
from std_srvs.srv import Empty
from tf2_ros import StaticTransformBroadcaster

ARM = ["panda_joint%d" % i for i in range(1, 8)]
READY = [0.0, -0.785398, 0.0, -2.356194, 0.0, 1.570796, 0.785398]
TURNED = [math.pi / 2] + READY[1:]
LINKS = ["panda_link%d" % i for i in (1, 3, 4, 5, 6, 7)] + ["panda_hand"]
W, H, F, CAM = 320, 240, 220.0, (2.0, 0.0, 0.5)
WALL, OBSTACLE = 2.6, 2.0          # depths in m
PADDING = 0.02                     # the updater draws the robot this much bigger

rclpy.init()
node = Node("octo_client")
now = {"q": READY, "send": False}
view = np.full((H, W), int(WALL * 1000), np.uint16)
view[:, 185:] = int(OBSTACLE * 1000)      # from y = 0.23 m on, in the plane of the arm's first axis
view[:, 300:] = int(WALL * 1000)
js = node.create_publisher(JointState, "/joint_states", 10)
img = node.create_publisher(Image, "/octo_cam/image", qos_profile_sensor_data)
info = node.create_publisher(CameraInfo, "/octo_cam/camera_info", qos_profile_sensor_data)
got = []; model = []


def filtered(m):
    if m.encoding == "16UC1":   # (with the updater's debug output on, the same topic also carries the image as 32FC1)
        got.append(np.frombuffer(bytes(m.data), np.uint16).reshape(m.height, m.width))


fk = node.create_client(GetPositionFK, "/compute_fk")
val = node.create_client(GetStateValidity, "/check_state_validity")
clear = node.create_client(Empty, "/clear_octomap")

tf = TransformStamped(); tf.header.frame_id = "panda_link0"; tf.child_frame_id = "octo_cam_optical"
tf.transform.translation.x, tf.transform.translation.y, tf.transform.translation.z = CAM
# looks along -x: right = +y, down = -z
tf.transform.rotation.x, tf.transform.rotation.y, tf.transform.rotation.z, tf.transform.rotation.w = 0.5, 0.5, -0.5, -0.5
world = TransformStamped(); world.header.frame_id = "world"; world.child_frame_id = "panda_link0"; world.transform.rotation.w = 1.0
static = StaticTransformBroadcaster(node); static.sendTransform([world, tf])


def tick():
    t = node.get_clock().now().to_msg(); shot = (node.get_clock().now() - Duration(seconds=0.2)).to_msg()   # an image is older than the newest transform
    m = JointState(); m.header.stamp = t; m.name = ARM + ["panda_finger_joint1", "panda_finger_joint2"]; m.position = list(now["q"]) + [0.02, 0.02]
    js.publish(m)
    if now["send"]:
        i = Image(); i.header.stamp = shot; i.header.frame_id = "octo_cam_optical"; i.height, i.width, i.step = H, W, 2 * W
        i.encoding = "16UC1"; i.data = view.tobytes()
        c = CameraInfo(); c.header = i.header; c.height, c.width = H, W
        c.k = [F, 0.0, W / 2, 0.0, F, H / 2, 0.0, 0.0, 1.0]
        img.publish(i); info.publish(c)


node.create_timer(0.1, tick)
node.create_subscription(Image, "/octo/model_depth", lambda m: model.append(np.frombuffer(bytes(m.data), np.float32).reshape(m.height, m.width)), qos_profile_sensor_data)
node.create_subscription(Image, "/octo/octo_filtered", filtered, qos_profile_sensor_data)


def spin(s):
    end = time.monotonic() + s
    while time.monotonic() < end:
        rclpy.spin_once(node, timeout_sec=0.05)


def call(c, r):
    if not c.wait_for_service(timeout_sec=60):
        sys.exit("service %s not available" % c.srv_name)
    f = c.call_async(r); rclpy.spin_until_future_complete(node, f, timeout_sec=30)
    return f.result() or sys.exit("no answer from %s" % c.srv_name)


def state(q):
    s = RobotState(); s.joint_state.name = list(ARM); s.joint_state.position = list(q); return s


def octomap_contact(q):
    r = GetStateValidity.Request(); r.group_name = "panda_arm"; r.robot_state = state(q)
    a = call(val, r)
    hit = any("<octomap>" in (c.contact_body_1, c.contact_body_2) for c in a.contacts)
    assert a.valid or hit, "invalid, but not because of the octomap: %s" % [(c.contact_body_1, c.contact_body_2) for c in a.contacts]
    return hit


def until(what, seconds, f):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        spin(0.5)
        if f():
            return
    sys.exit("not within %d s: %s" % (seconds, what))


def in_image(q):
    """the links' pixels, from /compute_fk and the camera's place: nothing the filter computes"""
    r = GetPositionFK.Request(); r.header.frame_id = "panda_link0"; r.fk_link_names = LINKS; r.robot_state = state(q)
    px = {}
    for link, p in zip(LINKS, call(fk, r).pose_stamped):
        z = CAM[0] - p.pose.position.x
        px[link] = (int(round(H / 2 - F * (p.pose.position.z - CAM[2]) / z)), int(round(W / 2 + F * (p.pose.position.y - CAM[1]) / z)))
    return px


def filtered_image():
    got.clear(); until("a filtered image", 40, lambda: len(got) > 3); return got[-1]


until("the joint states", 60, lambda: call(val, GetStateValidity.Request(group_name="panda_arm", robot_state=state(READY))).valid)
spin(1)
assert not octomap_contact(READY) and not octomap_contact(TURNED), "a collision before the first image"

# 1. the scene without the arm: the updater publishes the depth at which it draws the robot
now["send"] = True
until("the rendered robot (/octo/model_depth)", 40, lambda: len(model) > 3)
m = model[-1]; arm = (m > 0.3) & (m < 4.9)
missing = [k for k, (v, u) in in_image(READY).items() if not arm[v, u]]
print("the robot is drawn on %.1f %% of the image, %.2f to %.2f m away; links not in it: %s" % (100 * arm.mean(), m[arm].min() if arm.any() else 0, m[arm].max() if arm.any() else 0, missing or "none"))
assert not missing and arm.mean() < 0.2, "the robot is not drawn where it is"

# 2. the arm in the image, and in that pose
view[arm] = ((m[arm] + PADDING) * 1000).astype(np.uint16)
seen = view.copy(); spin(1); call(clear, Empty.Request())
d = filtered_image()
print("arm at ready: %.1f %% of its pixels removed, %.2f %% of the others changed" % (100 * (d[arm] == 0).mean(), 100 * (abs(d[~arm].astype(int) - seen[~arm]) > 2).mean()))
assert (d[arm] == 0).mean() > 0.98, "the arm is still in the filtered image"
assert (abs(d[~arm].astype(int) - seen[~arm]) > 2).mean() < 0.01, "the filter changed more than the arm"
until("the obstacle in the octomap", 40, lambda: octomap_contact(TURNED))
assert not octomap_contact(READY), "the arm collides with its own image"
print("octomap: free where the arm is, a collision with the obstacle beside it")

# 3. control: the arm turns, the image stays
now["q"] = TURNED; spin(3); call(clear, Empty.Request())
kept = [k for k, (v, u) in in_image(READY).items() if filtered_image()[v, u]]
print("arm turned away, same image: links of the old pose still in it: %s" % kept)
assert "panda_hand" in kept, "something was removed where no robot is"
until("the shape of the arm in the octomap", 40, lambda: octomap_contact(READY))
print("octomap: the old pose collides now")
print("ok")
sys.stdout.flush()
rclpy.shutdown()
