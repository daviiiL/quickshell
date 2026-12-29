pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import qs.common
import qs.services
import qs.widgets

Item {
    id: root

    property string name: ""
    property string toolState: "done"
    property bool outlined: false
    readonly property Item frame: box

    readonly property bool running: toolState === "running"
    readonly property bool failed: toolState === "failed"
    readonly property int fixedWidth: 7 + icon.width + 6 + 9

    implicitHeight: Math.max(24, label.implicitHeight + 8)

    Rectangle {
        id: box
        width: Math.min(root.fixedWidth + Math.ceil(label.implicitWidth), root.width)
        height: root.implicitHeight
        radius: Theme.ui.radius.sm
        color: "transparent"
        border.width: Theme.ui.mainBarHairWidth
        border.color: Colors.hair

        MessageOutline {
            visible: root.outlined
        }

        MaterialSymbol {
            id: icon
            anchors {
                left: parent.left
                leftMargin: 7
                verticalCenter: parent.verticalCenter
            }
            icon: root.running ? "progress_activity" : root.failed ? "close" : "check"
            iconRole: "sm"
            fontColor: root.running ? PanelTheme.primary : root.failed ? PanelTheme.alert : PanelTheme.success
            rotation: root.running ? spin.angle : 0
        }

        NumberAnimation {
            id: spin
            property real angle: 0
            target: spin
            property: "angle"
            running: root.running && root.visible && Opencode.panelVisible
            from: 0
            to: 360
            duration: 1000
            loops: Animation.Infinite
        }

        StyledText {
            id: label
            anchors {
                left: icon.right
                leftMargin: 6
                verticalCenter: parent.verticalCenter
            }
            width: parent.width - root.fixedWidth
            role: "caption"
            textFormat: Text.PlainText
            text: root.name
            color: Colors.inkDimmer
        }
    }
}
