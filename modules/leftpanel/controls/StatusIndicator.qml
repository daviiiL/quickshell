import QtQuick
import qs.common

Rectangle {
    property string tone: ""
    property int theme: PanelTheme.statusRole(tone)
    width: 7
    height: width
    radius: width / 2
    color: theme === PanelTheme.Default ? PanelTheme.muted : PanelTheme.accent(theme)
}
