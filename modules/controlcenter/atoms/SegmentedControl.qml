pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    property var options: []
    property string current: ""
    property bool available: true
    property int minWidth: 0

    signal selected(string id)

    readonly property int count: root.options.length
    property real widest: 0
    readonly property real columnWidth: root.count > 0 ? Math.max(root.widest, root.minWidth / root.count) : 0

    implicitWidth: root.columnWidth * root.count + 2
    implicitHeight: 30
    Layout.minimumWidth: root.implicitWidth
    Layout.preferredWidth: root.implicitWidth
    Layout.preferredHeight: 30
    Layout.alignment: Qt.AlignVCenter
    radius: Theme.ui.radius.sm
    color: "transparent"
    border.width: 1
    border.color: root.available ? Colors.hairHot : Colors.line

    function remeasure(): void {
        let w = 0;
        for (let i = 0; i < segs.count; i++) {
            const s = segs.itemAt(i);
            if (s) w = Math.max(w, s.contentWidth);
        }
        root.widest = w;
    }

    Row {
        x: 1
        y: 1
        height: root.height - 2

        Repeater {
            id: segs
            model: root.options
            onItemAdded: Qt.callLater(root.remeasure)

            Rectangle {
                id: seg
                required property var modelData
                required property int index

                readonly property bool on: root.available && seg.modelData.id === root.current
                readonly property bool hot: root.available && !seg.on && segMouse.containsMouse
                readonly property real contentWidth: content.implicitWidth + 24
                onContentWidthChanged: Qt.callLater(root.remeasure)

                width: root.columnWidth
                height: parent.height
                readonly property bool first: seg.index === 0
                readonly property bool last: seg.index === root.count - 1
                readonly property real arc: root.radius - 1
                topLeftRadius: seg.first ? seg.arc : 0
                bottomLeftRadius: seg.first ? seg.arc : 0
                topRightRadius: seg.last ? seg.arc : 0
                bottomRightRadius: seg.last ? seg.arc : 0
                color: seg.on ? Colors.wellOn : (seg.hot ? Qt.alpha(Colors.fgSurface, 0.03) : "transparent")

                Rectangle {
                    visible: seg.index > 0
                    width: 1
                    height: parent.height
                    color: Colors.line
                }

                RowLayout {
                    id: content
                    anchors.centerIn: parent
                    spacing: 6

                    MaterialSymbol {
                        visible: !!seg.modelData.icon
                        icon: seg.modelData.icon ?? ""
                        iconRole: "sm"
                        fill: seg.on ? 1 : 0
                        fontColor: !root.available ? Colors.inkFaint : ((seg.on || seg.hot) ? Colors.fgSurface : Colors.inkDim)
                    }

                    StyledText {
                        role: "bodyStrong"
                        text: seg.modelData.label
                        color: !root.available ? Colors.inkDimmer : ((seg.on || seg.hot) ? Colors.fgSurface : Colors.inkDim)
                        tooltipWhenTruncated: false
                    }
                }

                Rectangle {
                    visible: seg.on
                    anchors.bottom: parent.bottom
                    x: seg.first ? 2 : 0
                    width: parent.width - (seg.first ? 2 : 0) - (seg.last ? 2 : 0)
                    height: 2
                    radius: 1
                    color: Colors.barAccent
                }

                MouseArea {
                    id: segMouse
                    anchors.fill: parent
                    hoverEnabled: root.available
                    cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (root.available && !seg.on) root.selected(seg.modelData.id)
                }
            }
        }
    }
}
