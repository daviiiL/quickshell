pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

RowLayout {
    id: root

    property string userName: Qt.application.organization || "user"
    property string initials: root.userName.substring(0, 2).toUpperCase()

    Layout.fillWidth: true
    Layout.leftMargin: 14
    Layout.rightMargin: 14
    Layout.topMargin: 14
    Layout.bottomMargin: 12
    spacing: 10

    Rectangle {
        id: avatar
        Layout.preferredWidth: 26
        Layout.preferredHeight: 26
        radius: 4
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: Colors.surfaceContainerHigh }
            GradientStop { position: 1.0; color: Colors.surfaceContainerLow }
        }
        border.color: Colors.hair
        border.width: Theme.ui.mainBarHairWidth

        StyledText {
            role: "bodyStrong"
            anchors.centerIn: parent
            text: root.initials
            color: Colors.barAccent
        }
    }

    StyledText {
        role: "title"
        Layout.alignment: Qt.AlignVCenter
        Layout.fillWidth: true
        text: root.userName
        color: Colors.fgSurface
    }
}
