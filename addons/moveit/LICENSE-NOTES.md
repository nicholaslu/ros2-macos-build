# MoveIt add-on: what is not BSD, MIT or Apache-2.0

The ROS packages of this add-on say BSD, BSD-3-Clause, MIT or Apache-2.0 in their `package.xml` (55 packages: 49 BSD or BSD-3-Clause, 6 Apache-2.0, 1 MIT; each ships its licence file). The
third-party libraries in `opt/moveit_*` are BSD-3-Clause (FCL, libccd, octomap, OMPL), Boost Software Licence (Boost.Iostreams, Boost.Random), Apache-2.0 (OSQP and its QDLDL) and
the Qhull licence (a permissive licence of its own). What follows is everything below the package level that is something else, or where the declared licence and the files differ.
Nothing of this add-on is GPL-only.

## In the archive

1. **LGPL-2.1-or-later: `chainiksolver_vel_mimic_svd.{hpp,cpp}` of `moveit_kinematics`** (`kdl_kinematics_plugin/`). The files are derived from Orocos KDL's `chainiksolver_vel_pinv.cpp`
   (Copyright 2007 Ruben Smits; "modified to account for mimic joints", Copyright 2013 Sachin Chitta, Willow Garage) and keep its LGPL header, although `moveit_kinematics`'s `package.xml` says BSD-3-Clause.
   They are compiled into **`lib/libmoveit_kdl_kinematics_plugin.dylib`**, a plugin library that move_group loads at run time (it is not linked into any other library), so it can be
   replaced by one built from the same sources (the source is the moveit2 tag named in `addon.repos` of the commit in the SOURCE files) without rebuilding anything else. KDL itself
   (`orocos_kdl`, LGPL-2.1) is the core's.
2. **Apache-2.0 files inside packages that say BSD:** `moveit_resources_panda_description` (`package.xml`: BSD). Its README says the URDF and the meshes were copied from the `franka_ros` package of Franka
   Emika, "released under the Apache-2.0 license". The meshes (`meshes/visual`, `meshes/collision`, 20 files) and the URDF are therefore Apache-2.0, not BSD. The add-on ships no other robot description: the larger ones of moveit_resources (PR2: 48 MB, Fanuc, the dual-arm Panda, Pilz PRBT) are left out.
3. **IKFast** (`moveit_kinematics/ikfast_kinematics_plugin`): the plugin template and `ikfast.h` are Apache-2.0 (Copyright Rosen Diankov). A solver *generated* by IKFast for a particular robot is licensed
   by whoever generates it; the add-on ships none (the PRBT sample solver, the only one in the source, is not built).
4. **ruckig** is MIT (Copyright Lars Berscheid; its `LICENSE` is installed as `share/ruckig/LICENSE`, which the upstream install does not do). Its source tree has bundled copies of nlohmann/json (MIT),
   cpp-httplib (MIT) and doctest (MIT) in `third_party/`; none of them is installed: only ruckig's own headers and library are.
5. **OMPL 1.7.0** is BSD-3-Clause throughout (no GPL, LGPL or MPL file in `src/` and `py-bindings/`, checked by scanning every header; a handful of files have no header and are covered by the repository's `LICENSE`).
   It uses Boost (BSL-1.0) and Eigen (MPL-2.0, headers: the core's `opt/eigen`, with its `SOURCE`).
6. **octomap** is BSD-3-Clause; its `octovis` viewer is GPL-2.0 and is **not built or shipped** (only the `octomap/` subdirectory is built). **libccd**'s test suite (`testsuites/cu`, LGPL) is not built or shipped.
7. **Qhull**: the Qhull licence, which allows use, copying, modification and distribution with the copyright notice.

## Not in the archive

OpenMP (the LLVM runtime of the perception add-on is Apache-2.0 with LLVM exceptions): MoveIt is built without it, see the README. Eigen and Boost are the core's.
