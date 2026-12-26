pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Item {
    id: root

    required property var keys
    required property string label
    required property bool firstRow

    implicitHeight: content.implicitHeight + 20

    Rectangle {
        id: rowBg
        anchors.fill: parent
        color: rowMouse.containsMouse ? Colors.surfaceContainerLow : "transparent"

        Behavior on color {
            ColorAnimation { duration: 150; easing.type: Easing.InOutQuad }
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 1
        color: Colors.hair
        visible: !root.firstRow
    }

    RowLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 14

        Row {
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            Repeater {
                model: root.keys
                delegate: Rectangle {
                    required property string modelData

                    height: Math.max(18, chipText.implicitHeight + 2)
                    width: Math.max(18, chipText.implicitWidth + 10)
                    border.width: 1
                    border.color: rowMouse.containsMouse ? Colors.hairHot : Colors.hair
                    radius: Theme.ui.radius.sm
                    color: "transparent"

                    StyledText {
                        id: chipText
                        anchors.centerIn: parent
                        role: "caption"
                        text: parent.modelData
                        color: Colors.inkDim
                    }
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.alignment: Qt.AlignVCenter
            role: "body"
            text: root.label
            color: Colors.fgSurface
            horizontalAlignment: Text.AlignRight
        }
    }

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }
}
