pragma ComponentBehavior: Bound

import QtQuick
import qs.common
import qs.widgets

SheetField {
    id: root
    required property string heading

    anchors {
        top: parent.top
        left: parent.left
        right: parent.right
        topMargin: title.implicitHeight + 26
        leftMargin: 18
        rightMargin: 18
    }

    StyledText {
        id: title
        anchors.bottom: parent.top
        anchors.bottomMargin: 10
        width: parent.width
        role: "heading"
        textFormat: Text.PlainText
        text: root.heading
        color: Colors.fgSurface
    }
}
