pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets

PopupSurface {
    id: root

    required property string channel

    readonly property real volume: SystemAudio.ready ? SystemAudio.volume : 0
    readonly property bool muted: SystemAudio.ready ? SystemAudio.muted : false
    readonly property real brightness: Brightness._pathsReady ? (Brightness.brightness / 100) : 0

    readonly property bool isVolume: channel === "volume"
    readonly property real rawValue: isVolume ? volume : brightness
    readonly property real barValue: Math.min(1, rawValue)
    readonly property bool isOverdrive: isVolume && !muted && rawValue > 1.0
    readonly property bool isMuted: isVolume && muted

    readonly property string iconName: {
        if (isVolume) {
            if (muted || rawValue <= 0) return "volume-muted";
            if (rawValue < 0.34) return "volume-low";
            if (rawValue < 0.67) return "volume-medium";
            return "volume";
        }
        if (rawValue < 0.15) return "brightness-1";
        if (rawValue < 0.55) return "brightness-2";
        return "brightness-3";
    }

    readonly property string percentLabel: Math.round(rawValue * 100) + "%"

    implicitWidth: 220
    implicitHeight: 36
    radius: Theme.ui.radius.sm
    compact: true

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 10

        TintedIcon {
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            Layout.alignment: Qt.AlignVCenter
            name: root.iconName
            color: root.isMuted ? Colors.inkDimmer : Colors.fgSurface
        }

        Item {
            id: track
            Layout.fillWidth: true
            Layout.preferredHeight: 2
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.fill: parent
                radius: 1
                color: Colors.line
            }

            Rectangle {
                visible: !root.isOverdrive
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * root.barValue
                radius: 1
                color: root.isMuted ? Colors.inkDimmer : Colors.barAccent
            }

            Rectangle {
                id: overdriveBar
                visible: root.isOverdrive
                anchors.fill: parent
                radius: 1

                readonly property real splitPos: 1 / root.rawValue

                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0;                 color: Colors.barAccent }
                    GradientStop { position: overdriveBar.splitPos; color: Colors.barAccent }
                    GradientStop { position: overdriveBar.splitPos; color: Colors.warning }
                    GradientStop { position: 1.0;                 color: Colors.warning }
                }
            }
        }

        TextMetrics { id: pctMetrics; font: Theme.font.fonts.bodyStrong; text: "000%" }

        StyledText {
            role: "bodyStrong"
            Layout.preferredWidth: Math.max(40, Math.ceil(pctMetrics.advanceWidth))
            Layout.alignment: Qt.AlignVCenter
            horizontalAlignment: Text.AlignRight
            text: root.percentLabel
            color: {
                if (root.isMuted) return Colors.inkDimmer;
                if (root.isOverdrive) return Colors.warning;
                return Colors.inkDim;
            }
        }
    }
}
