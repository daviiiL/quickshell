pragma ComponentBehavior: Bound

import QtQuick
import qs.common

Text {
    id: root
    property real fill: 0
    property int grad: 0
    property string iconRole: "xl"
    property int iconSize
    required property string icon
    required property color fontColor

    property bool animated: false
    property bool colorAnimated: false
    property string animateProp: "scale"
    property real animateFrom: 0
    property real animateTo: 1
    property int animateDuration: Theme.anim.durations.md
    renderType: Text.QtRendering
    renderTypeQuality: Text.HighRenderTypeQuality
    font.family: "Material Symbols Rounded"
    font.hintingPreference: Font.PreferFullHinting
    font.variableAxes: {
        "FILL": root.fill,
        "opsz": root.fontInfo.pixelSize,
        "GRAD": root.grad,
        "wght": root.fontInfo.weight
    }
    text: root.icon
    font.pixelSize: root.iconSize
        ? Math.round(root.iconSize * 4 / 3)
        : (Theme.font.icons[root.iconRole] ?? Theme.font.icons.xl)
    color: fontColor

    property bool _completed: false
    onIconRoleChanged: if (_completed) checkIconRole()
    Component.onCompleted: { _completed = true; checkIconRole(); }
    function checkIconRole(): void {
        if (Theme.font.icons[iconRole] === undefined)
            console.warn("[MaterialSymbol] unknown iconRole", iconRole);
    }

    Behavior on color {
        enabled: root.colorAnimated

        ColorAnimation {
            duration: Theme.anim.durations.md
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.anim.curves.standard
        }
    }

    Behavior on text {
        enabled: root.animated

        SequentialAnimation {
            Anim {
                to: root.animateFrom
                easing.bezierCurve: Theme.anim.curves.standardAccel
            }
            PropertyAction {}
            Anim {
                to: root.animateTo
                easing.bezierCurve: Theme.anim.curves.standardDecel
            }
        }
    }

    component Anim: NumberAnimation {
        target: root
        property: root.animateProp
        duration: root.animateDuration / 2
        easing.type: Easing.BezierSpline
    }
}
