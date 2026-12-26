pragma ComponentBehavior: Bound

import QtQuick
import qs.common
import qs.services
import qs.widgets
import "../../common/TypeScale.js" as TS

PopupSurface {
    id: root

    readonly property bool cjkFace: Fcitx.isCjk

    implicitWidth: 220
    implicitHeight: 56
    radius: Theme.ui.radius.sm
    compact: true

    readonly property real restTracking: nameText.caps
        ? Math.round(TS.CAPS_TRACK_PX * Theme.font.rem / TS.REM_BASE * 100) / 100
        : nameText.roleFont.letterSpacing

    SequentialAnimation {
        id: trackIn
        NumberAnimation {
            target: nameText
            property: "font.letterSpacing"
            from: 0
            to: root.restTracking
            duration: 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.anim.curves.standardDecel
        }
        ScriptAction {
            script: nameText.font.letterSpacing = root.restTracking
        }
    }
    onRestTrackingChanged: if (!trackIn.running) nameText.font.letterSpacing = root.restTracking

    Connections {
        target: Fcitx
        function onSwitched() {
            trackIn.restart();
        }
    }

    Component.onCompleted: {
        trackIn.restart();
    }

    Rectangle {
        id: tile
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(34, codeText.implicitWidth + 4)
        height: Math.max(34, codeText.implicitHeight + 8)
        radius: 3
        color: Colors.well
        border.width: 1
        border.color: Colors.line

        StyledText {
            id: codeText
            role: "title"
            caps: !root.cjkFace
            font.family: root.cjkFace ? "LXGW WenKai" : roleFont.family
            anchors.centerIn: parent
            text: Fcitx.currentCode
            color: Colors.fgSurface
        }
    }

    StyledText {
        id: nameText
        role: "bodyStrong"
        caps: !root.cjkFace
        tooltipWhenTruncated: false
        x: tile.x + tile.width + 14
        width: Math.min(implicitWidth, (groupText.visible ? groupText.x - 8 : 204) - x)
        anchors.verticalCenter: parent.verticalCenter
        text: Fcitx.currentDisplay
        color: Colors.fgSurface
    }

    // -- group index (fixed right column) -------------------------------------
    StyledText {
        id: groupText
        role: "body"
        x: 204 - width
        anchors.verticalCenter: parent.verticalCenter
        visible: Fcitx.groupTotal > 0
        text: Fcitx.groupIndex + "/" + Fcitx.groupTotal
        color: Colors.inkDimmer
    }
}
