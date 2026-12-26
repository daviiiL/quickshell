pragma ComponentBehavior: Bound

import QtQuick
import qs.common
import qs.services
import qs.widgets

Item {
    id: root

    implicitHeight: column.implicitHeight
    implicitWidth: 560

    Rectangle {
        id: accent
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 2
        color: Colors.barAccent
    }

    Column {
        id: column
        anchors.left: accent.right
        anchors.right: parent.right
        anchors.leftMargin: 10
        spacing: 8

        StyledText {
            id: label
            width: parent.width
            role: "body"
            caps: true
            text: Authentication.coolingDown
                    ? ("INCORRECT · RETRY IN " + Authentication.cooldownRemaining)
                    : (Authentication.showFailure ? "INCORRECT" : "PASSWORD")
            color: (Authentication.coolingDown || Authentication.showFailure)
                      ? Colors.error
                      : Colors.inkDimmer
        }

        Rectangle {
            id: field
            width: parent.width
            height: Math.max(46, Theme.font.roles.heading.lineHeight + 24)
            radius: Theme.ui.radius.sm
            border.width: 1
            border.color: Colors.hairHot
            color: Colors.surfaceContainerLow
            opacity: input.readOnly ? 0.65 : 1
            Behavior on opacity { NumberAnimation { duration: 150 } }

            transform: Translate { id: shake; x: 0 }

            TextInput {
                id: input
                anchors.fill: parent
                leftPadding: 14
                rightPadding: 14
                verticalAlignment: TextInput.AlignVCenter
                echoMode: TextInput.Password
                readOnly: Authentication.unlockInProgress || Authentication.coolingDown
                color: Colors.fgSurface
                selectionColor: Colors.barAccent
                selectedTextColor: Colors.surfaceContainerLowest
                font: Theme.font.fonts.heading

                text: Authentication.currentPassword
                onTextChanged: {
                    if (text !== Authentication.currentPassword)
                        Authentication.currentPassword = text;
                }

                Keys.onReturnPressed: Authentication.tryUnlock()
                Keys.onEnterPressed: Authentication.tryUnlock()
                Keys.onEscapePressed: Authentication.reset()

                Component.onCompleted: input.forceActiveFocus()
            }
        }
    }

    Connections {
        target: Authentication

        function onShouldReFocus(): void {
            input.forceActiveFocus();
        }

        function onFailed(): void {
            failAnim.restart();
            input.forceActiveFocus();
        }

        function onUnlocked(): void {
            successAnim.restart();
        }
    }

    ParallelAnimation {
        id: failAnim

        SequentialAnimation {
            NumberAnimation { target: shake; property: "x"; to:  8; duration: 50; easing.type: Easing.OutQuad }
            NumberAnimation { target: shake; property: "x"; to: -8; duration: 50; easing.type: Easing.OutQuad }
            NumberAnimation { target: shake; property: "x"; to:  6; duration: 50; easing.type: Easing.OutQuad }
            NumberAnimation { target: shake; property: "x"; to: -6; duration: 50; easing.type: Easing.OutQuad }
            NumberAnimation { target: shake; property: "x"; to:  3; duration: 40; easing.type: Easing.OutQuad }
            NumberAnimation { target: shake; property: "x"; to: -3; duration: 40; easing.type: Easing.OutQuad }
            NumberAnimation { target: shake; property: "x"; to:  0; duration: 40; easing.type: Easing.OutQuad }
        }

        SequentialAnimation {
            ColorAnimation { target: accent; property: "color"; to: Colors.error; duration: 80 }
            PauseAnimation { duration: 200 }
            ColorAnimation { target: accent; property: "color"; to: Colors.barAccent; duration: 300 }
        }

        SequentialAnimation {
            ColorAnimation { target: field; property: "border.color"; to: Colors.error; duration: 80 }
            PauseAnimation { duration: 200 }
            ColorAnimation { target: field; property: "border.color"; to: Colors.hairHot; duration: 300 }
        }
    }

    SequentialAnimation {
        id: successAnim
        ColorAnimation { target: accent; property: "color"; to: Colors.live; duration: 120 }
        PauseAnimation { duration: 150 }
        ColorAnimation { target: accent; property: "color"; to: Colors.barAccent; duration: 250 }
    }
}
