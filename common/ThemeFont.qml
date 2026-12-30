pragma ComponentBehavior: Bound

import QtQuick
import qs.common
import "TypeScale.js" as TS

QtObject {
    id: themeFont

    readonly property FontFamily family: FontFamily {}
    readonly property FontSize size: FontSize { rem: themeFont.rem }
    readonly property FontTracking tracking: FontTracking {}

    property int offset: 0
    readonly property int rem: TS.remFor(GlobalStates.fontOffset + offset)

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
