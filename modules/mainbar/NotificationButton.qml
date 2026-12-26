pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets

MainBarButton {
    id: root

    readonly property int unread: (typeof Notifications !== "undefined"
                                   && Notifications.unread !== undefined)
                                    ? Notifications.unread
                                    : 3

    readonly property string srcId: "notifications"
    active: GlobalStates.rightPanelOpen && GlobalStates.rightPanelSource === srcId

    onActivated: {
        if (GlobalStates.rightPanelOpen && GlobalStates.rightPanelSource === srcId) {
            GlobalStates.rightPanelOpen = false;
            GlobalStates.rightPanelSource = "";
        } else {
            GlobalStates.rightPanelSource = srcId;
            GlobalStates.rightPanelOpen = true;
        }
    }

    contentPadX: 9

    Item {
        id: bellWrap
        Layout.preferredWidth:  Theme.ui.mainBarIconSize
        Layout.preferredHeight: Theme.ui.mainBarIconSize

        TintedIcon {
            anchors.fill: parent
            name: "bell"
            color: root.hovered ? Colors.fgSurface : Colors.inkDim
            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.InOutQuad } }
        }

        Rectangle {
            id: badge
            visible: root.unread > 0
            readonly property string label: root.unread > 9 ? "9+" : String(root.unread)

            height: Math.max(14, badgeText.implicitHeight - 2)
            width: Math.max(height, badgeText.implicitWidth + 7)
            radius: height / 2

            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: -width / 3
            anchors.topMargin: -height / 3

            color: root.hovered ? Colors.barAccent : Colors.inkDim
            Behavior on color { ColorAnimation { duration: 150 } }
            border.width: 1
            border.color: Colors.barBg

            StyledText {
                id: badgeText
                role: "label"
                anchors.centerIn: parent
                text: badge.label
                color: Colors.barBg
            }
        }
    }
}
