import rclpy
from smoke_msgs.msg import Probe


def main():
    rclpy.init()
    node = rclpy.create_node('probe_sub')
    got = []
    node.create_subscription(Probe, 'probe', lambda m: got.append(m), 10)
    while rclpy.ok() and not got:
        rclpy.spin_once(node, timeout_sec=0.5)
    m = got[0]
    print(f'probe {m.label} {m.position.x} {list(m.samples)}')
    rclpy.shutdown()
