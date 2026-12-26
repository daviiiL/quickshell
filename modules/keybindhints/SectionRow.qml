pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Item {
    id: root

    required property string name
    required property var rows
    property bool lastSection: false

    implicitHeight: column.implicitHeight

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        // Section head — mirrors WifiSection.qml: RowLayout + margins + fillWidth spacer
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.topMargin: 10
            Layout.bottomMargin: 8
            spacing: 12

            StyledText {
                Layout.alignment: Qt.AlignVCenter
                role: "label"
                text: root.name
                color: Colors.inkDimmer
            }

            Item { Layout.fillWidth: true }

            StyledText {
                Layout.alignment: Qt.AlignVCenter
                role: "caption"
                text: root.rows.length
                color: Colors.inkDim
            }
        }

        Repeater {
            model: root.rows
            delegate: RowItem {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                firstRow: index === 0
                keys: modelData.keys
                label: modelData.label
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Colors.hair
            visible: !root.lastSection
        }
    }
}
