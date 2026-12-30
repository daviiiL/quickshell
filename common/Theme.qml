pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.common
import "TypeScale.js" as TS

Singleton {
    id: root

    readonly property ThemeFont font: ThemeFont {}
    readonly property ThemeStyle ui: ThemeStyle {}
    readonly property ThemeAnimation anim: ThemeAnimation {}

    component AnimCurves: QtObject {
        readonly property list<real> emphasized: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1]
        readonly property list<real> emphasizedAccel: [0.3, 0, 0.8, 0.15, 1, 1]
        readonly property list<real> emphasizedDecel: [0.05, 0.7, 0.1, 1, 1, 1]
        readonly property list<real> standard: [0.2, 0, 0, 1, 1, 1]
        readonly property list<real> standardAccel: [0.3, 0, 1, 1, 1, 1]
        readonly property list<real> standardDecel: [0, 0, 0, 1, 1, 1]
        readonly property list<real> expressiveFastSpatial: [0.42, 1.67, 0.21, 0.9, 1, 1]
        readonly property list<real> expressiveDefaultSpatial: [0.38, 1.21, 0.22, 1, 1, 1]
        readonly property list<real> expressiveEffects: [0.34, 0.8, 0.34, 1, 1, 1]
        readonly property list<real> dismissEase: [0.4, 0, 1, 1, 1, 1]
    }

    component AnimDurations: QtObject {
        readonly property int xs: 200
        readonly property int sm: 400
        readonly property int md: 600
        readonly property int lg: 1000
        readonly property int xl: 1500
        readonly property int expressiveFastSpatial: 350
        readonly property int expressiveDefaultSpatial: 500
        readonly property int expressiveEffects: 200
        readonly property int dismissPopup: 400
        readonly property int revealPopup: 140
        readonly property int promote: 240
        readonly property int holdConfirm: 2000
    }

    component ThemeAnimation: QtObject {
        readonly property AnimCurves curves: AnimCurves {}
        readonly property AnimDurations durations: AnimDurations {}
    }

    component ThemeFont: QtObject {
        id: themeFont

        readonly property FontFamily family: FontFamily {}
        readonly property FontSize size: FontSize { rem: themeFont.rem }
        readonly property FontTracking tracking: FontTracking {}

        readonly property int rem: TS.remFor(GlobalStates.fontOffset)

        readonly property var roles: {
            const r = themeFont.rem;
            const out = {};
            for (const name in TS.ROLES)
                out[name] = TS.metrics(name, r);
            return out;
        }

        readonly property var fonts: {
            const fam = themeFont.family.inter;
            const out = {};
            for (const name in themeFont.roles) {
                const m = themeFont.roles[name];
                out[name] = Qt.font({
                    family: fam,
                    pixelSize: m.px,
                    weight: m.weight === 500 ? Font.Medium : Font.Normal,
                    letterSpacing: m.letterSpacing
                });
            }
            return out;
        }

        readonly property font readingBody: Qt.font({ family: themeFont.family.inter, pixelSize: TS.reading(rem, true).body.px })
        readonly property font code: Qt.font({ family: themeFont.family.mono, pixelSize: themeFont.roles.caption.px })

        readonly property var icons: {
            const r = themeFont.rem;
            const out = {};
            for (const name in TS.ICON_ROLES)
                out[name] = TS.iconPx(name, r);
            return out;
        }
    }

    component ThemeStyle: QtObject {
        readonly property ThemeRadius radius: ThemeRadius {}
        readonly property ThemeElevation elevation: ThemeElevation {}
        readonly property ThemePadding padding: ThemePadding {}
        readonly property int mainBarHeight: 40
        readonly property int sidePanelWidth: 400
        readonly property int aiPanelWidth: 720
        readonly property int aiRailWidth: 192
        readonly property int borderWidth: 1
        readonly property int iconSize: 24

        readonly property int mainBarSubGroupPadX:   14
        readonly property int mainBarButtonHeight:   30
        readonly property int mainBarButtonPadX:     9
        readonly property int mainBarButtonGap:      7
        readonly property int mainBarButtonRadius:   3
        readonly property int mainBarIconSize:       18
        readonly property int mainBarDockIconSize:   18
        readonly property int mainBarDockItemSize:   30
        readonly property int mainBarDockItemGap:    3
        readonly property int mainBarDockItemRadius: 4
        readonly property int mainBarRibbonWidth:           160
        readonly property int mainBarRibbonHeight:          26
        readonly property int mainBarRibbonSliverMin:       26
        readonly property int mainBarRibbonGap:             2
        readonly property int mainBarRibbonRadius:          5
        readonly property int mainBarRibbonIcon:            18
        readonly property int mainBarRibbonIconWide:        20
        readonly property int mainBarRibbonWideAt:          32
        readonly property int mainBarRibbonCap:             5
        readonly property int mainBarRibbonEdgeDot:         4
        readonly property int mainBarRibbonEdgeDotGap:      6
        readonly property int mainBarTickWidth:             10
        readonly property int mainBarTickHeight:            2
        readonly property int mainBarTickGap:               3
        readonly property int mainBarTickSlots:             5
        readonly property int mainBarTickRibbonGap:         6
        readonly property int niriColumnGap:                8
        readonly property int mainBarRibbonFallbackDot:     6
        readonly property int mainBarRibbonUrgentDot:       5
        readonly property int mainBarRibbonUrgentDotOffset: 2
        readonly property int mainBarTickRadius:            1
        readonly property int mainBarTickHitPad:            6
        readonly property int mainBarRibbonFloatDot:        3
        readonly property int mainBarRibbonFloatLift:       3
        readonly property int mainBarRibbonFloatInset:      6
        readonly property int mainBarRibbonFloatPitch:      10
        readonly property int mainBarRibbonDash:            3
        readonly property int mainBarRibbonTipLift:         12
        readonly property int mainBarRibbonTipPadX:         9
        readonly property int mainBarRibbonTipPadY:         5
        readonly property int mainBarRibbonTipRadius:       3
        readonly property int mainBarRibbonTipSpacing:      1
        readonly property int mainBarRibbonWheelMs:         80
        readonly property int mainBarHairWidth:      1
        readonly property int mainBarBatteryWidth:   44
        readonly property int mainBarBatteryHeight:  12
        readonly property int mainBarBatterySlant:   3
    }

    component ThemeRadius: QtObject {
        readonly property int sm: 4
        readonly property int md: 8
        readonly property int lg: 12
        readonly property int xl: 16
    }

    component ThemeElevation: QtObject {
        readonly property int card: 2
        readonly property int dialog: 24
        readonly property int fab: 6
        readonly property int input: 1
        readonly property int menu: 8
        readonly property int snackbar: 6
        readonly property int tooltip: 8
    }

    component ThemePadding: QtObject {
        readonly property int xs: 4
        readonly property int sm: 8
        readonly property int md: 16
        readonly property int lg: 24
    }

    component FontFamily: QtObject {
        readonly property string inter: "Inter Nerd Font Propo"
        readonly property string mono: "JetBrains Mono"
        readonly property string inter_thin:    "Inter Nerd Font Propo"
        readonly property string inter_regular: "Inter Nerd Font Propo"
        readonly property string inter_medium:  "Inter Nerd Font Propo"
        readonly property string inter_bold:    "Inter Nerd Font Propo"
    }

    component FontSize: QtObject {
        required property int rem

        readonly property int caption:   TS.metrics("caption", rem).px
        readonly property int body:      TS.metrics("body", rem).px
        readonly property int bodyLarge: TS.metrics("heading", rem).px
        readonly property int title:     TS.metrics("title", rem).px
        readonly property int display:   TS.metrics("display", rem).px

        // Aliases for one release; delete once no call site uses them.
        readonly property int xxs: caption
        readonly property int xs:  caption
        readonly property int sm:  body
        readonly property int md:  bodyLarge
        readonly property int lg:  bodyLarge
        readonly property int xl:  title
        readonly property int xxl: title
    }

    component FontTracking: QtObject {
        readonly property real none: 0
        readonly property real caps: 1.2
    }
}
