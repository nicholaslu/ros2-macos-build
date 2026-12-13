#include <cstdio>
#if __has_include(<cv_bridge/cv_bridge.hpp>)
#include <cv_bridge/cv_bridge.hpp>  // Jazzy and later
#else
#include <cv_bridge/cv_bridge.h>    // Humble
#endif
#include <opencv2/imgproc.hpp>
int main() {
  cv::Mat img(48, 64, CV_8UC3, cv::Scalar(10, 20, 30));
  cv::Mat gray; cv::cvtColor(img, gray, cv::COLOR_BGR2GRAY);
  auto msg = cv_bridge::CvImage(std_msgs::msg::Header(), "mono8", gray).toImageMsg();
  auto back = cv_bridge::toCvCopy(msg, "mono8");
  std::printf("cv_check %dx%d %s\n", back->image.cols, back->image.rows, msg->encoding.c_str());
  return back->image.cols == 64 ? 0 : 1;
}
