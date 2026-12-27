pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets

Rectangle {
    id: root

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight
    radius: Theme.ui.mainBarButtonRadius
    color: "transparent"

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 10

        RowLayout {
            spacing: 0

            StyledText {
                role: "title"
                text: DateTime.hrs
                color: Colors.fgSurface
            }

            StyledText {
                id: colon
                role: "title"
                text: ":"
                color: Colors.barAccent

                SequentialAnimation on opacity {
                    running: !Power.savingPower
                    loops: Animation.Infinite
                    onStopped: colon.opacity = 1
                    NumberAnimation { from: 1;    to: 0.35; duration: 1000 }
                    NumberAnimation { from: 0.35; to: 1;    duration: 1000 }
                }
            }

            StyledText {
                role: "title"
                text: DateTime.mins
                color: Colors.fgSurface
            }
        }

        Rectangle {
            Layout.preferredHeight: 14
            Layout.preferredWidth: 1
            color: Colors.hair
        }

        StyledText {
            role: "body"
            tooltipWhenTruncated: false
            text: DateTime.date
            color: Colors.inkDim
            Layout.preferredWidth: Math.round(62 * Theme.font.rem / 14)
            horizontalAlignment: Text.AlignLeft
        }
    }
}
