pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

MainBarButton {
    id: root

    property color ink: hovered || active ? Colors.fgSurface : Colors.inkDim
    Behavior on ink { ColorAnimation { duration: 150; easing.type: Easing.InOutQuad } }

    active: GlobalStates.leftPanelOpen
    onActivated: GlobalStates.leftPanelOpen = !GlobalStates.leftPanelOpen

    Item {
        Layout.preferredWidth: Theme.ui.mainBarIconSize
        Layout.preferredHeight: Theme.ui.mainBarIconSize

        TintedIcon {
            anchors.fill: parent
            name: "spark"
            color: root.ink
        }
    }

    StyledText {
        role: "bodyStrong"
        text: "OpenCode"
        color: root.ink
        Layout.alignment: Qt.AlignVCenter
    }
}
