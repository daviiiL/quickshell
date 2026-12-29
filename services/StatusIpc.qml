pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.common
import qs.services

Scope {
    id: root

    readonly property list<string> topicNames: [
        "battery", "power", "network", "audio", "brightness", "bluetooth",
        "idle", "lock", "notifications", "theme", "panels", "inputMethod"
    ]

    function number(value) {
        return typeof value === "number" && Number.isFinite(value) ? value : null;
    }

    function positiveSeconds(value) {
        const n = Number(value);
        return Number.isFinite(n) && n > 0 ? Math.round(n) : null;
    }

    function percentOfUnit(value) {
        return typeof value === "number" && Number.isFinite(value) ? Math.round(value * 100) : null;
    }

    function text(value) {
        return typeof value === "string" && value.length > 0 ? value : null;
    }

    function battery() {
        if (!Power.isLaptopBattery)
            return { present: false };
        const remaining = positiveSeconds(Power.timeToGoal);
        return {
            present: true,
            percent: percentOfUnit(Power.percentage),
            charging: Power.isCharging,
            onBattery: Power.onBattery,
            state: UPowerDeviceState.toString(Power.state),
            timeToEmptySeconds: Power.isCharging ? null : remaining,
            timeToFullSeconds: Power.isCharging ? remaining : null,
            powerWatts: number(Power.changeRate),
            healthPercent: Power.healthSupported ? percentOfUnit(Power.healthPercentage) : null
        };
    }

    function power() {
        return {
            profile: Power.profilesAvailable ? text(Power.currentProfile) : null,
            profilesAvailable: Power.profilesAvailable,
            onBattery: Power.onBattery
        };
    }

    function network() {
        const speed = parseInt(Network.ethernetSpeed);
        return {
            wifiEnabled: Network.wifiEnabled,
            wifiState: text(Network.wifiStatus),
            wifiConnecting: Network.wifiConnecting,
            ssid: text(Network.networkName),
            signalPercent: Network.active ? number(Network.networkStrength) : null,
            ethernetConnected: Network.ethernetConnected,
            ethernetDevice: text(Network.ethernetDevice),
            ethernetSpeedMbps: Number.isFinite(speed) ? speed : null
        };
    }

    function audioNode(node, volume, muted) {
        if (!node)
            return null;
        return {
            name: SystemAudio.nodeLabel(node),
            volumePercent: percentOfUnit(volume),
            muted: muted
        };
    }

    function audio() {
        return {
            ready: SystemAudio.ready,
            output: audioNode(SystemAudio.defaultSink, SystemAudio.volume, SystemAudio.muted),
            input: audioNode(SystemAudio.defaultSource, SystemAudio.sourceVolume, SystemAudio.sourceMuted)
        };
    }

    function brightness() {
        return {
            available: Brightness.available,
            percent: Brightness.available ? Math.round(Brightness.brightness) : null,
            unavailableReason: text(Brightness.unavailableReason)
        };
    }

    function bluetooth() {
        return {
            available: SystemBluetooth.available,
            enabled: SystemBluetooth.enabled,
            discovering: SystemBluetooth.discovering,
            connectedDevices: SystemBluetooth.connectedDevices.map(device => ({
                name: text(device.name),
                batteryPercent: device.batteryAvailable ? percentOfUnit(device.battery) : null
            })),
            pairedDeviceCount: SystemBluetooth.connectedDevices.length + SystemBluetooth.pairedButNotConnectedDevices.length
        };
    }

    function idle() {
        const timeouts = IdleManager.effectiveSet || {};
        return {
            caffeinated: GlobalStates.caffeinated,
            idleDaemonRunning: IdleManager.running,
            lockAfterSeconds: positiveSeconds(timeouts.lock),
            screenOffAfterSeconds: positiveSeconds(timeouts.screenOff),
            suspendAfterSeconds: positiveSeconds(timeouts.suspend)
        };
    }

    function lock() {
        return { locked: GlobalStates.screenLocked };
    }

    function notifications() {
        const counts = {};
        for (const notif of Notifications.list)
            counts[notif.appName] = (counts[notif.appName] || 0) + 1;
        return {
            count: Notifications.list.length,
            unreadCount: Notifications.unread,
            doNotDisturb: Notifications.silent,
            apps: Object.keys(counts).map(appName => ({ appName: appName, count: counts[appName] }))
        };
    }

    function theme() {
        return {
            darkMode: GlobalStates.darkMode,
            scheme: text(Preferences.matugenScheme),
            wallpaperPath: text(Preferences.wallpaperPath),
            fontOffset: number(Preferences.fontOffset)
        };
    }

    function panels() {
        return {
            leftPanelOpen: GlobalStates.leftPanelOpen,
            rightPanelOpen: GlobalStates.rightPanelOpen,
            controlCenterOpen: GlobalStates.controlCenterOpen,
            controlCenterPane: GlobalStates.controlCenterOpen ? text(GlobalStates.controlCenterPane) : null,
            appLauncherOpen: GlobalStates.appLauncherOpen,
            clipboardHistoryOpen: GlobalStates.cliphistOverlayOpen,
            keybindHintsOpen: GlobalStates.keybindHintsOpen,
            wallpaperPickerOpen: GlobalStates.wallpaperPickerOpen,
            networkOverlayOpen: GlobalStates.networkOverlayOpen,
            powerProfileOverlayOpen: GlobalStates.powerProfileOverlayOpen
        };
    }

    function inputMethod() {
        return {
            ready: Fcitx.ready,
            id: text(Fcitx.currentIm),
            name: text(Fcitx.currentName),
            code: text(Fcitx.currentCode)
        };
    }

    function read(topic) {
        switch (topic) {
        case "battery": return battery();
        case "power": return power();
        case "network": return network();
        case "audio": return audio();
        case "brightness": return brightness();
        case "bluetooth": return bluetooth();
        case "idle": return idle();
        case "lock": return lock();
        case "notifications": return notifications();
        case "theme": return theme();
        case "panels": return panels();
        case "inputMethod": return inputMethod();
        }
        return null;
    }

    function guarded(topic) {
        try {
            return read(topic);
        } catch (error) {
            return { error: String(error) };
        }
    }

    function json(topic) {
        return JSON.stringify(guarded(topic));
    }

    function allJson() {
        const out = {};
        for (const name of topicNames)
            out[name] = guarded(name);
        return JSON.stringify(out);
    }

    IpcHandler {
        target: "status"

        function all(): string { return root.allJson(); }
        function battery(): string { return root.json("battery"); }
        function power(): string { return root.json("power"); }
        function network(): string { return root.json("network"); }
        function audio(): string { return root.json("audio"); }
        function brightness(): string { return root.json("brightness"); }
        function bluetooth(): string { return root.json("bluetooth"); }
        function idle(): string { return root.json("idle"); }
        function lock(): string { return root.json("lock"); }
        function notifications(): string { return root.json("notifications"); }
        function theme(): string { return root.json("theme"); }
        function panels(): string { return root.json("panels"); }
        function inputMethod(): string { return root.json("inputMethod"); }
    }
}
