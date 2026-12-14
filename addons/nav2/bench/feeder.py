import sys, time, numpy as np, rclpy
from rclpy.node import Node
from rclpy.qos import QoSProfile, DurabilityPolicy, ReliabilityPolicy
from sensor_msgs.msg import LaserScan
from nav_msgs.msg import OccupancyGrid
from geometry_msgs.msg import TransformStamped
from tf2_ros import StaticTransformBroadcaster
d = np.load(sys.argv[1]); out = sys.argv[2]; speed = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
t, R, m = d['t'], d['r'], d['meta']
rclpy.init(); n = Node('feeder')
pub = n.create_publisher(LaserScan, '/scan', 10)
last = {}
n.create_subscription(OccupancyGrid, '/map', lambda g: last.__setitem__('m', g),
                      QoSProfile(depth=1, durability=DurabilityPolicy.TRANSIENT_LOCAL, reliability=ReliabilityPolicy.RELIABLE))
sb = StaticTransformBroadcaster(n)
def tf(p, c):
    s = TransformStamped(); s.header.stamp = n.get_clock().now().to_msg(); s.header.frame_id = p; s.child_frame_id = c
    s.transform.rotation.w = 1.0; return s
sb.sendTransform([tf('odom', 'base_footprint'), tf('base_footprint', 'horizontal_laser_link')])
time.sleep(2)
t0 = time.time(); w0 = t[0]; stamp0 = n.get_clock().now().nanoseconds
for i in range(len(t)):
    target = t0 + (t[i] - w0) / speed
    while time.time() < target: rclpy.spin_once(n, timeout_sec=min(0.005, max(0.0, target - time.time())))
    s = LaserScan(); ns = stamp0 + int((t[i] - w0) * 1e9); s.header.stamp.sec = ns // 10**9; s.header.stamp.nanosec = ns % 10**9; s.header.frame_id = 'horizontal_laser_link'
    s.angle_min, s.angle_max, s.angle_increment, s.time_increment, s.scan_time, s.range_min, s.range_max = [float(x) for x in m[:7]]
    s.ranges = [float(x) for x in R[i]]
    pub.publish(s)
end = time.time() + 20
while time.time() < end: rclpy.spin_once(n, timeout_sec=0.1)
g = last['m']
np.savez(out, data=np.array(g.data, dtype=np.int8).reshape(g.info.height, g.info.width), res=g.info.resolution, ox=g.info.origin.position.x, oy=g.info.origin.position.y)
print('map', g.info.width, g.info.height, 'scans', len(t), 'wall', round(time.time() - t0, 1))
