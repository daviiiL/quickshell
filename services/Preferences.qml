pragma ComponentBehavior: Bound
pragma Singleton

import Quickshell
import Quickshell.Io as Io
import QtQuick
import qs.common
import qs.services

Singleton {
    id: root

    property bool darkMode
    property bool usePreferredScheme
    property bool openrazerInstalled
    property bool focusedMode
    property var appUsage: ({})    // { [appId]: { count: int, last: epochMillis } }
    property var pinnedApps: []     // ordered list of appId strings
    property string wallpaperPath
    property string matugenScheme
    property int fontOffset: 0
    readonly property int minFontOffset: -2
    readonly property int maxFontOffset: 5
    readonly property var defaultIdleSet: ({ lock: 300, screenOff: 360, suspend: 420 })
    property var idleAc: ({ lock: 300, screenOff: 360, suspend: 420 })
    property var idleBattery: ({ lock: 300, screenOff: 360, suspend: 420 })
    property bool showBatteryPercentInBar: true
    // Centre-of-bar motto. No UI on purpose: flip it in ~/.cache/quickshell_preferences.json
    // ("showBarMotto": true) or change the default here, then reload the shell.
    property bool showBarMotto: false

    property string opencodeDefaultModel: ""
    property string opencodeDefaultDir: ""
    readonly property int opencodeChatOffset: clampFontOffset(defaultAdapter.opencodeChatOffset)
    readonly property int opencodeSidebarOffset: clampFontOffset(defaultAdapter.opencodeSidebarOffset)
    readonly property int opencodeComposerOffset: clampFontOffset(defaultAdapter.opencodeComposerOffset)
    readonly property int opencodeButtonPercent: defaultAdapter.opencodeButtonPercent === 0 ? 0
        : Math.max(25, Math.min(60, defaultAdapter.opencodeButtonPercent))
    property alias opencodeReservation: defaultAdapter.opencodeReservation
    property alias opencodeDockPinned: defaultAdapter.opencodeDockPinned
    property alias opencodePanelMigrated: defaultAdapter.opencodePanelMigrated
    property bool opencodePanelConfirmed: false
    property alias opencodeDetached: defaultAdapter.opencodeDetached
    property alias opencodeExport: defaultAdapter.opencodeExport
    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string preferenceCacheFile: root.homeDir + "/.cache/quickshell_preferences.json"
    readonly property string defaultWallpaperPath: Quickshell.shellPath("assets/default_paper.jpg")
    property bool isLoaded: false

    function setDarkMode(on: bool): void {
        root.darkMode = on;
        defaultAdapter.darkMode = on;
    }

    function toggleFocusMode(): void {
        root.focusedMode = !root.focusedMode;
        defaultAdapter.focusedMode = root.focusedMode;
    }

    function setWallpaperPath(path: string) {
        root.wallpaperPath = path;
        defaultAdapter.storedWallpaperPath = path;
    }

    function clampFontOffset(offset: real): int {
        return Math.max(root.minFontOffset, Math.min(root.maxFontOffset, Math.round(offset)));
    }

    function setFontOffset(offset: real): void {
        const clamped = root.clampFontOffset(offset);
        root.fontOffset = clamped;
        GlobalStates.fontOffset = clamped;
        defaultAdapter.fontOffset = clamped;
    }

    function normalizeIdleSet(raw: var): var {
        const out = Object.assign({}, root.defaultIdleSet);
        if (!raw || typeof raw !== "object")
            return out;
        for (const key of ["lock", "screenOff", "suspend"]) {
            const v = Number(raw[key]);
            if (Number.isInteger(v) && v >= 0)
                out[key] = v;
        }
        return out;
    }

    function parseJsonObject(json: string): var {
        try { return JSON.parse(json || "{}"); } catch (e) { return ({}); }
    }

    function setIdleTimer(which: string, key: string, seconds: int): void {
        if (which !== "ac" && which !== "battery")
            return;
        if (key !== "lock" && key !== "screenOff" && key !== "suspend")
            return;
        const base = which === "ac" ? root.idleAc : root.idleBattery;
        const next = Object.assign({}, base);
        next[key] = Math.max(0, Math.round(seconds));
        if (which === "ac") {
            root.idleAc = next;
            defaultAdapter.idleAcJson = JSON.stringify(next);
        } else {
            root.idleBattery = next;
            defaultAdapter.idleBatteryJson = JSON.stringify(next);
        }
    }

    function setShowBatteryPercentInBar(on: bool): void {
        root.showBatteryPercentInBar = on;
        defaultAdapter.showBatteryPercentInBar = on;
    }

    function setOpencodeDefaultModel(s: string): void {
        root.opencodeDefaultModel = s;
        defaultAdapter.opencodeDefaultModel = s;
    }

    function setOpencodeDefaultDir(s: string): void {
        root.opencodeDefaultDir = s;
        defaultAdapter.opencodeDefaultDir = s;
    }

    function setOpencodeChatOffset(value: real): void {
        defaultAdapter.opencodeChatOffset = clampFontOffset(value);
    }

    function setOpencodeSidebarOffset(value: real): void {
        defaultAdapter.opencodeSidebarOffset = clampFontOffset(value);
    }

    function setOpencodeComposerOffset(value: real): void {
        defaultAdapter.opencodeComposerOffset = clampFontOffset(value);
    }

    function setOpencodeButtonPercent(value: int): void {
        defaultAdapter.opencodeButtonPercent = value === 0 ? 0 : Math.max(25, Math.min(60, value));
    }

    function resetOpencodePanel(): void {
        prefFileView.resettingPanel = true;
        setOpencodeChatOffset(0);
        setOpencodeSidebarOffset(0);
        setOpencodeComposerOffset(0);
        setOpencodeButtonPercent(0);
        opencodeReservation = false;
        opencodeExport = false;
        prefFileView.resettingPanel = false;
        prefFileView.save();
    }

    function recordLaunch(appId: string): void {
        if (!appId)
            return;
        const usage = Object.assign({}, root.appUsage);
        const prev = usage[appId] || { "count": 0, "last": 0 };
        usage[appId] = { "count": prev.count + 1, "last": Date.now() };
        root.appUsage = usage;
        defaultAdapter.appUsageJson = JSON.stringify(usage);
    }

    function isPinned(appId: string): bool {
        if (!appId)
            return false;
        return root.pinnedApps.indexOf(appId) !== -1;
    }

    function setPinned(appId: string, pinned: bool): void {
        if (!appId)
            return;
        const list = root.pinnedApps.slice();
        const idx = list.indexOf(appId);
        if (pinned && idx === -1)
            list.push(appId);
        else if (!pinned && idx !== -1)
            list.splice(idx, 1);
        else
            return;
        root.pinnedApps = list;
        defaultAdapter.pinnedAppsJson = JSON.stringify(list);
    }

    Io.JsonAdapter {
        id: defaultAdapter

        property bool darkMode
        property string storedWallpaperPath
        property string storedMatugenScheme
        property bool usePreferredScheme
        property bool openrazerInstalled
        property bool focusedMode
        property int fontOffset: 0
        property string appUsageJson: "{}"
        property string pinnedAppsJson: "[]"
        property string idleAcJson: "{}"
        property string idleBatteryJson: "{}"
        property bool showBatteryPercentInBar: true
        property bool showBarMotto: false

        property string opencodeDefaultModel: ""
        property string opencodeDefaultDir: ""
        property int opencodeChatOffset: 0
        property int opencodeSidebarOffset: 0
        property int opencodeComposerOffset: 0
        property int opencodeButtonPercent: 0
        property bool opencodeReservation: false
        property bool opencodeDockPinned: true
        property bool opencodePanelMigrated: false
        property bool opencodeDetached: false
        property bool opencodeExport: false
    }

    Io.Process {
        id: tightenPrefs
        command: ["chmod", "600", root.preferenceCacheFile]
    }

    Io.FileView {
        id: panelCheck
        blockLoading: true
        onLoaded: {
            const saved = root.parseJsonObject(text());
            if (saved?.opencodePanelMigrated === true && saved.opencodeDockPinned === root.opencodeDockPinned
                    && saved.opencodeDetached === root.opencodeDetached)
                root.opencodePanelConfirmed = true;
        }
    }

    Io.FileView {
        id: prefFileView
        blockLoading: true
        blockWrites: root.opencodePanelMigrated && !root.opencodePanelConfirmed
        path: root.preferenceCacheFile
        adapter: defaultAdapter

        property bool resettingPanel: false
        onAdapterUpdated: {
            if (resettingPanel)
                return;
            if (root.opencodePanelMigrated && !root.opencodePanelConfirmed)
                Qt.callLater(prefFileView.save);
            else
                save();
        }

        function save(): void {
            if (!root.isLoaded)
                return;
            prefFileView.writeAdapter();
            if (root.opencodePanelMigrated && !root.opencodePanelConfirmed) {
                if (panelCheck.path === root.preferenceCacheFile)
                    panelCheck.reload();
                else
                    panelCheck.path = root.preferenceCacheFile;
            }
            tightenPrefs.running = true;
        }

        onLoaded: {
            root.darkMode = defaultAdapter.darkMode;
            GlobalStates.darkMode = root.darkMode;
            root.matugenScheme = defaultAdapter.storedMatugenScheme;
            root.wallpaperPath = defaultAdapter.storedWallpaperPath;
            root.usePreferredScheme = defaultAdapter.usePreferredScheme;
            root.openrazerInstalled = defaultAdapter.openrazerInstalled;
            root.focusedMode = defaultAdapter.focusedMode;
            root.fontOffset = root.clampFontOffset(defaultAdapter.fontOffset);
            GlobalStates.fontOffset = root.fontOffset;
            try {
                const usage = JSON.parse(defaultAdapter.appUsageJson || "{}");
                root.appUsage = (usage && typeof usage === "object" && !Array.isArray(usage)) ? usage : ({});
            } catch (e) {
                root.appUsage = ({});
            }
            try {
                const pins = JSON.parse(defaultAdapter.pinnedAppsJson || "[]");
                root.pinnedApps = Array.isArray(pins) ? pins : [];
            } catch (e) {
                root.pinnedApps = [];
            }

            root.idleAc = root.normalizeIdleSet(root.parseJsonObject(defaultAdapter.idleAcJson));
            root.idleBattery = root.normalizeIdleSet(root.parseJsonObject(defaultAdapter.idleBatteryJson));
            root.showBatteryPercentInBar = defaultAdapter.showBatteryPercentInBar;
            root.showBarMotto = defaultAdapter.showBarMotto;

            root.opencodeDefaultModel = defaultAdapter.opencodeDefaultModel || "";
            root.opencodeDefaultDir = defaultAdapter.opencodeDefaultDir || "";
            root.opencodePanelConfirmed = defaultAdapter.opencodePanelMigrated;

            root.isLoaded = true;
            tightenPrefs.running = true;
        }

        onLoadFailed: {
            defaultAdapter.darkMode = true;
            defaultAdapter.storedWallpaperPath = root.defaultWallpaperPath;
            defaultAdapter.storedMatugenScheme = "scheme-tonal-spot";
            defaultAdapter.usePreferredScheme = true;
            defaultAdapter.openrazerInstalled = false;
            defaultAdapter.focusedMode = false;
            defaultAdapter.fontOffset = 0;

            root.darkMode = true;
            GlobalStates.darkMode = true;
            root.wallpaperPath = root.defaultWallpaperPath;
            root.matugenScheme = "scheme-tonal-spot";
            root.usePreferredScheme = true;
            root.openrazerInstalled = false;
            root.focusedMode = false;
            root.fontOffset = 0;
            GlobalStates.fontOffset = 0;

            defaultAdapter.appUsageJson = "{}";
            defaultAdapter.pinnedAppsJson = "[]";
            root.appUsage = ({});
            root.pinnedApps = [];

            defaultAdapter.idleAcJson = JSON.stringify(root.defaultIdleSet);
            defaultAdapter.idleBatteryJson = JSON.stringify(root.defaultIdleSet);
            defaultAdapter.showBatteryPercentInBar = true;
            defaultAdapter.showBarMotto = false;
            root.idleAc = Object.assign({}, root.defaultIdleSet);
            root.idleBattery = Object.assign({}, root.defaultIdleSet);
            root.showBatteryPercentInBar = true;
            root.showBarMotto = false;

            root.isLoaded = true;
            prefFileView.writeAdapter();
            tightenPrefs.running = true;
            Wallpapers.applyWithCurPreferences(root.defaultWallpaperPath, true, "scheme-tonal-spot");
        }
    }
}
