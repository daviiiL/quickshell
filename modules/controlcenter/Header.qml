pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets
import qs.modules.controlcenter.atoms

Item {
    id: root

    required property string label

    signal closeRequested()

    function focusSearch(): void {
        searchInput.forceActiveFocus();
    }

    Component.onCompleted: console.log("[ControlCenter.header] loaded")
    Component.onDestruction: console.log("[ControlCenter.header] unloaded")

    implicitHeight: 48

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Colors.line
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 12
        spacing: 12

        StyledText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            role: "heading"
            text: root.label
        }

        Rectangle {
            Layout.preferredWidth: 260
            Layout.preferredHeight: 30
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.ui.radius.sm
            color: Colors.well
            border.width: 1
            border.color: searchInput.activeFocus ? Colors.lineOn : Colors.line

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.IBeamCursor
                onPressed: searchInput.forceActiveFocus()
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                MaterialSymbol {
                    Layout.alignment: Qt.AlignVCenter
                    icon: "search"
                    iconRole: "sm"
                    fontColor: Colors.inkDimmer
                }

                TextInput {
                    id: searchInput
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    clip: true
                    font: Theme.font.fonts.body
                    color: Colors.fgSurface
                    selectionColor: Colors.hairHot
                    selectedTextColor: Colors.fgSurface
                    selectByMouse: true

                    StyledText {
                        anchors.fill: parent
                        visible: searchInput.text.length === 0
                        role: "body"
                        text: "Search settings"
                        color: Colors.inkDimmer
                        tooltipWhenTruncated: false
                    }
                }

                Keycap {
                    text: "/"
                }
            }
        }

        CloseButton {
            onActivated: root.closeRequested()
        }
    }
}
