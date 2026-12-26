pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    property string text: ""

    implicitWidth: label.implicitWidth + 10
    implicitHeight: label.implicitHeight + 2
    Layout.alignment: Qt.AlignVCenter
    radius: 3
    color: "transparent"
    border.width: 1
    border.color: Colors.hairHot

    StyledText {
        id: label
        anchors.centerIn: parent
        role: "caption"
        text: root.text
        tooltipWhenTruncated: false
    }
}
