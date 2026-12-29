import QtQuick
import qs.widgets

StyledText {
    property int theme: PanelTheme.Subtle
    role: "body"
    textFormat: Text.PlainText
    color: PanelTheme.accent(theme)
}
