pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Bluetooth
import qs.common
import qs.services
import qs.modules.controlcenter.atoms

Flickable {
    id: root

    Component.onCompleted: {
        console.log("[ControlCenter.bluetooth] loaded");
        if (SystemBluetooth.available && SystemBluetooth.enabled) {
            SystemBluetooth.startDiscovering();
        }
    }
    Component.onDestruction: {
        console.log("[ControlCenter.bluetooth] unloaded");
        if (SystemBluetooth.available && SystemBluetooth.enabled) {
            SystemBluetooth.stopDiscovering();
        }
    }

    contentWidth: width
    contentHeight: column.implicitHeight + column.anchors.topMargin + column.anchors.bottomMargin
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    ScrollBar.vertical: PaneScrollBar {}

    function deviceMeta(device: var): string {
        if (!device) return "";
        const t = String(device.deviceType ?? "").toLowerCase();
        if (!t) return "";
        if (t.includes("audio") || t.includes("headset") || t.includes("headphone")) return "Audio";
        if (t.includes("keyboard")) return "Keyboard";
        if (t.includes("mouse"))    return "Mouse";
        if (t.includes("phone"))    return "Phone";
        if (t.includes("computer")) return "Computer";
        return t.charAt(0).toUpperCase() + t.slice(1);
    }

    function statusLine(device: var): string {
        if (!device || !device.connected) {
            const kind = root.deviceMeta(device);
            return device?.paired ? "Not connected" : (kind || "Not paired");
        }
        if (device.batteryAvailable === false) return "Connected";
        const b = device.battery;
        const pct = (typeof b === "number" && b >= 0) ? Math.round(b <= 1 ? b * 100 : b) : -1;
        return pct >= 0 && pct <= 100 ? `Connected · ${pct}%` : "Connected";
    }

    function actionFor(device: var): string {
        if (!device) return "";
        if (device.connected) return "Disconnect";
        return device.paired ? "Connect" : "Pair";
    }

    function tryToggle(device: var): void {
        if (!device) return;
        if (device.connected)   SystemBluetooth.disconnectDevice(device);
        else if (device.paired) SystemBluetooth.connectDevice(device);
        else                    SystemBluetooth.pairDevice(device);
    }

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 26
        anchors.rightMargin: 26
        anchors.topMargin: 22
        anchors.bottomMargin: 26
        spacing: 0

        GroupBox {
            ToggleRow {
                label: "Bluetooth"
                sub: {
                    if (!SystemBluetooth.available) return "No Bluetooth adapter";
                    const n = Bluetooth.defaultAdapter?.name ?? "";
                    return n ? `Visible as \u201c${n}\u201d` : "";
                }
                checked: SystemBluetooth.enabled
                available: SystemBluetooth.available
                onToggled: SystemBluetooth.toggleBluetooth()
            }
        }

        Loader {
            Layout.fillWidth: true
            active: SystemBluetooth.available && SystemBluetooth.enabled
            visible: active

            sourceComponent: Component {
                ColumnLayout {
                    spacing: 0

                    GroupLabel { text: "My devices" }

                    GroupBox {
                        Repeater {
                            id: pairedRepeater
                            model: SystemBluetooth.friendlyDeviceList.filter(d => d?.paired)

                            delegate: DeviceRow {
                                required property var modelData
                                required property int index

                                icon: SystemBluetooth.bluetoothDeviceIconName(String(modelData?.deviceType ?? ""))
                                iconOn: !!modelData?.connected
                                name: modelData?.name || "Unknown"
                                meta: root.statusLine(modelData)
                                dot: modelData?.connected ? "live" : ""
                                actionText: root.actionFor(modelData)
                                onActionClicked: root.tryToggle(modelData)
                                clickable: true
                                showSeparator: index < pairedRepeater.count - 1
                                onActivated: root.tryToggle(modelData)
                            }
                        }

                        DeviceRow {
                            visible: pairedRepeater.count === 0
                            icon: "bluetooth_disabled"
                            name: "No paired devices"
                            meta: nearbyRepeater.count > 0 ? "Pair one from the list below" : "Scan for nearby devices"
                        }
                    }

                    GroupLabel {
                        text: SystemBluetooth.discovering ? "Nearby (scanning…)" : "Nearby"
                        busy: SystemBluetooth.discovering
                    }

                    GroupBox {
                        Repeater {
                            id: nearbyRepeater
                            model: SystemBluetooth.unpairedDevices

                            delegate: DeviceRow {
                                required property var modelData
                                required property int index

                                icon: SystemBluetooth.bluetoothDeviceIconName(String(modelData?.deviceType ?? ""))
                                name: modelData?.name || "Unknown device"
                                meta: root.deviceMeta(modelData)
                                actionText: "Pair"
                                onActionClicked: root.tryToggle(modelData)
                                clickable: true
                                showSeparator: index < nearbyRepeater.count - 1
                                onActivated: root.tryToggle(modelData)
                            }
                        }

                        DeviceRow {
                            visible: nearbyRepeater.count === 0
                            icon: "search"
                            name: SystemBluetooth.discovering ? "Scanning…" : "No nearby devices"
                            nameColor: Colors.inkDim
                            meta: SystemBluetooth.discovering ? "" : "Click to scan"
                            clickable: !SystemBluetooth.discovering
                            onActivated: SystemBluetooth.startDiscovering()
                        }
                    }
                }
            }
        }
    }
}
