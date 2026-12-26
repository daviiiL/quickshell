pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Item {
    id: root

    required property string state

    ColumnLayout {
        anchors.centerIn: parent
        width: parent.width - 64
        spacing: 10

        MaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            icon: root.state === "keyring-locked" ? "lock" : (root.state === "no-keyring" ? "key_off" : "key")
            iconRole: "xxl"
            fontColor: Colors.inkDim
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: parent.width
            role: "heading"
            text: root.state === "keyring-locked" ? "Keyring locked"
                : root.state === "no-keyring" ? "No keyring available"
                : "No API key set"
            color: Colors.fgSurface
        }

        StyledText {
            Layout.fillWidth: true
            role: "body"
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            text: root.state === "keyring-locked" ? "Unlock the login keyring, then reopen this panel."
                : root.state === "no-keyring" ? "Install and start gnome-keyring so the API key can be stored safely."
                : "Add your Gemini API key in AI settings to start chatting."
            color: Colors.inkDimmer
        }

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 4
            implicitWidth: openLabel.implicitWidth + 28
            implicitHeight: Math.max(32, openLabel.implicitHeight + 14)
            radius: Theme.ui.radius.md
            color: openArea.containsMouse ? Qt.alpha(Colors.primary, 0.14) : Colors.well
            border.width: Theme.ui.mainBarHairWidth
            border.color: openArea.containsMouse ? Colors.primary : Colors.hair

            StyledText {
                id: openLabel
                anchors.centerIn: parent
                role: "label"
                caps: true
                text: "AI settings"
                color: openArea.containsMouse ? Colors.primary : Colors.inkDim
            }

            MouseArea {
                id: openArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    GlobalStates.leftPanelOpen = false;
                    GlobalStates.controlCenterPane = "ai";
                    GlobalStates.openControlCenter("gemini");
                }
            }
        }
    }
}
