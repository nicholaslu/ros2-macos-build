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
