#!/usr/bin/env bash
# OpenCV 4.14.0, the same version as Homebrew's opencv@4 that the prefix was
# tested with. (Ubuntu 24.04 ships 4.6.0, which predates this toolchain.)
#
# Main-repository modules only, like Ubuntu's libopencv-dev without the contrib
# modules. Image codecs and protobuf come from OpenCV's own 3rdparty copies,
# LAPACK from Accelerate, video I/O from AVFoundation: nothing from Homebrew.
# Python bindings are not built; Python users get cv2 from opencv-python.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/opencv/opencv/archive/refs/tags/4.14.0.tar.gz \
  ee8fb9b30eb60850431b4656447080e3737b56e45719c92b67f245950609f86e opencv-4.14.0.tar.gz)"
unpack "$tgz" "$DEPS/src/opencv"
cmake_install "$DEPS/src/opencv" "$DEPS/opencv" \
  -DBUILD_SHARED_LIBS=ON -DCMAKE_INSTALL_RPATH=@loader_path \
  -DBUILD_TESTS=OFF -DBUILD_PERF_TESTS=OFF -DBUILD_EXAMPLES=OFF -DBUILD_DOCS=OFF \
  -DBUILD_opencv_apps=OFF -DBUILD_JAVA=OFF -DBUILD_opencv_python3=OFF \
  -DBUILD_opencv_python2=OFF -DBUILD_opencv_python_bindings_generator=OFF \
  -DBUILD_opencv_java_bindings_generator=OFF -DBUILD_opencv_js_bindings_generator=OFF \
  -DBUILD_opencv_objc_bindings_generator=OFF -DBUILD_opencv_world=OFF \
  -DBUILD_ZLIB=OFF -DBUILD_PNG=ON -DBUILD_JPEG=ON -DBUILD_TIFF=ON -DBUILD_WEBP=ON \
  -DBUILD_OPENJPEG=ON -DBUILD_PROTOBUF=ON -DBUILD_OPENEXR=OFF -DWITH_OPENEXR=OFF \
  -DWITH_FFMPEG=OFF -DWITH_GSTREAMER=OFF -DWITH_AVFOUNDATION=ON -DWITH_QT=OFF \
  -DWITH_OPENGL=OFF -DWITH_VTK=OFF -DWITH_EIGEN=OFF -DWITH_TBB=OFF -DWITH_OPENCL=OFF \
  -DWITH_IPP=OFF -DWITH_ITT=OFF -DWITH_1394=OFF -DWITH_GTK=OFF -DWITH_LAPACK=ON \
  -DOPENCV_GENERATE_PKGCONFIG=ON -DOPENCV_ENABLE_NONFREE=OFF \
  -DOPENCV_LIB_INSTALL_PATH=lib -DOPENCV_CONFIG_INSTALL_PATH=lib/cmake/opencv4
# The install already puts the licences of the third-party code it built (libpng, libjpeg-turbo,
# libtiff, libopenjp2, protobuf, ADE, ...) into share/licenses/opencv4; add OpenCV's own, those of
# libwebp and quirc, which the install leaves out, and KleidiCV's: on arm64 OpenCV downloads KleidiCV
# 26.03 (hal/kleidicv/kleidicv.cmake) while configuring and links it in statically, and its build
# directory is gone by now, so the same tarball (same checksum as OpenCV's MD5 pin) is read again.
kleidi="$(fetch https://gitlab.arm.com/kleidi/kleidicv/-/archive/26.03/kleidicv-26.03.tar.gz \
  1bb4078fd215565f3906c33f76a00e7b843328965230d765afcd0d51141c434f)"
unpack "$kleidi" "$DEPS/src/kleidicv"
install_licenses "$DEPS/opencv" opencv4 "$DEPS/src/opencv/LICENSE" "$DEPS/src/opencv/COPYRIGHT" \
  "$DEPS/src/opencv/3rdparty/libwebp/COPYING" "$DEPS/src/opencv/3rdparty/quirc/LICENSE" \
  "kleidicv-LICENSE-Apache-2.0.txt=$DEPS/src/kleidicv/LICENSES/Apache-2.0.txt"
license_info "$DEPS/opencv" opencv4 4.14.0 "Apache-2.0 (bundled libraries: share/licenses/opencv4)"
