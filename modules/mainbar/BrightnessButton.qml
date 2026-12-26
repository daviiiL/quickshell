pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets

MainBarButton {
    id: root

    contentGap: 3

    readonly property real level: (typeof Brightness !== "undefined" && Brightness.brightness !== undefined)
                                    ? Brightness.brightness / 100
                                    : 0.72

    readonly property string iconName: {
        if (root.level < 0.15) return "brightness-1";
        if (root.level < 0.55) return "brightness-2";
        return "brightness-3";
    }

    readonly property string srcId: "brightness"
    active: GlobalStates.rightPanelOpen && GlobalStates.rightPanelSource === srcId

    onActivated: {
        if (GlobalStates.rightPanelOpen && GlobalStates.rightPanelSource === srcId) {
            GlobalStates.rightPanelOpen = false;
            GlobalStates.rightPanelSource = "";
        } else {
            GlobalStates.rightPanelSource = srcId;
            GlobalStates.rightPanelOpen = true;
        }
    }

    TintedIcon {
        Layout.preferredWidth:  Theme.ui.mainBarIconSize
        Layout.preferredHeight: Theme.ui.mainBarIconSize
        name: root.iconName
        color: root.hovered ? Colors.fgSurface : Colors.inkDim
        Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.InOutQuad } }
    }

    TextMetrics { id: pctMetrics; font: Theme.font.fonts.bodyStrong; text: "100%" }

    StyledText {
        role: "bodyStrong"
        tooltipWhenTruncated: false
        text: Math.round(root.level * 100) + "%"
        color: root.hovered ? Colors.fgSurface : Colors.inkDim
        Layout.preferredWidth: Math.max(40, Math.ceil(pctMetrics.advanceWidth))
        horizontalAlignment: Text.AlignRight
    }
}
