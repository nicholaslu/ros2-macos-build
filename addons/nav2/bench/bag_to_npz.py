"""Convert Cartographer's public 2D backpack bag (ROS 1) to scans.npz: the horizontal MultiEchoLaserScan's
first echoes as a plain LaserScan. Needs `pip install rosbags` (any venv; not part of the prefix).

    python bag_to_npz.py b0-2014-07-11-10-58-16.bag scans.npz
    # bag: https://storage.googleapis.com/cartographer-public-data/bags/backpack_2d/b0-2014-07-11-10-58-16.bag (38 MB)
"""
import sys
import numpy as np
from rosbags.rosbag1 import Reader
from rosbags.typesys import Stores, get_typestore
ts = get_typestore(Stores.ROS1_NOETIC)
t, R, meta = [], [], None
with Reader(sys.argv[1]) as r:
    conns = [c for c in r.connections if c.topic == 'horizontal_laser_2d']
    for c, stamp, raw in r.messages(connections=conns):
        m = ts.deserialize_ros1(raw, c.msgtype)
        if meta is None:
            meta = (m.angle_min, m.angle_max, m.angle_increment, m.time_increment, m.scan_time, m.range_min, m.range_max, len(m.ranges))
        t.append(stamp / 1e9)
        R.append([e.echoes[0] if len(e.echoes) else np.inf for e in m.ranges])
np.savez(sys.argv[2], t=np.array(t), r=np.array(R, dtype=np.float32), meta=np.array(meta, dtype=np.float64))
