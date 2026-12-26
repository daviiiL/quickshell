pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

RowLayout {
    id: root

    property string title: ""
    property string meta: ""

    Layout.fillWidth: true
    Layout.leftMargin: 14
    Layout.rightMargin: 14
    Layout.topMargin: 10
    Layout.bottomMargin: 8
    spacing: 8

    StyledText {
        role: "label"
        text: root.title
        color: Colors.inkDimmer
    }

    StyledText {
        role: "body"
        Layout.fillWidth: true
        visible: root.meta.length > 0
        text: root.meta
        horizontalAlignment: Text.AlignRight
        color: Colors.inkDim
    }
}
