pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets

MainBarButton {
    id: root

    contentGap: 3

    readonly property bool ready: SystemAudio.ready
    readonly property real volume: ready ? SystemAudio.volume : 0

    readonly property string srcId: "volume"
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
        name: {
            if (!root.ready) return "volume";
            if (root.volume <= 0) return "volume-muted";
            if (root.volume < 0.34) return "volume-low";
            if (root.volume < 0.67) return "volume-medium";
            return "volume";
        }
        color: root.hovered ? Colors.fgSurface : Colors.inkDim
        Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.InOutQuad } }
    }

    TextMetrics { id: pctMetrics; font: Theme.font.fonts.bodyStrong; text: "000%" }

    StyledText {
        role: "bodyStrong"
        tooltipWhenTruncated: false
        text: root.ready ? (Math.round(root.volume * 100) + "%") : "—"
        color: root.hovered ? Colors.fgSurface : Colors.inkDim
        Layout.preferredWidth: Math.max(40, Math.ceil(pctMetrics.advanceWidth))
        horizontalAlignment: Text.AlignRight
    }
}
