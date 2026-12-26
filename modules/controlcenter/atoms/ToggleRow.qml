pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Item {
    id: root

    required property string label
    property string sub: ""
    property string icon: ""
    property bool checked: false
    property bool available: true
    property bool showSeparator: false

    signal toggled()

    Layout.fillWidth: true
    implicitHeight: Math.max(50, row.implicitHeight + 14)

    RowLayout {
        id: row
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 12

        IconBadge {
            visible: root.icon.length > 0
            icon: root.icon
            available: root.available
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            StyledText {
                Layout.fillWidth: true
                role: "bodyStrong"
                text: root.label
                color: root.available ? Colors.fgSurface : Colors.inkDimmer
            }

            StyledText {
                visible: root.sub.length > 0
                Layout.fillWidth: true
                role: "caption"
                text: root.sub
            }
        }

        SettingsSwitch {
            checked: root.checked
            available: root.available
            onToggled: root.toggled()
        }
    }

    Rectangle {
        visible: root.showSeparator
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Colors.line
    }
}
