pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    required property string icon
    required property string label
    property string sub: ""
    property bool on: false
    property bool available: true

    signal activated()

    readonly property bool isOn: root.on && root.available
    readonly property bool hot: root.available && mouseArea.containsMouse

    property real hotK: root.hot ? 1 : 0
    property real onK: root.isOn ? 1 : 0
    Behavior on hotK { NumberAnimation { duration: Theme.anim.durations.xs * 0.6 } }
    Behavior on onK { NumberAnimation { duration: Theme.anim.durations.xs * 0.6 } }

    readonly property color ink: !root.available ? Colors.inkDimmer : (root.isOn ? Colors.fgSurface : Colors.inkDim)

    implicitHeight: Math.max(96, col.implicitHeight + col.anchors.topMargin + col.anchors.bottomMargin)
    radius: Theme.ui.radius.sm
    color: root.available
        ? Qt.tint(Qt.tint(Colors.well, Qt.alpha(Colors.wellHot, root.hotK)), Qt.alpha(Colors.wellOn, root.onK))
        : "transparent"
    border.width: 1
    border.color: root.available
        ? Qt.tint(Qt.tint(Colors.line, Qt.alpha(Colors.hairHot, root.hotK)), Qt.alpha(Colors.lineOn, root.onK))
        : Colors.line

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 0

        MaterialSymbol {
            icon: root.icon
            iconRole: "lg"
            fill: root.isOn ? 1 : 0
            fontColor: root.available ? root.ink : Colors.inkFaint
        }

        StyledText {
            Layout.fillWidth: true
            Layout.topMargin: 8
            role: "bodyStrong"
            text: root.label
            color: root.ink
            wrapMode: Text.Wrap
            maximumLineCount: 2
        }

        Item { Layout.fillHeight: true }

        StyledText {
            visible: root.sub.length > 0
            Layout.fillWidth: true
            Layout.topMargin: 4
            role: "caption"
            text: root.sub
            color: root.isOn ? Colors.inkDim : Colors.inkDimmer
        }
    }

    Rectangle {
        x: -1
        y: 14
        width: 2
        height: root.height - 28
        topRightRadius: 1
        bottomRightRadius: 1
        color: Colors.barAccent
        opacity: root.onK
        visible: opacity > 0
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: root.available
        cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.available) root.activated()
    }
}
