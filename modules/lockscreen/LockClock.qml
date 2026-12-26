pragma ComponentBehavior: Bound

import QtQuick
import qs.common
import qs.services
import qs.widgets

Row {
    id: root

    readonly property int clockSize: Math.max(50, Math.min(72, Math.round((parent?.width ?? 1920) * 0.035)))
    readonly property real k: root.clockSize / Theme.font.roles.display.px
    readonly property int clockLineHeight: Math.round(Theme.font.roles.display.lineHeight * root.k)
    readonly property real clockTracking: Math.round(Theme.font.roles.display.letterSpacing * root.k * 100) / 100

    spacing: 0

    StyledText {
        role: "display"
        text: DateTime.hrs
        color: Colors.fgSurface
        font.pixelSize: root.clockSize
        font.letterSpacing: root.clockTracking
        lineHeight: root.clockLineHeight
        font.features: ({ "tnum": 1 })
        tooltipWhenTruncated: false
    }

    StyledText {
        role: "display"
        text: ":"
        color: Colors.barAccent
        font.pixelSize: root.clockSize
        font.letterSpacing: root.clockTracking
        lineHeight: root.clockLineHeight
        font.features: ({ "tnum": 1 })
        tooltipWhenTruncated: false

        SequentialAnimation on opacity {
            loops: Animation.Infinite
            NumberAnimation { from: 1;    to: 0.35; duration: 1000 }
            NumberAnimation { from: 0.35; to: 1;    duration: 1000 }
        }
    }

    StyledText {
        role: "display"
        text: DateTime.mins
        color: Colors.fgSurface
        font.pixelSize: root.clockSize
        font.letterSpacing: root.clockTracking
        lineHeight: root.clockLineHeight
        font.features: ({ "tnum": 1 })
        tooltipWhenTruncated: false
    }
}
