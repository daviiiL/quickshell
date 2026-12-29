import QtQuick
import qs.common

Rectangle {
    anchors.fill: parent
    anchors.margins: -Theme.ui.mainBarHairWidth
    radius: parent.radius + Theme.ui.mainBarHairWidth
    topLeftRadius: parent.topLeftRadius + Theme.ui.mainBarHairWidth
    topRightRadius: parent.topRightRadius + Theme.ui.mainBarHairWidth
    color: "transparent"
    border.width: Theme.ui.mainBarHairWidth
    border.color: Colors.inkDim
}
