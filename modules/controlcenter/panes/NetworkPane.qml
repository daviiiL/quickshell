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

    property string expandedSsid: ""
    property bool listPressed: false
    readonly property bool holding: Network.wifiEnabled
                                    && (root.expandedSsid.length > 0 || root.listPressed || Network.wifiConnecting)

    onHoldingChanged: Network.holdNetworks = root.holding

    Component.onCompleted: {
        console.log("[ControlCenter.network] loaded");
        if (Network.wifiEnabled) Network.rescanWifi();
    }
    Component.onDestruction: {
        Network.holdNetworks = false;
        console.log("[ControlCenter.network] unloaded");
    }

    Connections {
        target: Network
        function onWifiEnabledChanged(): void {
            root.expandedSsid = "";
            root.listPressed = false;
        }
    }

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
        const needsPassword = !root.isKnown(ap.ssid) && root.authKind(ap) === "password";
        ap.askingPassword = false;
        root.expandedSsid = needsPassword ? ap.ssid : "";
        if (!needsPassword) Network.connectToWifiNetwork(ap);
    }

    function authKind(ap: var): string {
        const security = ap?.security ?? "";
        if (!security || security.includes("OWE")) return "none";
        return security.includes("WPA") && !security.includes("802.1X") ? "password" : "unsupported";
    }

    function reveal(item: Item): void {
        if (!item) return;
        const bottom = item.mapToItem(root.contentItem, 0, item.height).y + 12;
        if (bottom > root.contentY + root.height) root.contentY = bottom - root.height;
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
        else if (root.authKind(ap) === "unsupported") parts.push("sign-in not supported here");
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
                        PointHandler {
                            acceptedButtons: Qt.LeftButton
                            onActiveChanged: root.listPressed = active
                        }

                        Repeater {
                            id: networksRepeater
                            model: Network.friendlyWifiNetworks

                            delegate: ColumnLayout {
                                id: apRow
                                required property var modelData
                                required property int index

                                readonly property string ssid: modelData?.ssid ?? ""
                                readonly property bool isActive: !!modelData?.active
                                readonly property string auth: root.authKind(modelData)
                                readonly property bool isConnecting: Network.wifiConnecting && Network.wifiConnectTarget === modelData
                                readonly property bool failed: !apRow.isConnecting && !!modelData?.askingPassword
                                readonly property bool expanded: apRow.ssid.length > 0 && root.expandedSsid === apRow.ssid
                                readonly property bool isLast: index === networksRepeater.count - 1

                                Layout.fillWidth: true
                                spacing: 0

                                DeviceRow {
                                    icon: "wifi"
                                    iconOn: apRow.isActive
                                    name: apRow.ssid || "Unknown"
                                    meta: {
                                        if (apRow.isConnecting) return "Connecting…";
                                        if (apRow.isActive) return "Connected · " + root.apMeta(apRow.modelData);
                                        if (apRow.failed && !apRow.expanded) return "Couldn't connect";
                                        return root.apMeta(apRow.modelData);
                                    }
                                    dot: apRow.isConnecting ? "busy" : (apRow.isActive ? "live" : "")
                                    secure: !!apRow.modelData?.isSecure
                                    signalStrength: apRow.modelData?.strength ?? -1
                                    clickable: !Network.wifiConnecting && !apRow.expanded
                                               && (apRow.isActive || root.isKnown(apRow.ssid) || apRow.auth !== "unsupported")
                                    showSeparator: !apRow.isLast && !apRow.expanded
                                    onActivated: root.tryConnect(apRow.modelData)
                                }

                                Loader {
                                    Layout.fillWidth: true
                                    active: apRow.expanded
                                    visible: active
                                    onHeightChanged: if (active) Qt.callLater(root.reveal, apRow)

                                    sourceComponent: WifiPasswordRow {
                                        busy: apRow.isConnecting
                                        failed: apRow.failed
                                        showSeparator: !apRow.isLast
                                        onSubmitted: password => Network.connectToWifiNetworkWithPassword(apRow.modelData, password)
                                        onCancelled: {
                                            apRow.modelData.askingPassword = false;
                                            root.expandedSsid = "";
                                        }
                                    }
                                }

                                Connections {
                                    target: apRow.modelData
                                    function onAskingPasswordChanged(): void {
                                        if (apRow.modelData.askingPassword && apRow.auth === "password")
                                            root.expandedSsid = apRow.ssid;
                                    }
                                    function onActiveChanged(): void {
                                        if (apRow.modelData.active && apRow.expanded) root.expandedSsid = "";
                                    }
                                }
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
