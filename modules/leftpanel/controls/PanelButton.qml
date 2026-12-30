pragma ComponentBehavior: Bound

import QtQuick
import qs.common

Rectangle {
    id: root

    required property string intent
    readonly property var defaults: PanelTheme.actions[intent]
    property int theme: defaults?.role ?? PanelTheme.Default
    property int layoutPreset: PanelTheme.Plain
    property string text: defaults?.label || ""
    property string icon: defaults?.icon ?? ""
    property string targetKey: ""
    property bool selected: false
    property bool loading: false
    property bool usable: true
    readonly property bool outlined: layoutPreset === PanelTheme.Caption || layoutPreset === PanelTheme.Composer
    readonly property bool hoverFeedback: layoutPreset !== PanelTheme.Pager && layoutPreset !== PanelTheme.Inline
    property color accent: PanelTheme.accent(theme)
    property color surface: layoutPreset === PanelTheme.Composer ? Colors.well : "transparent"
    property color selectedSurface: layoutPreset === PanelTheme.Inline ? "transparent"
        : layoutPreset === PanelTheme.Rail ? PanelTheme.selectedRail
        : layoutPreset === PanelTheme.Menu ? Colors.well : Colors.wellOn
    readonly property bool available: enabled && usable && !loading
    activeFocusOnTab: available || activeFocus
    readonly property bool hovered: area.containsMouse && available
    readonly property bool pressing: area.pressed
    readonly property bool pointerDown: available && area.pressed && area.containsMouse && !!pressedFor
    readonly property bool down: available && ((area.pressed && area.containsMouse && !!pressedFor) || keyDown !== 0)
    readonly property string visualState: !enabled || !usable ? "disabled" : loading ? "loading"
        : down ? "pressed" : selected ? "selected" : hovered ? "hovered" : "normal"
    readonly property color ink: {
        switch (visualState) {
        case "disabled":
        case "loading": return layoutPreset === PanelTheme.Pager ? Colors.inkDimmer : PanelTheme.muted;
        case "normal": return accent;
        default: return theme === PanelTheme.Default ? Colors.fgSurface : accent;
        }
    }
    property string pressedFor: ""
    property int keyDown: 0
    property string keyFor: ""
    property bool keyed: false
    property bool assisted: false

    signal clicked()
    signal triggered(string action)
    signal rejected()

    radius: layoutPreset === PanelTheme.Composer ? Theme.ui.radius.md : Theme.ui.radius.sm
    color: {
        switch (visualState) {
        case "disabled":
        case "loading": return surface;
        case "pressed":
        case "selected": return selectedSurface;
        case "hovered": return Colors.well;
        default: return theme === PanelTheme.Primary && outlined ? Qt.alpha(accent, 0.14) : surface;
        }
    }
    border.width: Theme.ui.mainBarHairWidth + (activeFocus ? 1 : 0)
    border.color: {
        if (activeFocus) return Colors.inkDim;
        if (!available) return outlined ? Colors.hair : "transparent";
        if (layoutPreset === PanelTheme.Composer) return hovered ? PanelTheme.primary : Colors.hair;
        if (outlined && theme !== PanelTheme.Default) return accent;
        return outlined || visualState === "selected" ? Colors.hairHot : "transparent";
    }
    Accessible.role: Accessible.Button
    Accessible.name: text || intent
    Accessible.onPressAction: {
        if (!available || !visible) return;
        assisted = true;
        clicked();
        assisted = false;
    }

    onClicked: if (available && visible) triggered(intent)
    onIntentChanged: resetPress()
    onTargetKeyChanged: resetPress()
    onAvailableChanged: if (!available) resetPress()
    onVisibleChanged: if (!visible) resetPress()
    onActiveFocusChanged: if (!activeFocus) keyDown = 0

    function resetPress(): void {
        pressedFor = "";
        keyDown = 0;
        keyFor = "";
    }

    function release(from: string): void {
        if (available && visible && from === (targetKey || intent)) clicked();
        else rejected();
    }

    Keys.onPressed: event => {
        if (![Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) return;
        if (available && !event.isAutoRepeat) {
            keyDown = event.key;
            keyFor = targetKey || intent;
        }
        event.accepted = true;
    }
    Keys.onReleased: event => {
        if (event.isAutoRepeat || keyDown !== event.key) return;
        keyDown = 0;
        keyed = true;
        release(keyFor);
        keyed = false;
        event.accepted = true;
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: root.hoverFeedback
        cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: root.pressedFor = root.available ? root.targetKey || root.intent : ""
        onCanceled: root.pressedFor = ""
        onClicked: mouse => {
            const from = root.pressedFor;
            root.pressedFor = "";
            root.release(mouse || root.targetKey ? from : root.intent);
        }
    }
}
