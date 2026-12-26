pragma ComponentBehavior: Bound

import QtQuick
import qs.common

Column {
    id: root

    property int currentIdx: 0
    property var occupied: [false, false, false, false, false]

    signal activated(int idx)

    spacing: Theme.ui.mainBarTickGap

    Repeater {
        model: Theme.ui.mainBarTickSlots

        Item {
            id: slot
            required property int index
            readonly property int idx: index + 1
            readonly property bool current: idx === root.currentIdx
            readonly property bool occ: !!root.occupied[index]

            width: Theme.ui.mainBarTickWidth
            height: Theme.ui.mainBarTickHeight

            Rectangle {
                readonly property int grow: slot.current ? 4 : 0
                x: -grow / 2
                width: parent.width + grow
                height: parent.height
                radius: Theme.ui.mainBarTickRadius
                color: Colors.barAccent
                opacity: slot.current ? 1.0 : (hit.containsMouse ? 0.9 : (slot.occ ? 0.8 : 0.5))
                Behavior on opacity { NumberAnimation { duration: Theme.anim.durations.xs * 0.75 } }
                Behavior on width { NumberAnimation { duration: Theme.anim.durations.xs * 0.75; easing.type: Easing.OutCubic } }
                Behavior on x { NumberAnimation { duration: Theme.anim.durations.xs * 0.75; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                id: hit
                anchors.centerIn: parent
                width: parent.width + Theme.ui.mainBarTickHitPad
                height: parent.height + Theme.ui.mainBarTickGap
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.activated(slot.idx)
            }
        }
    }
}
