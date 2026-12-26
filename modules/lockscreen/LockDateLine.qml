pragma ComponentBehavior: Bound

import QtQuick
import qs.common
import qs.services
import qs.widgets
import "../../common/TypeScale.js" as TS

Row {
    id: root
    spacing: 0

    readonly property int textSize: Math.max(25, Math.min(36, Math.round((parent?.width ?? 1920) * 0.0175)))
    readonly property real capsTracking: Math.round(TS.CAPS_TRACK_PX * root.textSize / TS.REM_BASE * 100) / 100
    readonly property int textLineHeight: Math.round(Theme.font.roles.display.lineHeight * root.textSize / Theme.font.roles.display.px)
    readonly property var parts: DateTime.longDate.toUpperCase().split(" ")
    readonly property string weekday: parts[0] ?? ""
    readonly property string dayMonth: (parts[1] ?? "") + " " + (parts[2] ?? "")
    readonly property string week: "W" + DateTime.isoWeek

    StyledText {
        role: "display"
        caps: true
        font.letterSpacing: root.capsTracking
        text: root.weekday + " "
        color: Colors.inkDimmer
        font.pixelSize: root.textSize
        lineHeight: root.textLineHeight
        tooltipWhenTruncated: false
    }
    StyledText {
        role: "display"
        caps: true
        font.letterSpacing: root.capsTracking
        text: root.dayMonth
        color: Colors.fgSurface
        font.pixelSize: root.textSize
        lineHeight: root.textLineHeight
        tooltipWhenTruncated: false
    }
    StyledText {
        role: "display"
        caps: true
        font.letterSpacing: root.capsTracking
        text: "  "
        font.pixelSize: root.textSize
        lineHeight: root.textLineHeight
        tooltipWhenTruncated: false
    }
    StyledText {
        role: "display"
        caps: false
        text: "·"
        color: Colors.inkDimmer
        font.pixelSize: root.textSize
        lineHeight: root.textLineHeight
        tooltipWhenTruncated: false
    }
    StyledText {
        role: "display"
        caps: true
        font.letterSpacing: root.capsTracking
        text: "  " + root.week
        color: Colors.inkDimmer
        font.pixelSize: root.textSize
        lineHeight: root.textLineHeight
        tooltipWhenTruncated: false
    }
}
