pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets

Rectangle {
    id: root

    readonly property real level: Math.max(0, Math.min(1, Power.percentage))
    readonly property bool low: root.level < 0.15 && !Power.isCharging
    readonly property bool full: Power.percentage > 0.99 && !Power.isCharging

    readonly property string icon: {
        if (root.full) return "battery_full";
        if (Power.isCharging) {
            const steps = [[0.25, "20"], [0.4, "30"], [0.55, "50"], [0.7, "60"], [0.85, "80"], [0.95, "90"]];
            for (const s of steps) if (root.level < s[0]) return "battery_charging_" + s[1];
            return "battery_charging_full";
        }
        if (root.level > 0.95) return "battery_full";
        return "battery_" + Math.round(root.level * 6) + "_bar";
    }

    readonly property string status: {
        if (root.full) return "Fully charged";
        const parts = [Power.isCharging ? "Charging" : "On battery"];
        const t = Power.timeToGoal;
        if (Number.isFinite(t) && t > 0) {
            const h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60);
            const span = (h > 0 ? h + " h " : "") + m + " min";
            parts.push(Power.isCharging ? "full in " + span : span + " left");
        } else {
            parts.push("estimating…");
        }
        const w = Math.abs(Power.changeRate);
        if (w > 0) parts.push(w.toFixed(1) + " W");
        return parts.join(" · ");
    }

    Layout.fillWidth: true
    implicitHeight: Math.max(stateIcon.implicitHeight, textCol.implicitHeight) + 36
    radius: Theme.ui.radius.sm
    color: Colors.well
    border.color: Colors.line
    border.width: 1

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        spacing: 18

        MaterialSymbol {
            id: stateIcon
            Layout.alignment: Qt.AlignVCenter
            icon: root.icon
            iconRole: "xl"
            fontColor: root.low ? Colors.error : Colors.inkDim
        }

        ColumnLayout {
            id: textCol
            Layout.alignment: Qt.AlignVCenter
            Layout.maximumWidth: Math.round(260 * Theme.font.rem / 14)
            spacing: 2

            StyledText {
                role: "display"
                text: Math.round(root.level * 100) + "%"
                font.features: { "tnum": 1 }
                tooltipWhenTruncated: false
            }

            StyledText {
                Layout.fillWidth: true
                role: "caption"
                text: root.status
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.minimumWidth: 60
            Layout.preferredHeight: 8
            Layout.alignment: Qt.AlignVCenter
            radius: 4
            color: Colors.line
            clip: true

            Rectangle {
                width: parent.width * root.level
                height: parent.height
                radius: 4
                color: root.low ? Colors.error : Colors.barAccent
            }
        }
    }
}
