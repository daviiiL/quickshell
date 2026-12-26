pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.common
import qs.widgets
import qs.services
import qs.modules.controlcenter.atoms

Flickable {
    id: root

    Component.onCompleted: console.log("[ControlCenter.network] loaded")
    Component.onDestruction: console.log("[ControlCenter.network] unloaded")

    contentWidth: width
    contentHeight: column.implicitHeight + column.anchors.topMargin + column.anchors.bottomMargin
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    ScrollBar.vertical: PaneScrollBar {}

    function isKnown(ssid: string): bool {
        if (!ssid || !Network.knownNetworks) return false;
        return Network.knownNetworks.indexOf(ssid) !== -1;
    }

    function tryConnect(ap: var): void {
        if (!ap) return;
        if (ap.active) {
            Network.disconnectWifiNetwork();
            return;
        }
        if (root.isKnown(ap.ssid) || !ap.isSecure) Network.connectToWifiNetwork(ap);
    }

    function band(ap: var): string {
        const f = ap?.frequency ?? 0;
        if (f >= 5925) return "6 GHz";
        if (f >= 4900) return "5 GHz";
        if (f > 0) return "2.4 GHz";
        return "";
    }

    function apMeta(ap: var): string {
        if (!ap) return "";
        const parts = [ap.security || "Open"];
        if (root.isKnown(ap.ssid)) parts.push("saved");
        return parts.join(" · ");
    }

    function activeMeta(ap: var): string {
        if (!ap) return "";
        const parts = ["Connected"];
        const b = root.band(ap);
        if (b) parts.push(b);
        parts.push(ap.security || "Open");
        if (typeof ap.strength === "number") parts.push(`${ap.strength}%`);
        return parts.join(" · ");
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
            DeviceRow {
                icon: Network.wifiEnabled ? "wifi" : "wifi_off"
                iconOn: Network.wifiEnabled && !!Network.active
                name: {
                    if (!Network.wifiEnabled) return "Wi-Fi off";
                    const a = Network.active;
                    if (a && a.ssid) return a.ssid;
                    return Network.wifiConnecting ? "Connecting…" : "Not connected";
                }
                meta: {
                    if (!Network.wifiEnabled) return "Turn on Wi-Fi to see networks";
                    if (Network.wifiConnecting) return "Connecting";
                    const a = Network.active;
                    if (!a) return Network.wifiScanning ? "Scanning…" : "Pick a network below";
                    return root.activeMeta(a);
                }
                dot: {
                    if (!Network.wifiEnabled) return "";
                    if (Network.wifiConnecting) return "busy";
                    return Network.active ? "live" : "";
                }
                actionText: Network.wifiEnabled && !!Network.active ? "Disconnect" : ""
                onActionClicked: Network.disconnectWifiNetwork()
                showSeparator: true
            }

            ToggleRow {
                label: "Wi-Fi"
                checked: Network.wifiEnabled
                onToggled: Network.toggleWifi()
            }
        }

        Loader {
            Layout.fillWidth: true
            active: Network.wifiEnabled
            visible: active

            sourceComponent: Component {
                ColumnLayout {
                    spacing: 0

                    GroupLabel {
                        text: Network.wifiScanning ? "Networks (scanning…)" : "Networks"
                        busy: Network.wifiScanning
                    }

                    GroupBox {
                        Repeater {
                            id: networksRepeater
                            model: Network.friendlyWifiNetworks

                            delegate: DeviceRow {
                                id: apRow
                                required property var modelData
                                required property int index

                                readonly property bool isActive: !!modelData && !!modelData.active
                                readonly property bool isKnown: root.isKnown(modelData?.ssid ?? "")
                                readonly property bool isOpen: !(modelData?.isSecure ?? true)

                                icon: "wifi"
                                iconOn: apRow.isActive
                                name: modelData?.ssid || "Unknown"
                                meta: apRow.isActive ? "Connected · " + root.apMeta(modelData) : root.apMeta(modelData)
                                dot: apRow.isActive ? "live" : ""
                                secure: !!modelData?.isSecure
                                signalStrength: typeof modelData?.strength === "number" ? modelData.strength : -1
                                clickable: apRow.isActive || apRow.isKnown || apRow.isOpen
                                showSeparator: index < networksRepeater.count - 1
                                onActivated: root.tryConnect(modelData)
                            }
                        }

                        DeviceRow {
                            visible: Network.friendlyWifiNetworks.length === 0
                            icon: "search"
                            name: Network.wifiScanning ? "Scanning…" : "No networks found"
                            nameColor: Colors.inkDim
                            meta: Network.wifiScanning ? "" : "Click to scan again"
                            clickable: !Network.wifiScanning
                            onActivated: Network.rescanWifi()
                        }
                    }
                }
            }
        }

        GroupLabel { text: "Ethernet" }

        GroupBox {
            DeviceRow {
                icon: "settings_ethernet"
                iconOn: Network.ethernetConnected
                name: Network.ethernetDevice || "Wired"
                meta: Network.ethernetConnected
                    ? (Network.ethernetSpeed ? `Connected · ${Network.ethernetSpeed}` : "Connected")
                    : "Cable unplugged"
                dot: Network.ethernetConnected ? "live" : ""
            }
        }
    }
}
