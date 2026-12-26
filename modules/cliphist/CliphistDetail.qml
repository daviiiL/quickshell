pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Item {
    id: root

    required property var entry
    required property string decodedText
    required property string query

    signal picked()
    signal deleted()

    Rectangle {
        anchors.fill: parent
        color: Colors.raisedSide
    }

     ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: Theme.font.rem
        anchors.bottomMargin: Math.round(Theme.font.rem * 8 / 7)
        spacing: 8
        visible: !!root.entry

        RowLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.alignment: Qt.AlignVCenter
                role: "caption"
                caps: true
                text: {
                    const t = (root.entry?.type ?? "TXT").toUpperCase();
                    const len = root.decodedText
                        ? root.decodedText.length
                        : (root.entry?.preview?.length ?? 0);
                    return `${t} · ${len} chars`;
                }
                color: Colors.inkDimmer
            }

            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

            StyledText {
                Layout.alignment: Qt.AlignVCenter
                role: "caption"
                text: root.entry ? "#" + root.entry.id : ""
                color: Colors.inkDimmer
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: bodyText.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: bodyText.implicitHeight > height

            StyledText {
                id: bodyText
                width: parent.width
                role: "body"
                text: {
                    if (root.entry?.type === "img") return "[binary content]";
                    if (root.decodedText.length === 0) return "DECODING…";
                    return StringUtils.highlightSubstring(root.decodedText, root.query, Colors.warning);
                }
                textFormat: Text.StyledText
                color: Colors.fgSurface
                font.family: "JetBrains Mono"
                wrapMode: Text.WrapAnywhere
                maximumLineCount: 2147483647
                elide: Text.ElideNone
                verticalAlignment: Text.AlignTop
                tooltipWhenTruncated: false
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            ActionChip {
                icon: "content_copy"
                label: "Copy"
                onClicked: root.picked()
            }

            ActionChip {
                icon: "delete"
                label: "Delete"
                danger: true
                onClicked: root.deleted()
            }

            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
        }
    }

    component ActionChip: Rectangle {
        id: chip
        property string icon
        property string label
        property bool danger: false
        signal clicked()

        Layout.preferredHeight: 24
        implicitWidth: chipRow.implicitWidth + 18
        radius: Theme.ui.radius.sm
        color: chipMouse.containsMouse ? Colors.wellHot : "transparent"
        border.width: 1
        border.color: chip.danger && chipMouse.containsMouse
            ? Colors.error
            : (chipMouse.containsMouse ? Colors.hairHot : Colors.hair)

        Behavior on color        { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }

        RowLayout {
            id: chipRow
            anchors.centerIn: parent
            spacing: 6

            MaterialSymbol {
                icon: chip.icon
                iconRole: "sm"
                fontColor: chip.danger && chipMouse.containsMouse
                    ? Colors.error
                    : (chipMouse.containsMouse ? Colors.fgSurface : Colors.inkDim)
                colorAnimated: true
            }

            StyledText {
                role: "caption"
                text: chip.label
                color: chip.danger && chipMouse.containsMouse
                    ? Colors.error
                    : (chipMouse.containsMouse ? Colors.fgSurface : Colors.inkDim)
            }
        }

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }
}
