#!/usr/bin/env bash
# Qt Quick for gz-gui (all of Gazebo's GUI is QML): qtdeclarative, qtquickcontrols (1, with Dialogs and
# Extras), qtquickcontrols2 (with Qt.labs.platform), qtgraphicaleffects and qtlocation (QtPositioning, the
# NavSat map plugin), 5.15.19 like the core's Qt, built with the core's qmake. All LGPL-3.0 (or GPL).
#
# Qt Charts, which the plotting panels of the GUI import, has another licence (GPL-3.0 only) and is the dependency
# qtcharts. How the modules are built and left as new files under the core's opt/qt5: qt_modules.sh.
source "$(dirname "$0")/../../../common.sh"
source "$(dirname "$0")/../qt_modules.sh"
# SHA-256 of the tarballs (equal to the .sha256 files next to them at download.qt.io, and their MD5 to md5sums.txt).
qt_start qtquick
qt_module qtdeclarative 71ea562ac01b045f062df8d421120a3a52733b84f2ee3f526db106fabd70720d
qt_module qtquickcontrols d1182b44d1e60cc653f831e6bb264b74db78946b4cbc6c82a5385d65edafcdc6
qt_module qtquickcontrols2 eb8e76d3b5f811e96cc80328dc173b97d045734d956712c96834f7b73a95687b
qt_module qtgraphicaleffects cec6982b4f18909f2eea03a5afd44e0c45c9274bede7e2703683e7413fe05b26
# qtlocation: no Mapbox GL renderer (a large bundled C++ engine); the tile-based map plugins stay.
qt_module qtlocation d521e36220e061ebfc4109fcbfa4092e861ed1ca54229ffee2eafa1e26f45fd8 -- -no-feature-geoservices_mapboxgl
qt_finish qtquick
qt_licenses qtquick qtdeclarative qtquickcontrols qtquickcontrols2 qtgraphicaleffects qtlocation
license_info "$QT_PREFIX" qtquick "$QT_VER" "LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only, at the recipient's choice (Qt; bundled third-party code: its own licences, see qt_attribution.json); shared libraries (frameworks) here"
echo opt/qt5 > "$QT_PREFIX/.merge-into-core"
rm -rf "$QT_WORK"
