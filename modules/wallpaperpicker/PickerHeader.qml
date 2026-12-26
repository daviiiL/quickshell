pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    required property PickerNav nav
    required property string homeDir

    signal closeRequested()

    implicitHeight: 44
    color: Colors.raisedSide

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.ui.mainBarHairWidth
        color: Colors.hair
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 6

        NavButton { icon: "arrow_back";    enabled: root.nav.canGoBack;    onActivated: root.nav.back() }
        NavButton { icon: "arrow_forward"; enabled: root.nav.canGoForward; onActivated: root.nav.forward() }
        NavButton { icon: "arrow_upward";  enabled: root.nav.canGoUp;      onActivated: root.nav.up() }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(26, pathText.implicitHeight + 6)
            Layout.leftMargin: 6
            radius: 3
            color: Colors.well
            border.color: Colors.line
            border.width: Theme.ui.mainBarHairWidth

            StyledText {
                id: pathText
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                role: "body"
                text: root.nav.display(root.homeDir)
                color: Colors.fgSurface
                elide: Text.ElideLeft
            }
        }

        StyledText {
            Layout.leftMargin: 6
            role: "bodyStrong"
            text: "Wallpaper"
            color: Colors.inkDimmer
        }

        NavButton {
            Layout.leftMargin: 6
            icon: "close"
            onActivated: root.closeRequested()
        }
    }
}
