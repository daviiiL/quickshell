pragma ComponentBehavior: Bound

import QtQuick
import qs.widgets

PanelButton {
    id: root

    implicitWidth: layoutPreset === PanelTheme.Composer ? 38 : 30
    implicitHeight: implicitWidth

    MaterialSymbol {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        icon: root.icon
        iconRole: root.layoutPreset === PanelTheme.Composer ? "xl" : "sm"
        fontColor: root.ink
    }
}
