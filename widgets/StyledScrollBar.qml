import QtQuick
import QtQuick.Controls
import qs.common

// Thin overlay scrollbar that only appears while the view is scrolling or the
// bar itself is hovered/dragged, then fades out. Attach with
// `ScrollBar.vertical: StyledScrollBar {}` on any Flickable/ListView.
ScrollBar {
    id: root

    policy: ScrollBar.AsNeeded
    interactive: true
    hoverEnabled: true
    minimumSize: 0.08
    padding: 2
    implicitWidth: 8
    implicitHeight: 8

    property int hideDelay: 900
    property bool shown: false

    onActiveChanged: {
        if (active) {
            shown = true;
            hideTimer.stop();
        } else {
            hideTimer.restart();
        }
    }

    Timer {
        id: hideTimer
        interval: root.hideDelay
        onTriggered: if (!root.active) root.shown = false
    }

    background: null

    contentItem: Rectangle {
        implicitWidth: 4
        implicitHeight: 4
        radius: 2
        color: root.pressed ? Colors.inkDim : Colors.inkFaint
        opacity: root.shown && root.size < 1 ? (root.pressed || root.hovered ? 1 : 0.9) : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.anim.durations.xs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.anim.curves.standard
            }
        }
        Behavior on color { ColorAnimation { duration: Theme.anim.durations.xs } }
    }
}
