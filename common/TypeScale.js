var REM_BASE = 14;

var MIN_PX = 11;

var CAPS_TRACK_PX = 0.7;

var ROLES = {
    caption:    { px: 12, lh: 16, weight: 400, trackEm: 0,      color: "inkDimmer" },
    label:      { px: 12, lh: 16, weight: 500, trackEm: 0,      color: "inkDimmer" },
    body:       { px: 14, lh: 20, weight: 400, trackEm: -0.006, color: "fgSurface" },
    bodyStrong: { px: 14, lh: 20, weight: 500, trackEm: -0.006, color: "fgSurface" },
    heading:    { px: 16, lh: 22, weight: 500, trackEm: -0.011, color: "fgSurface" },
    title:      { px: 20, lh: 26, weight: 500, trackEm: -0.017, color: "fgSurface" },
    display:    { px: 32, lh: 36, weight: 500, trackEm: -0.021, color: "fgSurface" }
};

var ICON_ROLES = { sm: 16, md: 18, lg: 21, xl: 27, xxl: 37 };

function remFor(offset) {
    return REM_BASE + offset;
}

function scale(base, rem) {
    return Math.round(base * rem / REM_BASE);
}

function metrics(role, rem) {
    var r = ROLES[role];
    if (!r)
        throw new Error("TypeScale: unknown role " + JSON.stringify(role));
    var px = Math.max(MIN_PX, scale(r.px, rem));
    return {
        px: px,
        lineHeight: scale(r.lh, rem),
        weight: r.weight,
        letterSpacing: Math.round(r.trackEm * px * 100) / 100 + 0,
        color: r.color
    };
}

function reading(rem, wide) {
    const heading = (px, height) => ({ px: scale(px, rem), lineHeight: scale(height, rem), weight: 650 });
    return {
        headings: [heading(22, 30), heading(18, 26), heading(16, 24)],
        strongWeight: 650, gap: scale(wide ? 18 : 11, rem), sectionGap: scale(wide ? 24 : 18, rem),
        body: { px: scale(wide ? 15 : 14, rem), lineHeight: scale(wide ? 25 : 23, rem) }, listHeight: scale(wide ? 28 : 26, rem),
        cell: { lineHeight: scale(36, rem), headerWeight: 600 }
    };
}

function iconPx(role, rem) {
    var base = ICON_ROLES[role];
    if (base === undefined)
        throw new Error("TypeScale: unknown icon role " + JSON.stringify(role));
    return scale(base, rem);
}

if (typeof module !== "undefined")
    module.exports = { REM_BASE, MIN_PX, CAPS_TRACK_PX, ROLES, ICON_ROLES, remFor, metrics, iconPx };
