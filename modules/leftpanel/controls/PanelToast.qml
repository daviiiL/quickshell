pragma ComponentBehavior: Bound

import QtQuick
import qs.common
import qs.services
import qs.widgets

PanelSurface {
    id: root

    property string text: ""
    readonly property bool hostVisible: Opencode.panelVisible && !!parent && parent.visible
    onHostVisibleChanged: if (!hostVisible) hideTimer.stop()

    visible: hideTimer.running

    PanelReveal { target: root }
    implicitHeight: label.implicitHeight + 18

    Connections {
        target: root.hostVisible ? Opencode : null
        function onToast(text: string): void {
            root.text = text;
            if (root.hostVisible)
                hideTimer.restart();
        }
    }

    Timer {
        id: hideTimer
        interval: 3200
    }

    PanelHint {
        id: label
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: 12
            rightMargin: 12
            topMargin: 9
        }
        role: "caption"
        text: root.text
        theme: root.theme === PanelTheme.Default ? PanelTheme.Subtle : root.theme
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        maximumLineCount: 4
        tooltipWhenTruncated: false
    }
}
