# slam_toolbox sparse-solver benchmark (how the macOS default of `ceres_sparse_library` was chosen)

Data: Cartographer's public 2D backpack bag `b0-2014-07-11-10-58-16` (38 MB, no account needed; 150 s, the horizontal
laser's 5522 scans of a museum). It has no odometry, so `minimum_travel_distance`/`_heading` are 0 and
`minimum_time_interval` 0.1 (scan matching alone drives the map); everything else is
`mapper_params_online_async.yaml`. `feeder.py` stamps the scans deterministically and plays them at 0.5x so that
nothing is dropped: two runs of one configuration give identical maps and Ceres reports.

```
python bag_to_npz.py b0-2014-07-11-10-58-16.bag scans.npz           # in a venv with `rosbags`
PREFIX=<core+add-on> VENV=<venv> ./run.sh acc1 ACCELERATE_SPARSE false 0.5   # (a)
PREFIX=<core+add-on> VENV=<venv> ./run.sh eig1 EIGEN_SPARSE true 0.5         # (b)
python analyze.py            # the Ceres reports of acc*/eig* in the current directory, map comparison
python align.py acc1 eig1    # ICP alignment of the occupied cells (needs scipy)
```
Results: see REPORT-nav2.md, "Follow-up".
