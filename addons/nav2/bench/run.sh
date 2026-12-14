#!/usr/bin/env bash
# One slam_toolbox run over scans.npz with a given sparse solver; see README.md.
#   run.sh <label> <ceres_sparse_library> <ceres_dynamic_sparsity> [speed]  (env: PREFIX, VENV, SCANS)
# Writes <label>.log (Ceres' reports, one per loop closure) and <label>-map.npz (the final /map).
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
: "${PREFIX:?unpacked core + add-on}" "${VENV:?venv with requirements-build.txt}"
SCANS="${SCANS:-$HERE/scans.npz}"
set +u
# shellcheck disable=SC1091
source "$VENV/bin/activate"
# shellcheck disable=SC1091
source "$PREFIX/setup.bash"
set -u
export ROS_DOMAIN_ID=$((RANDOM % 100 + 1))
label=$1
ros2 run slam_toolbox async_slam_toolbox_node --ros-args \
  --params-file "$PREFIX/share/slam_toolbox/config/mapper_params_online_async.yaml" \
  -p debug_logging:=true -p minimum_travel_distance:=0.0 -p minimum_travel_heading:=0.0 -p minimum_time_interval:=0.1 \
  -p "ceres_sparse_library:=$2" -p "ceres_dynamic_sparsity:=$3" > "$label.log" 2>&1 &
sp=$!
for _ in $(seq 60); do ros2 node list 2>/dev/null | grep -qx /slam_toolbox && break; sleep 1; done
ros2 lifecycle set /slam_toolbox configure > /dev/null && ros2 lifecycle set /slam_toolbox activate > /dev/null
python3 "$HERE/feeder.py" "$SCANS" "$label-map.npz" "${4:-1}"
pkill -INT -f "$PREFIX.*async_slam_toolbox_node"; sleep 5   # SIGINT: a clean exit flushes the reports
pkill -f "$PREFIX.*async_slam_toolbox_node"; wait $sp 2> /dev/null
