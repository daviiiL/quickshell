pragma ComponentBehavior: Bound

import QtQuick
import qs.common
import qs.widgets

PanelSurface {
    id: root

    property alias text: input.text
    property string placeholderText: ""

    signal accepted()

    function focusField(selectAll: bool): void {
        input.forceActiveFocus();
        if (selectAll)
            input.selectAll();
        else
            input.cursorPosition = input.text.length;
    }

    implicitHeight: Math.max(34, Theme.font.roles.body.lineHeight + 14)
    layoutPreset: PanelTheme.Field

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        font: Theme.font.fonts.body
        color: Colors.fgSurface
        selectionColor: Colors.primary
        selectedTextColor: Colors.fgPrimary
        selectByMouse: true
        onAccepted: root.accepted()
    }

    StyledText {
        anchors.fill: input
        visible: input.text.length === 0 && root.placeholderText !== ""
        role: "body"
        textFormat: Text.PlainText
        text: root.placeholderText
        color: Colors.inkDimmer
        tooltipWhenTruncated: false
    }
}
