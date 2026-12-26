pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    property string text: ""
    property bool available: true

    signal clicked()

    readonly property bool hot: root.available && mouseArea.containsMouse
    property real hotK: root.hot ? 1 : 0
    Behavior on hotK { NumberAnimation { duration: Theme.anim.durations.xs * 0.6 } }

    implicitWidth: label.implicitWidth + 28
    implicitHeight: 30
    Layout.alignment: Qt.AlignVCenter
    Layout.minimumWidth: root.implicitWidth

    radius: 3
    color: Qt.alpha(Colors.fgSurface, 0.04 * root.hotK)
    border.width: 1
    border.color: Qt.tint(Colors.hairHot, Qt.alpha(Colors.lineOn, root.hotK))

    StyledText {
        id: label
        anchors.centerIn: parent
        role: "bodyStrong"
        text: root.text
        color: root.available ? Colors.fgSurface : Colors.inkDimmer
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: root.available
        cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.available) root.clicked()
    }
}
