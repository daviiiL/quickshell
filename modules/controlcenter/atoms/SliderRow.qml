pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Item {
    id: root

    property string iconSymbol: ""
    property url iconImage: ""
    required property string label
    property string sub: ""
    property real value: 0
    property int stepCount: 0
    readonly property int currentStep: Math.round(progress * stepCount)
    property bool available: true
    property bool showSeparator: false
    property int labelWidth: Math.round(130 * Theme.font.rem / 14)

    signal moved(real v)

    Layout.fillWidth: true
    implicitHeight: Math.max(50, row.implicitHeight + 14)

    readonly property real progress: Math.max(0, Math.min(1, root.value))
    property string valueText: Math.round(root.progress * 100) + "%"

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
            image: root.iconImage
            available: root.available
        }

        ColumnLayout {
            Layout.preferredWidth: root.labelWidth
            Layout.maximumWidth: root.labelWidth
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

        CloseButton {
            visible: root.stepCount > 0
            enabled: root.available && root.currentStep > 0
            opacity: enabled ? 1 : 0.35
            icon: "remove"
            outlined: true
            Accessible.name: "Decrease " + root.label
            onActivated: root.moved((root.currentStep - 1) / root.stepCount)
        }

        Item {
            id: track
            Layout.fillWidth: true
            Layout.minimumWidth: 60
            Layout.preferredHeight: 18
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 3
                radius: 1.5
                color: Colors.line
                opacity: root.available ? 1 : 0.5
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: knob.x + knob.width / 2
                height: 3
                radius: 1.5
                color: root.available ? Colors.barAccent : Colors.inkFaint
            }

            Rectangle {
                id: knob
                width: 18
                height: 18
                radius: 9
                anchors.verticalCenter: parent.verticalCenter
                x: root.progress * (parent.width - 12) - 3
                color: Colors.well

                Rectangle {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    radius: 6
                    color: root.available ? Colors.fgSurface : Colors.inkFaint
                }
            }

            MouseArea {
                id: drag
                anchors.fill: parent
                anchors.topMargin: -8
                anchors.bottomMargin: -8
                hoverEnabled: root.available
                acceptedButtons: Qt.LeftButton
                cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
                onPressed: mouse => { if (root.available) root.commit(mouse.x) }
                onPositionChanged: mouse => { if (root.available && pressed) root.commit(mouse.x) }
            }
        }

        CloseButton {
            visible: root.stepCount > 0
            enabled: root.available && root.currentStep < root.stepCount
            opacity: enabled ? 1 : 0.35
            icon: "add"
            outlined: true
            Accessible.name: "Increase " + root.label
            onActivated: root.moved((root.currentStep + 1) / root.stepCount)
        }

        StyledText {
            Layout.preferredWidth: Math.max(Math.round(38 * Theme.font.rem / 14), implicitWidth)
            Layout.alignment: Qt.AlignVCenter
            horizontalAlignment: Text.AlignRight
            role: "caption"
            text: root.valueText
            color: root.available ? Colors.inkDim : Colors.inkDimmer
            font.features: { "tnum": 1 }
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

    function commit(x: real): void {
        const t = Math.max(0, Math.min(1, (x - 6) / (track.width - 12)));
        root.moved(t);
    }
}
