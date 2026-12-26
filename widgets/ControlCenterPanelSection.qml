import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

ColumnLayout {
    id: root

    required property string title
    required property bool checked

    signal toggled

    property bool showConnectionCard: false
    property string connectionIcon: "wifi"
    property string connectionTitle: ""
    property string connectionSubtitle: ""

    property color titleColor: Colors.fgSurface
    property color bodyBg: Colors.surfaceContainerHigh
    property color accentColor: Colors.primary
    property color subtitleColor: Colors.fgSurfaceVariant

    property int topMargin: 0
    default property alias content: contentArea.data

    Layout.fillWidth: true
    Layout.topMargin: root.topMargin
    spacing: Theme.ui.padding.sm

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.ui.padding.md

        StyledText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            role: "title"
            text: root.title
            color: root.titleColor
        }

        StyledSwitchButton {
            checked: root.checked
            onClicked: root.toggled()
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 60
        visible: root.showConnectionCard
        color: root.bodyBg
        radius: Theme.ui.radius.md

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.ui.padding.md
            anchors.rightMargin: Theme.ui.padding.md
            spacing: Theme.ui.padding.md

            MaterialSymbol {
                icon: root.connectionIcon
                iconRole: "xl"
                fontColor: root.accentColor
                Layout.alignment: Qt.AlignVCenter
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    role: "heading"
                    text: root.connectionTitle
                    color: root.titleColor
                }

                StyledText {
                    Layout.fillWidth: true
                    role: "body"
                    text: root.connectionSubtitle
                    color: root.subtitleColor
                }
            }

            Item {
                Layout.fillWidth: true
            }

            MaterialSymbol {
                Layout.alignment: Qt.AlignVCenter
                icon: "check"
                iconRole: "xl"
                fontColor: root.accentColor
            }
        }
    }

    ColumnLayout {
        id: contentArea
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: children.length > 0
        spacing: 0
    }
}
