import QtQuick
import qs.common

Rectangle {
    property int theme: PanelTheme.Default
    property int layoutPreset: PanelTheme.Plain
    property color accent: PanelTheme.accent(theme)
    readonly property bool fieldSurface: layoutPreset === PanelTheme.Field

    radius: fieldSurface ? Theme.ui.radius.sm : Theme.ui.radius.md
    color: fieldSurface ? Colors.raised : Colors.well
    border.width: Theme.ui.mainBarHairWidth
    border.color: !enabled ? Colors.hair : theme !== PanelTheme.Default ? accent
        : fieldSurface ? Colors.lineOn : Colors.hairHot
}
