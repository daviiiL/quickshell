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
    property bool filled: false
    property bool disclosure: false
    property bool linked: false
    signal toggled()
    readonly property Item frame: box

    readonly property bool running: toolState === "running"
    readonly property bool failed: toolState === "failed"
    readonly property bool green: filled && !failed
    readonly property color fill: GlobalStates.darkMode ? Qt.tint("#050505", Qt.alpha(Colors.success, 0.38)) : Qt.alpha(PanelTheme.success, 0.20)
    readonly property color fillHover: GlobalStates.darkMode ? Qt.tint("#050505", Qt.alpha(Colors.success, 0.48)) : Qt.alpha(PanelTheme.success, 0.28)
    readonly property color fillBorder: GlobalStates.darkMode ? Qt.tint(fill, Qt.alpha("#96c9a6", 0.18)) : Qt.alpha(PanelTheme.success, 0.56)
    readonly property color fillLabel: GlobalStates.darkMode ? "#d3ead9" : Qt.tint(PanelTheme.success, Qt.alpha(Colors.fgSurface, 0.50))
    readonly property color fillIcon: GlobalStates.darkMode ? "#96c9a6" : Qt.tint(PanelTheme.success, Qt.alpha(Colors.fgSurface, 0.25))
    readonly property int fixedWidth: 7 + icon.width + 6 + 9

    implicitHeight: Math.max(24, label.implicitHeight + 8)

    Rectangle {
        id: box
        x: PanelTheme.readingInset(root.width)
        width: Math.min(root.fixedWidth + Math.ceil(label.implicitWidth), root.width, PanelTheme.proseWidth)
        height: root.implicitHeight
        radius: Theme.ui.radius.sm
        color: toggle.enabled && toggle.containsMouse ? (root.green ? root.fillHover : Colors.wellOn)
            : root.green ? root.fill
            : !GlobalStates.darkMode ? "transparent" : root.failed ? Qt.alpha(PanelTheme.alert, 0.08)
            : root.running ? Qt.alpha(PanelTheme.primary, 0.08) : "#121214"
        border.width: Theme.ui.mainBarHairWidth
        border.color: toggle.activeFocus ? PanelTheme.primary : root.green ? root.fillBorder : GlobalStates.darkMode ? "#2b2b2f" : Colors.hair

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
            icon: root.filled && root.failed ? "close" : root.linked ? "subdirectory_arrow_right" : root.disclosure ? (root.toolState === "expanded" ? "expand_less" : "expand_more")
                : root.running ? "progress_activity" : root.failed ? "close" : "check"
            iconRole: "sm"
            fontColor: root.disclosure ? Colors.inkDim : root.running ? PanelTheme.primary : root.failed ? PanelTheme.alert
                : root.green || GlobalStates.darkMode ? root.fillIcon : PanelTheme.success
            rotation: spin.running ? spin.angle : 0
        }

        NumberAnimation {
            id: spin
            property real angle: 0
            target: spin
            property: "angle"
            running: root.running && icon.icon === "progress_activity" && root.visible && Opencode.panelVisible
            from: 0
            to: 360
            duration: 1000
            loops: Animation.Infinite
        }

        StyledText {
            id: label
            typeScale: PanelTheme.chatFont
            anchors {
                left: icon.right
                leftMargin: 6
                verticalCenter: parent.verticalCenter
            }
            width: parent.width - root.fixedWidth
            role: "caption"
            textFormat: Text.PlainText
            text: root.name
            color: root.green ? root.fillLabel : PanelTheme.author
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
