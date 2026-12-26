pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    required property bool dark
    required property string label
    property bool selected: false

    signal clicked()

    readonly property bool hot: mouseArea.containsMouse && !root.selected

    readonly property var pal: root.dark ? ({
        bg: "#0c0c0e", bar: "#0a0a0a", barLine: "#272727",
        win: "#0e0e10", winLine: "#1c1c1f", panel: "#161619", panelLine: "#3a3a3a"
    }) : ({
        bg: "#e4e0e9", bar: "#d4cfd9", barLine: "#d4cfd9",
        win: "#f5f2f7", winLine: "#c5bfcc", panel: "#fbf9fc", panelLine: "#c5bfcc"
    })

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + 16
    radius: Theme.ui.radius.sm
    color: "transparent"
    border.width: 1
    border.color: root.selected ? Colors.lineOn : (root.hot ? Colors.hairHot : Colors.line)

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 8
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 82
            radius: 3
            color: root.pal.bg
            clip: true

            Rectangle {
                width: parent.width
                height: 10
                color: root.pal.bar
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.pal.barLine }
            }

            Rectangle {
                x: 10
                y: 20
                width: parent.width * 0.58
                height: 46
                radius: 3
                color: root.pal.win
                border.width: 1
                border.color: root.pal.winLine
            }

            Rectangle {
                x: parent.width - width - 10
                y: 26
                width: parent.width * 0.30
                height: 48
                radius: 3
                color: root.pal.panel
                border.width: 1
                border.color: root.pal.panelLine
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 14
                implicitHeight: 14
                radius: 7
                color: "transparent"
                border.width: 1
                border.color: Colors.lineOn

                Rectangle {
                    visible: root.selected
                    anchors.centerIn: parent
                    width: 6
                    height: 6
                    radius: 3
                    color: Colors.fgSurface
                }
            }

            StyledText {
                Layout.fillWidth: true
                role: "bodyStrong"
                text: root.label
                color: root.selected ? Colors.fgSurface : Colors.inkDim
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.selected ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
