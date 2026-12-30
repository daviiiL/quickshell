pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

PanelButton {
    id: root

    layoutPreset: PanelTheme.Sheet
    property string note: ""
    property string trailingIcon: ""
    property bool mirrorIcon: false
    property real noteLimit: metrics.noteLimit ?? Number.POSITIVE_INFINITY
    readonly property var metrics: PanelTheme.row(layoutPreset)
    property bool showIcon: true
    readonly property real naturalWidth: content.implicitWidth + 2 * metrics.inset

    implicitHeight: metrics.height

    RowLayout {
        id: content
        anchors.fill: parent
        anchors.leftMargin: root.metrics.inset
        anchors.rightMargin: anchors.leftMargin
        spacing: root.metrics.spacing

        MaterialSymbol {
            id: glyph
            visible: root.icon !== ""
            opacity: root.showIcon ? 1 : 0
            textFormat: Text.PlainText
            icon: root.icon
            iconRole: root.metrics.icon
            fontColor: root.ink
            transform: Scale {
                origin.x: glyph.width / 2
                xScale: root.mirrorIcon ? -1 : 1
            }
        }

        StyledText {
            typeScale: root.layoutPreset === PanelTheme.Rail ? PanelTheme.sidebarFont : Theme.font
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            role: root.metrics.role
            textFormat: Text.PlainText
            text: root.text
            color: root.ink
            tooltipWhenTruncated: !!root.metrics.tooltip
        }

        StyledText {
            typeScale: root.layoutPreset === PanelTheme.Rail ? PanelTheme.sidebarFont : Theme.font
            visible: root.note !== ""
            Layout.maximumWidth: root.noteLimit
            role: "caption"
            textFormat: Text.PlainText
            text: root.note
            color: root.available ? Colors.inkDimmer : PanelTheme.muted
            tooltipWhenTruncated: false
        }

        MaterialSymbol {
            visible: root.trailingIcon !== ""
            Layout.leftMargin: 2
            textFormat: Text.PlainText
            icon: root.trailingIcon
            iconRole: "sm"
            fontColor: root.ink
        }
    }
}
