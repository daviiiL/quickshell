pragma ComponentBehavior: Bound

import QtQuick
import qs.common
import qs.widgets

PanelButton {
    id: root

    layoutPreset: PanelTheme.Caption
    implicitWidth: layoutPreset === PanelTheme.Pager ? Math.max(28, label.implicitWidth)
        : label.implicitWidth + 24 + 2 * Theme.ui.mainBarHairWidth
    implicitHeight: Math.max(28, Theme.font.roles.label.lineHeight + 12)

    StyledText {
        id: label
        anchors.centerIn: parent
        role: root.layoutPreset === PanelTheme.Pager ? "caption" : "label"
        caps: root.layoutPreset === PanelTheme.Caption
        textFormat: Text.PlainText
        text: root.text
        color: root.ink
        tooltipWhenTruncated: false
    }
}
