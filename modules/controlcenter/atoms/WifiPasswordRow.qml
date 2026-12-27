pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Item {
    id: root

    property bool busy: false
    property bool failed: false
    property bool showSeparator: false

    signal submitted(password: string)
    signal cancelled()

    readonly property bool canSubmit: !root.busy && field.text.length >= 8

    function submit(): void {
        if (root.canSubmit) root.submitted(field.text);
    }

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + 16

    onFailedChanged: {
        if (!root.failed) return;
        field.clear();
        field.forceActiveFocus();
    }

    Component.onCompleted: field.forceActiveFocus()

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 2
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            StyledTextField {
                id: field
                Layout.fillWidth: true
                implicitHeight: 30
                topPadding: 0
                bottomPadding: 0
                leftPadding: 10
                rightPadding: 10
                verticalAlignment: TextInput.AlignVCenter
                echoMode: TextInput.Password
                readOnly: root.busy
                placeholderText: "Password"
                selectionColor: Colors.hairHot
                background: Rectangle {
                    radius: Theme.ui.radius.sm
                    color: Colors.raised
                    border.width: 1
                    border.color: field.activeFocus ? Colors.lineOn : Colors.hairHot
                }

                Keys.onEscapePressed: root.cancelled()
                Keys.onReturnPressed: root.submit()
                Keys.onEnterPressed: root.submit()
            }

            GhostButton {
                text: "Cancel"
                onClicked: root.cancelled()
            }

            GhostButton {
                text: root.busy ? "Connecting…" : "Connect"
                available: root.canSubmit
                onClicked: root.submit()
            }
        }

        StyledText {
            visible: root.failed
            Layout.fillWidth: true
            role: "caption"
            text: "Couldn't connect. Check the password."
            color: Colors.warning
        }
    }

    Rectangle {
        visible: root.showSeparator
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: Colors.line
    }
}
