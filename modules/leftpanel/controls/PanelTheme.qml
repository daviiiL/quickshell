pragma Singleton

import QtQuick
import qs.common
import qs.services
import "../../../common/TypeScale.js" as TS

QtObject {
    enum Role { Default, Primary, Alert, Warning, Success, Subtle }
    enum Layout { Plain, Rail, Menu, Sheet, Caption, Composer, Pager, Inline, Field }

    readonly property ThemeFont chatFont: ThemeFont { offset: Preferences.opencodeChatOffset }
    readonly property ThemeFont sidebarFont: ThemeFont { offset: Preferences.opencodeSidebarOffset }
    readonly property ThemeFont composerFont: ThemeFont { offset: Preferences.opencodeComposerOffset }
    readonly property var reading: TS.reading(chatFont.rem)
    readonly property var expandedReading: TS.reading(chatFont.rem, true)
    readonly property int proseWidth: 900
    readonly property int compactWidth: Theme.ui.aiPanelWidth - Theme.ui.aiRailWidth

    function readingInset(width: real): int {
        return Math.max(0, Math.floor((width - proseWidth) / 2));
    }

    readonly property var railRow: ({ role: "bodyStrong", icon: "md", inset: 8 + Theme.ui.mainBarHairWidth,
        spacing: 9, height: Math.max(32, sidebarFont.roles.bodyStrong.lineHeight + 12), noteLimit: 72 })
    readonly property var menuRow: ({ role: "body", icon: "sm", inset: 9,
        spacing: 9, height: Math.max(30, Theme.font.roles.body.lineHeight + 10) })
    readonly property var sheetRow: ({ role: "body", icon: "md", inset: 8,
        spacing: 10, height: Math.max(32, Theme.font.roles.body.lineHeight + 12), tooltip: true })

    function row(preset: int): var {
        return preset === PanelTheme.Rail ? railRow : preset === PanelTheme.Menu ? menuRow : sheetRow;
    }

    readonly property var actions: ({
        new: { icon: "add", label: "New" },
        model: { icon: "smart_toy", label: "Model" },
        effort: { icon: "speed", label: "Effort" },
        compact: { icon: "compress", label: "Compact" },
        export: { icon: "download", label: "Export" },
        dock: { icon: "dock_to_right", label: "Dock Left" },
        detach: { icon: "open_in_new", label: "Detach" },
        pinDock: { icon: "keep", label: "Reserve space" },
        unpinDock: { icon: "keep_off", label: "Float over windows" },
        clearSession: { icon: "clear_all", label: "Clear Session", role: PanelTheme.Alert },
        hideDirectory: { icon: "visibility_off", label: "Hide directory in this panel" },
        closePanel: { icon: "left_panel_close", label: "Close Panel" },
        send: { icon: "arrow_forward", label: "Send" },
        latest: { icon: "arrow_downward", label: "Go to latest" },
        stop: { icon: "stop", label: "Stop" },
        cancel: { label: "Cancel" },
        submit: { label: "Submit", role: PanelTheme.Primary },
        once: { label: "Once", role: PanelTheme.Primary },
        always: { label: "Always" },
        reject: { label: "Reject" },
        clear: { label: "Clear" },
        retry: { label: "Retry" },
        resendQueued: { icon: "refresh", label: "Retry", role: PanelTheme.Primary },
        retryHistory: { label: "Retry history" },
        copy: { icon: "content_copy", label: "Copy" }
    })

    readonly property color alert: Colors.error
    readonly property color primary: Colors.primary
    readonly property color warning: Colors.warning
    readonly property color success: Colors.live
    readonly property color muted: Colors.inkFaint
    readonly property color rail: GlobalStates.darkMode ? "#101012" : Colors.raisedSide
    readonly property color selectedRail: GlobalStates.darkMode ? "#26262b" : Colors.well
    readonly property color composer: GlobalStates.darkMode ? "#171719" : Colors.raisedSide
    readonly property color bubble: GlobalStates.darkMode ? "#242426" : Colors.surfaceContainerHigh
    readonly property color pendingBubble: GlobalStates.darkMode ? "#1b1b1e" : Colors.surfaceContainer
    readonly property color code: GlobalStates.darkMode ? "#121315" : Colors.well
    readonly property color tableHeader: GlobalStates.darkMode ? "#202124" : Colors.surfaceContainerHigh
    readonly property color author: GlobalStates.darkMode ? "#a29fa4" : Colors.inkDimmer
    readonly property color prose: GlobalStates.darkMode ? "#ddd9d5" : Colors.fgSurface

    function accent(role: int): color {
        switch (role) {
        case PanelTheme.Alert: return alert;
        case PanelTheme.Primary: return primary;
        case PanelTheme.Warning: return warning;
        case PanelTheme.Success: return success;
        case PanelTheme.Subtle: return Colors.inkDimmer;
        default: return Colors.inkDim;
        }
    }

    function statusRole(tone: string): int {
        switch (tone) {
        case "err": return PanelTheme.Alert;
        case "warn": return PanelTheme.Warning;
        case "work": return PanelTheme.Primary;
        case "live": return PanelTheme.Success;
        default: return PanelTheme.Default;
        }
    }
}
