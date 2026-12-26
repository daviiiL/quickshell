pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common

Rectangle {
    id: root

    property bool checked: false
    property bool available: true

    signal toggled()

    property real onK: root.checked ? 1 : 0
    Behavior on onK { NumberAnimation { duration: Theme.anim.durations.xs * 0.75; easing.type: Easing.OutCubic } }

    implicitWidth: 34
    implicitHeight: 20
    Layout.preferredWidth: 34
    Layout.preferredHeight: 20
    Layout.minimumWidth: 34
    Layout.alignment: Qt.AlignVCenter
    radius: height / 2

    readonly property color onColor: root.available ? Colors.barAccent : Colors.inkFaint
    color: Qt.tint(Colors.raised, Qt.alpha(root.onColor, root.onK))
    border.width: 1
    border.color: Qt.tint(root.available ? Colors.hairHot : Colors.line, Qt.alpha(root.onColor, root.onK))

    Rectangle {
        width: 12
        height: 12
        radius: 6
        y: (root.height - height) / 2
        x: 3 + root.onK * (root.width - width - 6)
        color: root.checked ? Colors.raised : (root.available ? Colors.inkDimmer : Colors.inkFaint)
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        hoverEnabled: root.available
        cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.available) root.toggled()
    }
}
