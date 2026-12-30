pragma ComponentBehavior: Bound

import QtQuick
import qs.common
import qs.services

Item {
    id: root

    required property Item button
    property bool live: true
    property int duration: Theme.anim.durations.holdConfirm
    property real progress: 0
    readonly property bool shown: live && visible
    property int source: 0
    readonly property bool holding: shown && source !== 0
        && (source < 0 ? button.pointerDown : button.keyDown === source)
    readonly property bool warning: shown && (button.hovered || holding)
    readonly property bool busy: fill.running || drain.running || steps.running
    readonly property bool saving: Power.savingPower

    signal held()

    anchors.fill: parent

    onHoldingChanged: {
        fill.stop();
        steps.stop();
        drain.stop();
        if (!holding) {
            source = 0;
            if (button.pressing || button.keyDown !== 0)
                button.resetPress();
            if (progress > 0 && shown && !Power.savingPower)
                drain.start();
            else
                progress = 0;
        } else if (Power.savingPower) {
            progress = 0;
            steps.start();
        } else {
            fill.start();
        }
    }
    onShownChanged: {
        if (shown || holding)
            return;
        drain.stop();
        progress = 0;
    }

    onSavingChanged: {
        if (!saving)
            return;
        if (drain.running) {
            drain.stop();
            progress = 0;
        }
        if (!fill.running)
            return;
        fill.stop();
        progress = Math.floor(progress * 4) / 4;
        steps.start();
    }

    Connections {
        target: root.button
        function onPointerDownChanged(): void {
            if (root.button.pointerDown && root.shown && root.source === 0)
                root.source = -1;
        }
        function onKeyDownChanged(): void {
            if (root.button.available && root.shown && root.source === 0)
                root.source = root.button.keyDown;
        }
    }

    function cancel(): void {
        button.resetPress();
    }

    function fire(): void {
        if (!holding)
            return;
        progress = 0;
        button.resetPress();
        held();
    }

    NumberAnimation {
        id: fill
        target: root
        property: "progress"
        from: 0
        to: 1
        duration: root.duration
        onFinished: root.fire()
    }

    NumberAnimation {
        id: drain
        target: root
        property: "progress"
        to: 0
        duration: Theme.anim.durations.xs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.anim.curves.standardDecel
    }

    Timer {
        id: steps
        interval: root.duration / 4
        repeat: true
        onTriggered: {
            root.progress = Math.min(1, root.progress + 0.25);
            if (root.progress < 1)
                return;
            stop();
            root.fire();
        }
    }

    Rectangle {
        objectName: "holdWash"
        anchors.fill: parent
        radius: root.button.radius
        color: Colors.criticalChipFill
        border.width: Theme.ui.mainBarHairWidth
        border.color: PanelTheme.alert
        opacity: root.warning ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            enabled: root.shown && !Power.savingPower
            NumberAnimation { duration: Theme.anim.durations.xs }
        }
    }

    Rectangle {
        objectName: "holdBar"
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        width: parent.width * root.progress
        height: 3
        radius: height / 2
        color: PanelTheme.alert
        visible: root.progress > 0
    }
}
