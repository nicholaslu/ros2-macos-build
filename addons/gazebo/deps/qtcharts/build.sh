#!/usr/bin/env bash
# Qt Charts 5.15.19, which gz-gui's plotting panel (TransportPlotting) and gz-sim's Plotting panel import (QtCharts 2.x in
# their QML, which is compiled into libgz-gui and libgz-sim as Qt resources). Built on the core's Qt plus qtquick (it needs
# QtQuick), as new files under the core's opt/qt5, like qtquick (qt_modules.sh).
#
# LICENCE: Qt Charts is offered under GPL-3.0 (or a later version the KDE Free Qt Foundation approves) or a commercial
# licence, NOT under the LGPL: the one GPL-only library of this add-on. It is a dependency of its own for that reason:
# its own licence directory (opt/qt5/share/licenses/qtcharts, with SOURCE), its own row in THIRD_PARTY_LICENSES-gazebo.md,
# and a file list that can be deleted (README, "The Gazebo add-on").
source "$(dirname "$0")/../../../common.sh"
source "$(dirname "$0")/../qt_modules.sh"
qt_start qtcharts qtquick
# Qt's published SHA-256 (download.qt.io/archive/qt/5.15/5.15.19/submodules/qtcharts-everywhere-opensource-src-5.15.19.tar.xz.sha256)
qt_module qtcharts 6cbe053a3127f6b6092c2a055cd468e7c9a1484bdc8320da564034c160a943f1
qt_finish qtcharts
qt_licenses qtcharts qtcharts
license_info "$QT_PREFIX" qtcharts "$QT_VER" "GPL-3.0-only (or a later version approved by the KDE Free Qt Foundation) or a commercial licence; no LGPL option: the one GPL-only library of this add-on"
# What THIRD_PARTY_LICENSES-gazebo.md says about it (tools/package.py puts <licence directory>/NOTE under "Notes"): facts, not legal advice.
cat > "$QT_PREFIX/share/licenses/qtcharts/NOTE" <<'NOTE'
Qt Charts is the one GPL-only library of this add-on: GPL-3.0 (or a later version approved by the KDE Free Qt Foundation) or a
commercial licence from The Qt Company; there is no LGPL option, and the other Qt modules here are LGPL-3.0. Gazebo's GUI loads
it only when a plotting panel (TransportPlotting, Plotting) is opened. Being in the same archive does not relicense the other
packages, which keep their own licences. Whoever distributes a program that uses Qt Charts has to meet the GPL for that program.
Whoever does not want it can delete opt/qt5/lib/QtCharts.framework, opt/qt5/qml/QtCharts, opt/qt5/lib/cmake/Qt5Charts,
opt/qt5/lib/pkgconfig/Qt5Charts.pc, the two opt/qt5/mkspecs/modules/*charts*.pri files and opt/qt5/share/licenses/qtcharts
(ros2-macos-addon check then reports them missing); only the two plotting panels stop working. The corresponding source (the tarball with its sha256, and the repository
and commit of the build script): opt/qt5/share/licenses/qtcharts/SOURCE.
NOTE
echo opt/qt5 > "$QT_PREFIX/.merge-into-core"
rm -rf "$QT_WORK"
