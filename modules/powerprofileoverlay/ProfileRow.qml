pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    required property string iconName
    required property string name
    required property string description
    required property bool active
    property bool last: false

    signal activated()

    implicitHeight: Math.max(56, textColumn.implicitHeight + 16)
    color: (active || ma.containsMouse) ? Colors.surfaceContainerLow : "transparent"
    Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.InOutQuad } }

    Rectangle {
        visible: root.active
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 2
        color: Colors.barAccent
    }

    Rectangle {
        visible: !root.last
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
        spacing: 12

        Rectangle {
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28
            radius: Theme.ui.radius.sm
            color: Colors.well
            border.width: Theme.ui.mainBarHairWidth
            border.color: root.active ? Colors.hairHot : Colors.hair
            Behavior on border.color { ColorAnimation { duration: 150 } }

            MaterialSymbol {
                anchors.centerIn: parent
                icon: root.iconName
                iconRole: "md"
                fontColor: (root.active || ma.containsMouse) ? Colors.fgSurface : Colors.inkDim
                colorAnimated: true
                fill: root.active ? 1 : 0
            }
        }

        ColumnLayout {
            id: textColumn
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 2

            StyledText {
                Layout.fillWidth: true
                role: "bodyStrong"
                text: root.name
                color: Colors.fgSurface
            }

            StyledText {
                Layout.fillWidth: true
                role: "caption"
                text: root.description
                color: Colors.inkDimmer
            }
        }

        Rectangle {
            Layout.preferredWidth: 14
            Layout.preferredHeight: 14
            Layout.alignment: Qt.AlignVCenter
            radius: 7
            color: "transparent"
            border.width: Theme.ui.mainBarHairWidth
            border.color: root.active ? Colors.barAccent : Colors.inkFaint
            Behavior on border.color { ColorAnimation { duration: 150 } }

            Rectangle {
                anchors.centerIn: parent
                width: 6
                height: 6
                radius: 3
                color: Colors.barAccent
                opacity: root.active ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
