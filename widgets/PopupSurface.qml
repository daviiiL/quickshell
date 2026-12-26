pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import qs.common

Item {
    id: root

    property bool floating: true
    property int radius: Theme.ui.radius.md
    property string dockedEdge: ""
    property bool compact: false
    default property alias content: inner.data

    readonly property bool docked: dockedEdge === "left" || dockedEdge === "right"
        || dockedEdge === "top" || dockedEdge === "bottom"
    readonly property string freeEdge: ({ left: "right", right: "left", top: "bottom", bottom: "top" })[dockedEdge] ?? ""
    readonly property int cornerRadius: docked ? 0 : radius
    readonly property bool showShadow: docked || floating

    readonly property real shadowStrength: GlobalStates.darkMode ? 1 : 0.5
    readonly property real ringAlpha: GlobalStates.darkMode ? 1 : 0.12
    property real _shadowK: shadowStrength
    property real _ringA: ringAlpha
    Behavior on _shadowK { NumberAnimation { duration: Theme.anim.durations.sm } }
    Behavior on _ringA { NumberAnimation { duration: Theme.anim.durations.sm } }

    onDockedEdgeChanged: if (dockedEdge !== "" && !docked) console.warn("[PopupSurface] unknown dockedEdge", dockedEdge)

    Item {
        id: shadowClip
        readonly property int extent: 96
        visible: root.showShadow
        clip: root.docked
        x: root.freeEdge === "left" ? -extent : root.freeEdge === "right" ? root.width : 0
        y: root.freeEdge === "top" ? -extent : root.freeEdge === "bottom" ? root.height : 0
        width: !root.docked ? root.width : (root.freeEdge === "left" || root.freeEdge === "right") ? extent : root.width
        height: !root.docked ? root.height : (root.freeEdge === "top" || root.freeEdge === "bottom") ? extent : root.height

        Item {
            id: shadowFrame
            x: -shadowClip.x
            y: -shadowClip.y
            width: root.width
            height: root.height

            RectangularShadow {
                anchors.fill: parent
                radius: root.cornerRadius
                offset.y: root.docked ? 0 : (root.compact ? 6 : 22)
                blur: root.compact ? 16 : 56
                color: Qt.alpha(Colors.shadow, (root.compact ? 0.5 : 0.72) * root._shadowK)
            }
            RectangularShadow {
                visible: !root.compact && !(root.docked && !GlobalStates.darkMode)
                anchors.fill: parent
                radius: root.cornerRadius
                offset.y: root.docked ? 0 : 4
                blur: 14
                color: Qt.alpha(Colors.shadow, 0.5 * root._shadowK)
            }
        }
    }

    Rectangle {
        visible: !root.docked
        anchors.fill: parent
        anchors.margins: -1
        radius: root.cornerRadius > 0 ? root.cornerRadius + 1 : 0
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(Colors.shadow, root._ringA)
    }

    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: Colors.raised
        border.width: root.docked ? 0 : 1
        border.color: Colors.hairHot
    }

    Rectangle {
        visible: root.docked
        color: Qt.alpha(Colors.shadow, root._ringA)
        x: root.freeEdge === "left" ? -1 : root.freeEdge === "right" ? root.width : 0
        y: root.freeEdge === "top" ? -1 : root.freeEdge === "bottom" ? root.height : 0
        width: root.freeEdge === "left" || root.freeEdge === "right" ? 1 : root.width
        height: root.freeEdge === "top" || root.freeEdge === "bottom" ? 1 : root.height
    }
    Rectangle {
        visible: root.docked
        color: Colors.hairHot
        x: root.freeEdge === "right" ? root.width - 1 : 0
        y: root.freeEdge === "bottom" ? root.height - 1 : 0
        width: root.freeEdge === "left" || root.freeEdge === "right" ? 1 : root.width
        height: root.freeEdge === "top" || root.freeEdge === "bottom" ? 1 : root.height
    }

    Item {
        id: inner
        anchors.fill: parent
    }
}
