pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Item {
    id: root

    required property string title
    property string sub: ""
    property string iconSymbol: ""
    property string currentLabel: ""
    property var options: []     // [{ label: string, value: var }]
    property var currentValue: null
    property bool showSeparator: false
    property bool expanded: false
    property int pickerWidth: 240

    signal selected(var value)

    readonly property int animMs: Theme.anim.durations.xs * 0.6

    Layout.fillWidth: true
    implicitHeight: header.height + (root.expanded ? optionsCol.height : 0)
    clip: true

    Behavior on implicitHeight {
        NumberAnimation { duration: Theme.anim.durations.xs * 1.2; easing.type: Easing.OutCubic }
    }

    Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: Math.max(50, headerRow.implicitHeight + 14)

        RowLayout {
            id: headerRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                StyledText {
                    Layout.fillWidth: true
                    role: "bodyStrong"
                    text: root.title
                    color: root.enabled ? Colors.fgSurface : Colors.inkDimmer
                }

                StyledText {
                    visible: root.sub.length > 0
                    Layout.fillWidth: true
                    role: "caption"
                    text: root.sub
                }
            }

            Rectangle {
                id: box
                readonly property bool hot: root.enabled && boxMouse.containsMouse
                Layout.preferredWidth: root.pickerWidth
                Layout.minimumWidth: root.pickerWidth
                Layout.preferredHeight: 30
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.ui.radius.sm
                color: "transparent"
                border.width: 1
                border.color: !root.enabled ? Colors.line
                    : (root.expanded || box.hot) ? Colors.lineOn : Colors.hairHot

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    MaterialSymbol {
                        visible: root.iconSymbol.length > 0
                        Layout.alignment: Qt.AlignVCenter
                        icon: root.iconSymbol
                        iconRole: "sm"
                        fontColor: root.enabled ? Colors.inkDim : Colors.inkFaint
                    }

                    StyledText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        role: "body"
                        text: root.currentLabel
                        color: root.enabled ? Colors.fgSurface : Colors.inkDimmer
                    }

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignVCenter
                        icon: "expand_more"
                        iconRole: "sm"
                        fontColor: root.enabled ? Colors.inkDimmer : Colors.inkFaint
                        rotation: root.expanded ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: root.animMs } }
                    }
                }

                MouseArea {
                    id: boxMouse
                    anchors.fill: parent
                    hoverEnabled: root.enabled
                    cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.expanded = !root.expanded
                }
            }
        }
    }

    Column {
        id: optionsCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom

        Repeater {
            model: root.options

            delegate: Rectangle {
                id: opt
                required property var modelData

                readonly property bool isCurrent: (opt.modelData?.value?.id ?? -2) === (root.currentValue?.id ?? -1)

                width: optionsCol.width
                height: Math.max(38, optText.implicitHeight + 14)
                color: optMouse.containsMouse ? Colors.wellHot : "transparent"

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Colors.line
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    StyledText {
                        id: optText
                        Layout.fillWidth: true
                        role: opt.isCurrent ? "bodyStrong" : "body"
                        text: opt.modelData?.label ?? ""
                        color: opt.isCurrent ? Colors.fgSurface : Colors.inkDim
                    }

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignVCenter
                        visible: opt.isCurrent
                        icon: "check"
                        iconRole: "sm"
                        fontColor: Colors.barAccent
                    }
                }

                MouseArea {
                    id: optMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.selected(opt.modelData?.value);
                        root.expanded = false;
                    }
                }
            }
        }
    }

    // Anchored to header (not parent.bottom) so it doesn't slide during the expand animation.
    Rectangle {
        visible: root.showSeparator
        anchors.bottom: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Colors.line
    }
}
