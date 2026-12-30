import QtQuick
import qs.common
import qs.services

ParallelAnimation {
    id: root

    required property Item target
    readonly property int duration: Theme.anim.durations.revealPopup
    readonly property bool shown: target.visible
    readonly property bool saving: Power.savingPower

    onShownChanged: {
        if (shown && !Power.savingPower)
            restart();
        else
            complete();
    }

    onSavingChanged: if (saving) complete()

    NumberAnimation {
        target: root.target
        property: "opacity"
        from: 0
        to: 1
        duration: root.duration
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.anim.curves.standardDecel
    }

    NumberAnimation {
        target: root.target
        property: "scale"
        from: 0.97
        to: 1
        duration: root.duration
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.anim.curves.standardDecel
    }
}
