pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets

ColumnLayout {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: 0

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 14
        Layout.rightMargin: 14
        Layout.topMargin: 10
        Layout.bottomMargin: 8
        spacing: 8

        StyledText {
            role: "label"
            text: "Notifications"
            color: Colors.inkDimmer
        }

        StyledText {
            role: "caption"
            text: Notifications.list.length
            color: Colors.inkDim
        }

        Item { Layout.fillWidth: true }

        Rectangle {
            Layout.preferredHeight: Math.max(22, muteLabel.implicitHeight + 6)
            implicitWidth: muteLabel.implicitWidth + 16
            radius: 3
            color: muteMa.containsMouse ? Colors.surfaceContainerLow : "transparent"
            border.color: Notifications.silent ? Colors.hairHot : Colors.hair
            border.width: Theme.ui.mainBarHairWidth
            Behavior on color        { ColorAnimation { duration: Theme.anim.durations.xs } }
            Behavior on border.color { ColorAnimation { duration: Theme.anim.durations.xs } }

            StyledText {
                id: muteLabel
                role: "caption"
                anchors.centerIn: parent
                text: Notifications.silent ? "Muted" : "Mute"
                color: Notifications.silent ? Colors.fgSurface : Colors.inkDim
            }

            MouseArea {
                id: muteMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Notifications.silent = !Notifications.silent
            }
        }

        Rectangle {
            Layout.preferredHeight: Math.max(22, clearLabel.implicitHeight + 6)
            implicitWidth: clearLabel.implicitWidth + 16
            radius: 3
            color: clearMa.containsMouse ? Colors.surfaceContainerLow : "transparent"
            border.color: clearMa.containsMouse ? Colors.hairHot : Colors.hair
            border.width: Theme.ui.mainBarHairWidth
            Behavior on color        { ColorAnimation { duration: Theme.anim.durations.xs } }
            Behavior on border.color { ColorAnimation { duration: Theme.anim.durations.xs } }

            StyledText {
                id: clearLabel
                role: "caption"
                anchors.centerIn: parent
                text: "Clear"
                color: clearMa.containsMouse ? Colors.fgSurface : Colors.inkDim
                Behavior on color { ColorAnimation { duration: Theme.anim.durations.xs } }
            }

            MouseArea {
                id: clearMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Notifications.discardAllNotifications()
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Theme.ui.mainBarHairWidth
        color: Colors.hair
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: Notifications.appNameList.length === 0

        StyledText {
            role: "body"
            anchors.centerIn: parent
            text: "No notifications"
            color: Colors.inkDimmer
        }
    }

    ListView {
        id: list
        visible: Notifications.appNameList.length > 0
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 0
        model: Notifications.appNameList
        boundsBehavior: Flickable.StopAtBounds

        delegate: NotificationGroup {
            required property var modelData
            width: list.width
            group: Notifications.groupsByAppName[modelData]
        }
    }
}
