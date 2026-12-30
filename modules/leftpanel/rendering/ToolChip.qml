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
    property bool disclosure: false
    property bool linked: false
    signal toggled()
    readonly property Item frame: box

    readonly property bool running: toolState === "running"
    readonly property bool failed: toolState === "failed"
    readonly property int fixedWidth: 7 + icon.width + 6 + 9

    implicitHeight: Math.max(24, label.implicitHeight + 8)

    Rectangle {
        id: box
        x: PanelTheme.readingInset(root.width)
        width: Math.min(root.fixedWidth + Math.ceil(label.implicitWidth), root.width, PanelTheme.proseWidth)
        height: root.implicitHeight
        radius: Theme.ui.radius.sm
        color: toggle.enabled && toggle.containsMouse ? Colors.wellOn
            : !GlobalStates.darkMode ? "transparent" : root.failed ? Qt.alpha(PanelTheme.alert, 0.08)
            : root.running ? Qt.alpha(PanelTheme.primary, 0.08) : "#121214"
        border.width: Theme.ui.mainBarHairWidth
        border.color: toggle.activeFocus ? PanelTheme.primary : GlobalStates.darkMode ? "#2b2b2f" : Colors.hair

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
            textFormat: Text.PlainText
            icon: root.linked ? "subdirectory_arrow_right" : root.disclosure ? (root.toolState === "expanded" ? "expand_less" : "expand_more")
                : root.running ? "progress_activity" : root.failed ? "close" : "check"
            iconRole: "sm"
            fontColor: root.disclosure ? Colors.inkDim : root.running ? PanelTheme.primary : root.failed ? PanelTheme.alert
                : GlobalStates.darkMode ? "#96c9a6" : PanelTheme.success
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
            color: PanelTheme.author
        }

        MouseArea {
            id: toggle
            anchors.fill: parent
            enabled: root.disclosure || root.linked
            hoverEnabled: enabled
            cursorShape: Qt.PointingHandCursor
            activeFocusOnTab: enabled
            Accessible.role: Accessible.Button
            Accessible.name: root.name
            Accessible.ignored: !enabled
            Accessible.onPressAction: if (enabled) root.toggled()
            onClicked: root.toggled()
            Keys.onReturnPressed: root.toggled()
            Keys.onSpacePressed: root.toggled()
        }
    }
}
