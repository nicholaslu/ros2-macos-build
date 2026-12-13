#include <QLabel>
#include <QVBoxLayout>
#include <OgreVector3.h>
#include <rviz_common/panel.hpp>
#include <pluginlib/class_list_macros.hpp>
namespace smoke_rviz {
class SmokePanel : public rviz_common::Panel {
  Q_OBJECT
public:
  explicit SmokePanel(QWidget * parent = nullptr) : rviz_common::Panel(parent) {
    Ogre::Vector3 v(1, 2, 3);
    auto * l = new QVBoxLayout(this);
    l->addWidget(new QLabel(QString("smoke %1").arg(v.length())));
  }
};
}  // namespace smoke_rviz
#include "smoke_panel.moc"
PLUGINLIB_EXPORT_CLASS(smoke_rviz::SmokePanel, rviz_common::Panel)
