pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets
import qs.modules.controlcenter.atoms

Rectangle {
    id: root

    required property var panes
    required property string currentPane

    signal paneSelected(string name)

    readonly property string userName: Quickshell.env("USER") || "user"
    readonly property string initial: root.userName.substring(0, 1).toUpperCase()

    property string fileHost: ""
    readonly property string hostName: (Quickshell.env("HOSTNAME") || "").trim() || root.fileHost || "nixos"

    FileView {
        path: "/etc/hostname"
        onLoaded: root.fileHost = text().trim()
    }

    function metaFor(name: string): string {
        switch (name) {
        case "network":
            if (Network.active?.ssid) return Network.active.ssid;
            if (Network.ethernetConnected) return "Wired";
            return "";
        case "bluetooth":
            if (!SystemBluetooth.available || !SystemBluetooth.enabled) return "";
            return SystemBluetooth.activeDeviceCount > 0 ? String(SystemBluetooth.activeDeviceCount) : "";
        case "sound":
            if (!SystemAudio.ready) return "";
            return SystemAudio.muted ? "Muted" : Math.round(SystemAudio.volume * 100) + "%";
        case "power":
            return Power.isLaptopBattery ? Math.round(Power.percentage * 100) + "%" : "";
        default:
            return "";
        }
    }

    function sectionLabel(section: string): string {
        const s = String(section ?? "");
        return s.charAt(0).toUpperCase() + s.slice(1).toLowerCase();
    }

    Component.onCompleted: console.log("[ControlCenter.sidebar] loaded")
    Component.onDestruction: console.log("[ControlCenter.sidebar] unloaded")

    implicitWidth: 224
    Layout.preferredWidth: 224
    color: Colors.raisedSide
    bottomLeftRadius: Theme.ui.radius.md - 1

    Rectangle {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 1
        color: Colors.line
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 11
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            Layout.topMargin: 4
            Layout.bottomMargin: 14
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                Layout.alignment: Qt.AlignVCenter
                radius: 15
                color: Colors.wellOn
                border.color: Colors.hairHot
                border.width: 1

                StyledText {
                    anchors.centerIn: parent
                    role: "bodyStrong"
                    text: root.initial
                    tooltipWhenTruncated: false
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    role: "bodyStrong"
                    text: root.userName
                }

                StyledText {
                    Layout.fillWidth: true
                    role: "caption"
                    text: root.hostName + " · niri"
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.bottomMargin: 10
            color: Colors.line
        }

        Repeater {
            model: root.panes

            ColumnLayout {
                id: itemColumn
                required property var modelData
                required property int index

                readonly property bool isFirstInSection:
                    itemColumn.index === 0
                    || root.panes[itemColumn.index - 1].section !== itemColumn.modelData.section

                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    visible: itemColumn.isFirstInSection && itemColumn.index > 0
                    Layout.fillWidth: true
                    Layout.leftMargin: 10
                    Layout.topMargin: 14
                    Layout.bottomMargin: 6
                    role: "label"
                    text: root.sectionLabel(itemColumn.modelData.section)
                }

                SidebarItem {
                    label: itemColumn.modelData.label
                    icon: itemColumn.modelData.icon
                    meta: root.metaFor(itemColumn.modelData.name)
                    active: itemColumn.modelData.name === root.currentPane
                    onActivated: root.paneSelected(itemColumn.modelData.name)
                }
            }
        }

        Item { Layout.fillHeight: true }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            spacing: 6

            Keycap { text: "Esc" }
            StyledText { role: "caption"; text: "close" }
            Keycap { text: "Tab" }
            StyledText { role: "caption"; text: "next" }
            Item { Layout.fillWidth: true }
        }
    }
}
