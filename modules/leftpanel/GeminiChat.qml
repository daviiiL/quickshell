pragma ComponentBehavior: Bound

import QtQuick
import qs.common
import qs.services
import qs.widgets

Item {
    id: root

    readonly property bool blocked: Gemini.state === "needs-key" || Gemini.state === "keyring-locked" || Gemini.state === "no-keyring"

    Item {
        id: hero
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: 200

        OrbitalAvatar {
            anchors.fill: parent
            state: Gemini.state
            running: GlobalStates.leftPanelOpen
        }

        StyledText {
            anchors {
                left: parent.left
                top: parent.top
                leftMargin: 18
                topMargin: 16
            }
            role: "caption"
            caps: true
            text: "◆ Gemini"
            color: Colors.inkDimmer
        }

        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: Theme.ui.mainBarHairWidth
            color: Colors.hair
        }
    }

    StatusLine {
        id: status
        anchors {
            top: hero.bottom
            left: parent.left
            right: parent.right
        }
    }

    Composer {
        id: composer
        anchors {
            bottom: parent.bottom
            left: parent.left
            right: parent.right
        }
    }

    ChatLog {
        anchors {
            top: status.bottom
            bottom: composer.top
            left: parent.left
            right: parent.right
        }
        visible: !root.blocked
    }

    NeedsKeyPrompt {
        anchors {
            top: status.bottom
            bottom: composer.top
            left: parent.left
            right: parent.right
        }
        visible: root.blocked
        state: Gemini.state
    }
}
