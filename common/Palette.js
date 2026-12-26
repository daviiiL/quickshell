var palette = {
    dark: {
        primary:            "#d0bcff",
        fgPrimary:          "#381e72",
        primaryContainer:   "#4f378b",
        fgPrimaryContainer: "#eaddff",

        secondary:            "#ccc2dc",
        fgSecondary:          "#332d41",
        secondaryContainer:   "#4a4458",
        fgSecondaryContainer: "#e8def8",

        tertiary:            "#efb8c8",
        fgTertiary:          "#492532",
        tertiaryContainer:   "#633b48",
        fgTertiaryContainer: "#ffd8e4",

        error:            "#f2b8b5",
        fgError:          "#601410",
        errorContainer:   "#8c1d18",
        fgErrorContainer: "#f9dedc",

        surface:                "#141218",
        fgSurface:              "#e6e0e9",
        surfaceVariant:         "#49454f",
        fgSurfaceVariant:       "#cac4d0",
        surfaceContainerLowest: "#0f0d13",
        surfaceContainerLow:    "#1d1b20",
        surfaceContainer:       "#211f26",
        surfaceContainerHigh:   "#27252c",

        outline:        "#938f99",
        outlineVariant: "#49454f",
        scrim:          "#000000",
        shadow:         "#000000",

        success: "#4a9d4a",
        warning: "#ffd4ab",

        panelBg:   "#0f0f13",
        barBg:     "#0a0a0a",
        hair:      "#272727",
        hairHot:   "#3a3a3a",
        inkDim:    "#a8a8a8",
        inkDimmer: "#8c8c8c",
        inkFaint:  "#6f6f6f",
        barAccent: "#e3e3e3",
        live:      "#5dc70a",
        busy:      "#fac028",
        stale:     "#f59e0b",
        hairCatch:        "#8ce3e3e3",
        criticalHalo:     "#59f2b8b5",
        criticalChipFill: "#0ff2b8b5",

        raised:     "#161619",
        raisedSide: "#121215",
        well:       "#1b1b1f",
        wellHot:    "#202025",
        wellOn:     "#222227",
        line:       "#2a2a2e",
        lineOn:     "#6c6c72"
    },
    light: {
        primary:            "#6750a4",
        fgPrimary:          "#ffffff",
        primaryContainer:   "#eaddff",
        fgPrimaryContainer: "#21005d",

        secondary:            "#625b71",
        fgSecondary:          "#ffffff",
        secondaryContainer:   "#e8def8",
        fgSecondaryContainer: "#1d192b",

        tertiary:            "#7d5260",
        fgTertiary:          "#ffffff",
        tertiaryContainer:   "#ffd8e4",
        fgTertiaryContainer: "#31111d",

        error:            "#b3261e",
        fgError:          "#ffffff",
        errorContainer:   "#f9dedc",
        fgErrorContainer: "#410e0b",

        surface:                "#f5f2f7",
        fgSurface:              "#1c1820",
        surfaceVariant:         "#e7e0ec",
        fgSurfaceVariant:       "#49454f",
        surfaceContainerLowest: "#fbf9fc",
        surfaceContainerLow:    "#eee9f0",
        surfaceContainer:       "#e3dee6",
        surfaceContainerHigh:   "#dcd7e1",

        outline:        "#79747e",
        outlineVariant: "#cac4d0",
        scrim:          "#000000",
        shadow:         "#000000",

        success: "#4a9d4a",
        warning: "#965119",

        panelBg:   "#f5f2f7",
        barBg:     "#e4e0e9",
        hair:      "#c5bfcc",
        hairHot:   "#a59fad",
        inkDim:    "#4d4a55",
        inkDimmer: "#615d69",
        inkFaint:  "#7e7888",
        barAccent: "#1c1820",
        live:      "#337808",
        busy:      "#a4770a",
        stale:     "#a85d0a",
        hairCatch:        "#6b1c1820",
        criticalHalo:     "#4db3261e",
        criticalChipFill: "#0fb3261e",

        raised:     "#fbfafc",
        raisedSide: "#f4f3f6",
        well:       "#efeef2",
        wellHot:    "#e9e8ed",
        wellOn:     "#e5e4ea",
        line:       "#d6d5db",
        lineOn:     "#7a7980"
    }
};

function parseHex(hex) {
    if (typeof hex !== "string" || !/^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(hex))
        throw new Error("Palette: expected #rrggbb or #aarrggbb, got " + JSON.stringify(hex));
    var h = hex.slice(1);
    var a = 1;
    if (h.length === 8) {
        a = parseInt(h.slice(0, 2), 16) / 255;
        h = h.slice(2);
    }
    return {
        r: parseInt(h.slice(0, 2), 16),
        g: parseInt(h.slice(2, 4), 16),
        b: parseInt(h.slice(4, 6), 16),
        a: a
    };
}

function toHex2(v) {
    var s = Math.round(Math.max(0, Math.min(255, v))).toString(16);
    return s.length < 2 ? "0" + s : s;
}

function blend(fgHex, bgHex) {
    var f = parseHex(fgHex), b = parseHex(bgHex);
    return "#" + toHex2(f.r * f.a + b.r * (1 - f.a))
               + toHex2(f.g * f.a + b.g * (1 - f.a))
               + toHex2(f.b * f.a + b.b * (1 - f.a));
}

function relLuminance(hex) {
    var c = parseHex(hex);
    function lin(v) {
        var s = v / 255;
        return s <= 0.04045 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
    }
    return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

function contrast(fgHex, bgHex) {
    var l1 = relLuminance(blend(fgHex, bgHex));
    var l2 = relLuminance(bgHex);
    return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
}

if (typeof module !== "undefined")
    module.exports = { palette, relLuminance, contrast, blend };
