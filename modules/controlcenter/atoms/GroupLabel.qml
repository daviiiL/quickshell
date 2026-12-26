pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

RowLayout {
    id: root

    property string text: ""
    property bool busy: false

    Layout.fillWidth: true
    Layout.topMargin: 20
    Layout.bottomMargin: 8
    Layout.leftMargin: 2
    Layout.rightMargin: 2
    spacing: 8

    MaterialSymbol {
        visible: root.busy
        icon: "progress_activity"
        iconRole: "sm"
        fontColor: Colors.inkDimmer
        RotationAnimator on rotation {
            running: root.busy && root.visible
            from: 0
            to: 360
            duration: 1000
            loops: Animation.Infinite
        }
    }

    StyledText {
        Layout.fillWidth: true
        role: "label"
        text: root.text
    }
}
