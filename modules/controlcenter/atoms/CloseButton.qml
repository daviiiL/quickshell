pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    property string icon: "close"
    property bool outlined: false

    signal activated()

    readonly property bool hot: mouseArea.containsMouse
    property real hotK: root.hot ? 1 : 0
    Behavior on hotK { NumberAnimation { duration: Theme.anim.durations.xs * 0.6 } }

    implicitWidth: 30
    implicitHeight: 30
    Layout.preferredWidth: 30
    Layout.preferredHeight: 30
    Layout.alignment: Qt.AlignVCenter
    radius: Theme.ui.radius.sm
    color: root.outlined ? Qt.alpha(Colors.fgSurface, 0.04 * root.hotK) : "transparent"
    border.width: 1
    border.color: root.outlined
        ? Qt.tint(Colors.hairHot, Qt.alpha(Colors.lineOn, root.hotK))
        : Qt.alpha(Colors.hairHot, root.hotK)

    MaterialSymbol {
        anchors.centerIn: parent
        icon: root.icon
        iconRole: root.outlined ? "sm" : "md"
        fontColor: Qt.tint(Colors.inkDim, Qt.alpha(Colors.fgSurface, root.hotK))
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
