pragma Singleton
pragma ComponentBehavior: Bound

// Took many bits from https://github.com/caelestia-dots/shell (GPLv3)

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services.network

Singleton {
    id: root

    // Force C locale so nmcli output is stable for parsing regardless of user locale
    readonly property var cLocaleEnv: ({
            LANG: "C",
            LC_ALL: "C"
        })

    property bool ethernet: false
    property string ethernetDevice: ""
    property string ethernetSpeed: ""
    property bool ethernetConnected: false

    property bool wifiEnabled: false
    property bool wifiScanning: false
    property bool wifiConnecting: connectProc.running
    property WifiAccessPoint wifiConnectTarget
    property list<WifiAccessPoint> wifiNetworks: []
    readonly property WifiAccessPoint active: wifiNetworks.find(n => n.active) ?? null

    property list<var> friendlyWifiNetworks: []

    property bool holdNetworks: false
    onHoldNetworksChanged: if (!holdNetworks) getNetworks.running = true

    function _rebuildFriendlyWifiNetworks(): void {
        root.friendlyWifiNetworks = [...root.wifiNetworks].sort((a, b) => {
            if (a.active && !b.active) return -1;
            if (!a.active && b.active) return 1;
            return b.strength - a.strength;
        });
    }

    property list<string> knownNetworks: []
    property string wifiStatus: "disconnected"

    property string networkName: ""
    property int networkStrength
    property string materialSymbol: {
        if (root.ethernet)
            return "lan";
        if (root.wifiEnabled) {
            const s = Network.networkStrength;
            if (s > 83)
                return "signal_wifi_4_bar";
            if (s > 67)
                return "network_wifi";
            if (s > 50)
                return "network_wifi_3_bar";
            if (s > 33)
                return "network_wifi_2_bar";
            if (s > 17)
                return "network_wifi_1_bar";
            return "signal_wifi_0_bar";
        }
        switch (root.wifiStatus) {
        case "connecting":
            return "signal_wifi_statusbar_not_connected";
        case "disconnected":
            return "wifi_find";
        case "disabled":
            return "signal_wifi_off";
        }
        return "signal_wifi_bad";
    }

    function enableWifi(enabled = true): void {
        const cmd = enabled ? "on" : "off";
        enableWifiProc.exec(["nmcli", "radio", "wifi", cmd]);
    }

    function toggleWifi(): void {
        enableWifi(!wifiEnabled);
    }

    function toggleEthernet(): void {
        if (ethernetDevice) {
            if (ethernetConnected) {
                disconnectEthernetProc.exec(["nmcli", "device", "disconnect", ethernetDevice]);
            } else {
                connectEthernetProc.exec(["nmcli", "device", "connect", ethernetDevice]);
            }
        }
    }

    function rescanWifi(): void {
        wifiScanning = true;
        rescanProcess.running = true;
    }

    function connectToWifiNetwork(accessPoint: WifiAccessPoint): void {
        accessPoint.askingPassword = false;
        root.wifiConnectTarget = accessPoint;
        // We use this instead of `nmcli connection up SSID` because this also creates a connection profile
        connectProc.stdinEnabled = false;
        connectProc.exec(["nmcli", "dev", "wifi", "connect", accessPoint.ssid]);
    }

    function wifiConnectCommand(mode: string, ap: WifiAccessPoint): list<string> {
        const sec = ap.security || "";
        const keyMgmt = sec.includes("WPA3") && !sec.includes("WPA2") && !sec.includes("WPA1") ? "sae" : "wpa-psk";
        return [Quickshell.shellPath("scripts/network/wifi_connect.sh"), mode, ap.ssid, ap.bssid || "", keyMgmt];
    }

    function connectToWifiNetworkWithPassword(accessPoint: WifiAccessPoint, password: string): void {
        accessPoint.askingPassword = false;
        root.wifiConnectTarget = accessPoint;
        connectProc.running = false;
        connectProc.pending = password;
        connectProc.stdinEnabled = true;
        connectProc.command = wifiConnectCommand("connect", accessPoint);
        connectProc.running = true;
    }

    function disconnectWifiNetwork(): void {
        if (active)
            disconnectProc.exec(["nmcli", "connection", "down", active.ssid]);
    }

    function openPublicWifiPortal() {
        Quickshell.execDetached(["xdg-open", "https://nmcheck.gnome.org/"]);
    }

    function changePassword(network: WifiAccessPoint, password: string, username = ""): void {
        // TODO: enterprise wifi with username
        network.askingPassword = false;
        changePasswordProc.running = false;
        changePasswordProc.pending = password;
        changePasswordProc.stdinEnabled = true;
        changePasswordProc.command = wifiConnectCommand("rekey", network);
        changePasswordProc.running = true;
    }

    Process {
        id: enableWifiProc
    }

    Process {
        id: connectProc
        property string pending: ""
        environment: root.cLocaleEnv
        stdout: SplitParser {
            onRead: line => {
                getNetworks.running = true;
            }
        }
        stderr: SplitParser {
            onRead: line => {
                if (line.includes("Secrets were required") && root.wifiConnectTarget)
                    root.wifiConnectTarget.askingPassword = true;
            }
        }
        onStarted: {
            if (pending.length > 0) {
                write(pending + "\n");
                pending = "";
            }
            stdinEnabled = false;
        }
        onExited: (exitCode, exitStatus) => {
            if (root.wifiConnectTarget)
                root.wifiConnectTarget.askingPassword = (exitCode !== 0);
            root.wifiConnectTarget = null;
        }
    }

    Process {
        id: disconnectProc
        stdout: SplitParser {
            onRead: getNetworks.running = true
        }
    }

    Process {
        id: changePasswordProc
        property string pending: ""
        environment: root.cLocaleEnv
        onStarted: {
            if (pending.length > 0) {
                write(pending + "\n");
                pending = "";
            }
            stdinEnabled = false;
        }
        onExited: getNetworks.running = true
    }

    Process {
        id: rescanProcess
        command: ["nmcli", "dev", "wifi", "list", "--rescan", "yes"]
        stdout: SplitParser {
            onRead: {
                root.wifiScanning = false;
                getNetworks.running = true;
            }
        }
    }

    function update() {
        updateConnectionType.startCheck();
        wifiStatusProcess.running = true;
        updateNetworkName.running = true;
        updateNetworkStrength.running = true;
        getKnownNetworks.running = true;
        updateEthernetInfo.running = true;
        getNetworks.running = true;
    }

    function forgetNetwork(ssid: string): void {
        forgetNetworkProc.exec(["nmcli", "connection", "delete", ssid]);
    }

    Process {
        id: subscriber
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser {
            onRead: root.update()
        }
    }

    Process {
        id: updateConnectionType
        property string buffer
        property bool pending: false
        command: ["sh", "-c", "nmcli -t -f TYPE,STATE d status && nmcli -t -f CONNECTIVITY g"]
        running: true
        function startCheck() {
            if (updateConnectionType.running) {
                updateConnectionType.pending = true;
                return;
            }
            buffer = "";
            updateConnectionType.running = true;
        }
        stdout: SplitParser {
            onRead: data => {
                updateConnectionType.buffer += data + "\n";
            }
        }
        onExited: (exitCode, exitStatus) => {
            const lines = updateConnectionType.buffer.trim().split('\n');
            const connectivity = lines.pop(); // none, limited, full
            let hasEthernet = false;
            let wifiStatus = "disconnected";
            lines.forEach(line => {
                if (line.includes("ethernet") && line.includes("connected"))
                    hasEthernet = true;
                else if (line.includes("wifi:")) {
                    if (line.includes("disconnected")) {
                        wifiStatus = "disconnected";
                    } else if (line.includes("connected")) {
                        wifiStatus = "connected";

                        if (connectivity === "limited") {
                            wifiStatus = "limited";
                        }
                    } else if (line.includes("connecting")) {
                        wifiStatus = "connecting";
                    } else if (line.includes("unavailable")) {
                        wifiStatus = "disabled";
                    }
                }
            });
            root.wifiStatus = wifiStatus;
            root.ethernet = hasEthernet;

            if (updateConnectionType.pending) {
                updateConnectionType.pending = false;
                updateConnectionType.startCheck();
            }
        }
    }

    Process {
        id: updateNetworkName
        command: ["sh", "-c", "nmcli -t -f NAME,TYPE c show --active | awk -F: '$2==\"802-11-wireless\"{print $1; exit}'"]
        running: true
        environment: root.cLocaleEnv
        stdout: StdioCollector {
            onStreamFinished: {
                const name = text.trim();
                root.networkName = name;
                if (!name)
                    root.networkStrength = 0;
            }
        }
    }

    Process {
        id: updateNetworkStrength
        running: true
        environment: root.cLocaleEnv
        command: ["sh", "-c", "nmcli -t -f IN-USE,SIGNAL device wifi | awk -F: '$1==\"*\"{print $2; exit}'"]
        stdout: SplitParser {
            onRead: data => {
                const n = parseInt(data);
                root.networkStrength = isNaN(n) ? 0 : n;
            }
        }
    }

    Process {
        id: wifiStatusProcess
        command: ["nmcli", "radio", "wifi"]
        Component.onCompleted: running = true
        environment: root.cLocaleEnv
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiEnabled = text.trim() === "enabled";
            }
        }
    }

    Process {
        id: getNetworks
        running: true
        command: ["nmcli", "-g", "ACTIVE,SIGNAL,FREQ,SSID,BSSID,SECURITY", "d", "w"]
        environment: root.cLocaleEnv
        stdout: StdioCollector {
            onStreamFinished: {
                const PLACEHOLDER = "STRINGWHICHHOPEFULLYWONTBEUSED";
                const rep = new RegExp("\\\\:", "g");
                const rep2 = new RegExp(PLACEHOLDER, "g");

                const allNetworks = text.trim().split("\n").map(n => {
                    const net = n.replace(rep, PLACEHOLDER).split(":");
                    return {
                        active: net[0] === "yes",
                        strength: parseInt(net[1]),
                        frequency: parseInt(net[2]),
                        ssid: net[3],
                        bssid: net[4]?.replace(rep2, ":") ?? "",
                        security: net[5] || ""
                    };
                }).filter(n => n.ssid && n.ssid.length > 0);

                const networkMap = new Map();
                for (const network of allNetworks) {
                    const existing = networkMap.get(network.ssid);
                    if (!existing) {
                        networkMap.set(network.ssid, network);
                    } else if (network.active && !existing.active) {
                        networkMap.set(network.ssid, network);
                    } else if (!existing.active && !network.active && network.strength > existing.strength) {
                        networkMap.set(network.ssid, network);
                    }
                }

                const wifiNetworks = Array.from(networkMap.values());
                const rNetworks = root.wifiNetworks;

                if (root.holdNetworks) {
                    for (const rn of rNetworks)
                        rn.lastIpcObject = networkMap.get(rn.ssid) ?? Object.assign({}, rn.lastIpcObject, { active: false });
                    return;
                }

                const destroyed = rNetworks.filter(rn => !wifiNetworks.find(n => n.frequency === rn.frequency && n.ssid === rn.ssid && n.bssid === rn.bssid));
                for (const network of destroyed)
                    rNetworks.splice(rNetworks.indexOf(network), 1).forEach(n => n.destroy());

                for (const network of wifiNetworks) {
                    const match = rNetworks.find(n => n.frequency === network.frequency && n.ssid === network.ssid && n.bssid === network.bssid);
                    if (match) {
                        match.lastIpcObject = network;
                    } else {
                        rNetworks.push(apComp.createObject(root, {
                            lastIpcObject: network
                        }));
                    }
                }

                root._rebuildFriendlyWifiNetworks();
            }
        }
    }

    Process {
        id: forgetNetworkProc
        onExited: {
            getKnownNetworks.running = true;
            getNetworks.running = true;
        }
    }

    Process {
        id: connectEthernetProc
        onExited: {
            updateEthernetInfo.running = true;
        }
    }

    Process {
        id: disconnectEthernetProc
        onExited: {
            updateEthernetInfo.running = true;
        }
    }

    Process {
        id: updateEthernetInfo
        running: true
        command: ["sh", "-c", "nmcli -t -f DEVICE,TYPE,STATE device status | grep ':ethernet:' && nmcli -t -f GENERAL.DEVICE,WIRED-PROPERTIES.SPEED device show $(nmcli -t -f DEVICE,TYPE device status | grep ':ethernet$' | head -1 | cut -d: -f1) 2>/dev/null || true"]
        environment: root.cLocaleEnv
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                if (lines.length > 0 && lines[0].length > 0) {
                    const deviceLine = lines[0];
                    const parts = deviceLine.split(":");
                    if (parts.length >= 3) {
                        root.ethernetDevice = parts[0];
                        root.ethernetConnected = parts[2] === "connected";

                        const speedLine = lines.find(l => l.includes("WIRED-PROPERTIES.SPEED:"));
                        if (speedLine) {
                            const speed = speedLine.split(":")[1];
                            root.ethernetSpeed = speed ? `${speed} Mb/s` : "";
                        } else {
                            root.ethernetSpeed = "";
                        }
                    }
                } else {
                    root.ethernetDevice = "";
                    root.ethernetSpeed = "";
                    root.ethernetConnected = false;
                }
            }
        }
    }

    Process {
        id: getKnownNetworks
        running: true
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]
        environment: root.cLocaleEnv
        stdout: StdioCollector {
            onStreamFinished: {
                const connections = text.trim().split("\n");
                const wifiConnections = connections.filter(line => line.includes(":802-11-wireless")).map(line => line.split(":")[0]).filter(name => name.length > 0);
                root.knownNetworks = wifiConnections;
            }
        }
    }

    Component {
        id: apComp

        WifiAccessPoint {}
    }

    function _findAp(ssid: string): var {
        return root.wifiNetworks.find(n => n.ssid === ssid) ?? null;
    }

    IpcHandler {
        target: "wifi"

        function toggle(): void { root.toggleWifi(); }
        function on(): void     { root.enableWifi(true); }
        function off(): void    { root.enableWifi(false); }
        function scan(): void   { root.rescanWifi(); }
        function disconnect(): void { root.disconnectWifiNetwork(); }

        function connect(ssid: string): string {
            const ap = root._findAp(ssid);
            if (!ap) return "not-found: " + ssid;
            root.connectToWifiNetwork(ap);
            return "connecting: " + ssid;
        }

        function connectWithPassword(ssid: string, password: string): string {
            const ap = root._findAp(ssid);
            if (!ap) return "not-found: " + ssid;
            root.connectToWifiNetworkWithPassword(ap, password);
            return "connecting: " + ssid;
        }

        function forget(ssid: string): void { root.forgetNetwork(ssid); }

        function status(): string {
            const parts = [
                "wifi=" + (root.wifiEnabled ? "on" : "off"),
                "state=" + root.wifiStatus,
                "ssid=" + (root.networkName || "-"),
                "strength=" + root.networkStrength + "%",
                "ethernet=" + (root.ethernetConnected ? root.ethernetDevice : "-"),
                "connecting=" + (root.wifiConnecting
                    ? (root.wifiConnectTarget?.ssid ?? "?")
                    : "-"),
                "known=[" + root.knownNetworks.join(",") + "]",
                "visible=[" + root.wifiNetworks.map(n => n.ssid).join(",") + "]"
            ];
            return parts.join(" ");
        }

        function list(): string {
            return root.wifiNetworks.map(n => {
                const mark = n.active ? "*" : " ";
                const sec = n.security || "open";
                return `${mark} ${n.strength}% ${sec.padEnd(10)} ${n.ssid}`;
            }).join("\n");
        }
    }
}
