pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Item {
    id: root

    property string iconSymbol: "info"
    required property string label
    property string sub: ""
    property bool showSeparator: false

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
            icon: root.iconSymbol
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
            }

            StyledText {
                visible: root.sub.length > 0
                Layout.fillWidth: true
                role: "caption"
                text: root.sub
            }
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
