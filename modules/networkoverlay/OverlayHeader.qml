pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

RowLayout {
    id: root

    property string title: "network"
    property string state: ""

    Layout.fillWidth: true
    Layout.leftMargin: 12
    Layout.rightMargin: 12
    Layout.topMargin: 10
    Layout.bottomMargin: 8
    spacing: 6

    StyledText {
        role: "label"
        text: root.title
        color: Colors.inkDimmer
    }

    StyledText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        role: "caption"
        visible: root.state.length > 0
        text: root.state
        horizontalAlignment: Text.AlignRight
        color: Colors.inkDim
    }
}
