pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    property string icon: ""
    required property string name
    property string meta: ""
    property bool clickable: false
    property bool secure: false
    property string chipText: ""
    property string chipVariant: "default"
    property string trailingText: ""
    property bool showChevron: false
    property bool showSeparator: false

    property bool iconOn: false
    property string dot: ""
    property int signalStrength: -1
    property string actionText: ""
    property color nameColor: Colors.fgSurface

    signal activated()
    signal actionClicked()

    readonly property bool hot: root.clickable && mouseArea.containsMouse
    property real hotK: root.hot ? 1 : 0
    Behavior on hotK { NumberAnimation { duration: Theme.anim.durations.xs * 0.6 } }

    Layout.fillWidth: true
    implicitHeight: Math.max(50, row.implicitHeight + 14)

    color: Qt.alpha(Colors.wellHot, root.hotK)

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: root.clickable
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.clickable) root.activated()
    }

    RowLayout {
        id: row
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 12

        IconBadge {
            visible: root.icon.length > 0
            icon: root.icon
            on: root.iconOn
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            StyledText {
                Layout.fillWidth: true
                role: "bodyStrong"
                text: root.name
                color: root.nameColor
            }

            RowLayout {
                visible: root.meta.length > 0
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    visible: root.dot.length > 0
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 6
                    implicitHeight: 6
                    radius: 3
                    color: root.dot === "busy" ? Colors.busy : Colors.live
                }

                StyledText {
                    Layout.fillWidth: true
                    role: "caption"
                    text: root.meta
                }
            }
        }

        MaterialSymbol {
            visible: root.secure
            Layout.alignment: Qt.AlignVCenter
            icon: "lock"
            iconRole: "sm"
            fontColor: Colors.inkDimmer
        }

        Row {
            visible: root.signalStrength >= 0
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredHeight: 12
            spacing: 2

            Repeater {
                model: [4, 7, 10, 12]

                Rectangle {
                    required property int modelData
                    required property int index
                    anchors.bottom: parent.bottom
                    width: 3
                    height: modelData
                    radius: 1
                    color: root.signalStrength > index * 25 ? Colors.fgSurface : Colors.inkFaint
                }
            }
        }

        StyledText {
            visible: root.trailingText.length > 0
            Layout.alignment: Qt.AlignVCenter
            role: "caption"
            text: root.trailingText
            color: Colors.inkDim
        }

        Chip {
            visible: root.chipText.length > 0
            Layout.alignment: Qt.AlignVCenter
            text: root.chipText
            variant: root.chipVariant
        }

        GhostButton {
            visible: root.actionText.length > 0
            text: root.actionText
            onClicked: root.actionClicked()
        }

        MaterialSymbol {
            visible: root.showChevron
            Layout.alignment: Qt.AlignVCenter
            icon: "chevron_right"
            iconRole: "sm"
            fontColor: Colors.inkDimmer
        }
    }

    Rectangle {
        visible: root.showSeparator
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Colors.line
    }
}
