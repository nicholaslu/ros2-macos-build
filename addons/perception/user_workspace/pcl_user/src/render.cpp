// A cloud rendered off-screen by PCLVisualizer (VTK's Cocoa and OpenGL backend) into an image whose pixels are checked:
// a 20 x 20 grid of big red points in front of a blue background. Exit status 77: no usable OpenGL here (a virtual machine
// without a GPU, say): a skip, not a pass.
#include <pcl/point_types.h>
#include <pcl/visualization/pcl_visualizer.h>
#include <vtkImageData.h>
#include <vtkPointData.h>
#include <vtkRenderWindow.h>
#include <vtkUnsignedCharArray.h>
#include <vtkWindowToImageFilter.h>
#include <cstdio>
#include <cstring>

int main(int argc, char ** argv)
{
  // `render expect-green`: the same picture checked for the wrong colours; it must fail (smoke.sh proves the check can).
  const bool expect_green = argc > 1 && std::strcmp(argv[1], "expect-green") == 0;
  pcl::PointCloud<pcl::PointXYZRGB>::Ptr cloud(new pcl::PointCloud<pcl::PointXYZRGB>);
  for (int i = 0; i < 20; ++i) {
    for (int j = 0; j < 20; ++j) {
      pcl::PointXYZRGB p; p.x = 0.05f * i - 0.5f; p.y = 0.05f * j - 0.5f; p.z = 2.0f; p.r = 255; p.g = 0; p.b = 0;
      cloud->push_back(p);
    }
  }
  pcl::visualization::PCLVisualizer viewer("smoke", false);   // no interactor: nothing waits for a window
  vtkRenderWindow * win = viewer.getRenderWindow();
  win->SetOffScreenRendering(1);
  win->SetSize(96, 72);
  win->SetMultiSamples(0);
  viewer.setBackgroundColor(0, 0, 1);
  viewer.addPointCloud<pcl::PointXYZRGB>(cloud, "cloud");
  viewer.setPointCloudRenderingProperties(pcl::visualization::PCL_VISUALIZER_POINT_SIZE, 8, "cloud");
  viewer.setCameraPosition(0, 0, 0, 0, 0, 1, 0, 1, 0);
  win->Render();
  if (!win->SupportsOpenGL()) {
    std::printf("no usable OpenGL: %s\n", win->ReportCapabilities());
    return 77;
  }
  vtkNew<vtkWindowToImageFilter> grab;
  grab->SetInput(win);
  grab->SetInputBufferTypeToRGB();
  grab->ReadFrontBufferOff();
  grab->Update();
  vtkImageData * img = grab->GetOutput();
  int dims[3]; img->GetDimensions(dims);
  auto * px = vtkUnsignedCharArray::SafeDownCast(img->GetPointData()->GetScalars());
  if (!px || px->GetNumberOfComponents() != 3 || dims[0] * dims[1] != 96 * 72) {
    std::printf("unexpected image: %dx%d\n", dims[0], dims[1]);
    return 1;
  }
  long red = 0, blue = 0, other = 0;
  for (vtkIdType i = 0; i < px->GetNumberOfTuples(); ++i) {
    unsigned char c[3]; px->GetTypedTuple(i, c);
    if (c[0] > 200 && c[1] < 60 && c[2] < 60) {++red;}
    else if (c[2] > 200 && c[0] < 60 && c[1] < 60) {++blue;}
    else {++other;}
  }
  const long all = static_cast<long>(px->GetNumberOfTuples());
  std::printf("render: %dx%d image, %ld red, %ld blue, %ld other of %ld pixels\n", dims[0], dims[1], red, blue, other, all);
  // The grid fills a good part of the picture (about 1 m square at 2 m with a 30 degree view): some red, much blue, all of it one or the other.
  if (expect_green) {std::printf("expected green pixels, the image has none\n"); return 1;}
  return (red > all / 20 && blue > all / 5 && red + blue > all * 9 / 10) ? 0 : 1;
}
