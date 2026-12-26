pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets

MainBarButton {
    id: root

    readonly property bool highlighted: hovered || active

    active: GlobalStates.leftPanelOpen
    onActivated: GlobalStates.leftPanelOpen = !GlobalStates.leftPanelOpen

    Item {
        Layout.preferredWidth: Theme.ui.mainBarIconSize
        Layout.preferredHeight: Theme.ui.mainBarIconSize

        TintedIcon {
            anchors.fill: parent
            name: "spark"
            color: root.highlighted ? Colors.fgSurface : Colors.inkDim
            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.InOutQuad } }
        }
    }

    StyledText {
        role: "bodyStrong"
        text: "Gemini"
        color: root.highlighted ? Colors.fgSurface : Colors.inkDim
        Layout.alignment: Qt.AlignVCenter

        Behavior on color {
            ColorAnimation {
                duration: 150
            }
        }
    }
}
