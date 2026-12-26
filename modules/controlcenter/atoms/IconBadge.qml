pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    property string icon: ""
    property url image: ""
    property bool on: false
    property bool available: true
    property int size: 30
    property string iconRole: "md"

    implicitWidth: root.size
    implicitHeight: root.size
    Layout.preferredWidth: root.size
    Layout.preferredHeight: root.size
    Layout.alignment: Qt.AlignVCenter

    radius: Theme.ui.radius.sm
    color: Colors.raised
    border.width: 1
    border.color: root.on ? Colors.lineOn : Colors.line

    Image {
        id: img
        anchors.centerIn: parent
        width: Math.round(root.size * 0.6)
        height: width
        sourceSize.width: width
        sourceSize.height: height
        fillMode: Image.PreserveAspectFit
        smooth: true
        source: root.image
        visible: root.image != "" && status === Image.Ready
        opacity: root.available ? 1 : 0.4
    }

    MaterialSymbol {
        anchors.centerIn: parent
        visible: !img.visible
        icon: root.icon
        iconRole: root.iconRole
        fill: root.on ? 1 : 0
        fontColor: !root.available ? Colors.inkFaint : (root.on ? Colors.fgSurface : Colors.inkDim)
    }
}
