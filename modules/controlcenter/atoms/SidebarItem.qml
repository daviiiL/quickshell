pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    required property string label
    required property string icon
    property string meta: ""
    property bool active: false
    property int edgeInset: 10

    signal activated()

    readonly property bool hot: mouseArea.containsMouse
    property real hotK: root.hot ? 1 : 0
    Behavior on hotK { NumberAnimation { duration: Theme.anim.durations.xs * 0.6 } }

    Layout.fillWidth: true
    implicitHeight: Math.max(34, row.implicitHeight + 10)
    radius: Theme.ui.radius.sm
    color: Qt.alpha(Colors.fgSurface, root.active ? 0.06 : 0.04 * root.hotK)

    Rectangle {
        visible: root.active
        x: -root.edgeInset
        y: 10
        width: 2
        height: root.height - 20
        topRightRadius: 1
        bottomRightRadius: 1
        color: Colors.barAccent
    }

    RowLayout {
        id: row
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 10

        Rectangle {
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            Layout.alignment: Qt.AlignVCenter
            radius: 3
            color: root.active ? Colors.wellOn : Colors.well
            border.width: 1
            border.color: root.active ? Colors.hairHot : Colors.line

            MaterialSymbol {
                anchors.centerIn: parent
                icon: root.icon
                iconRole: "sm"
                fill: root.active ? 1 : 0
                fontColor: root.active ? Colors.fgSurface : Colors.inkDim
            }
        }

        StyledText {
            id: name
            Layout.preferredWidth: implicitWidth
            Layout.minimumWidth: 0
            Layout.fillWidth: false
            role: "bodyStrong"
            text: root.label
            color: (root.active || root.hot) ? Colors.fgSurface : Colors.inkDim
        }

        StyledText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            horizontalAlignment: Text.AlignRight
            visible: root.meta.length > 0
            role: "caption"
            text: root.meta
            font.features: { "tnum": 1 }
        }

        Item {
            visible: root.meta.length === 0
            Layout.fillWidth: true
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
