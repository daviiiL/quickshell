const pairs = [];
function add(fg, bg, kind, where, extra) {
    pairs.push(Object.assign({ fg, bg, kind, where }, extra || {}));
}
const T = "text", M = "mark";
const hover = (over, a) => ({ bg: "fgSurface", bgAlpha: a, bgOver: over });
function addOn(fg, bgSpec, kind, where, extra) {
    if (typeof bgSpec === "string") add(fg, bgSpec, kind, where, extra);
    else add(fg, bgSpec.bg, kind, where, Object.assign({ bgAlpha: bgSpec.bgAlpha, bgOver: bgSpec.bgOver }, extra || {}));
}

const CC = "modules/controlcenter/";
{
    const H = CC + "Header.qml";
    add("fgSurface", "raised", T, H + " (title, heading)");
    add("inkDimmer", "well", M, H + " (search icon)");
    add("inkDimmer", "well", T, H + " (search placeholder)");
    add("fgSurface", "well", T, H + " (search text)");
    add("lineOn", "well", M, H + " (search focused outline)");
    add("inkDimmer", "well", T, CC + "atoms/Keycap.qml (\"/\" keycap in the search field)");
    const C = CC + "atoms/CloseButton.qml";
    add("inkDim", "raised", M, C + " (icon)");
    add("fgSurface", "raised", M, C + " (icon, hot)");
}
{
    const S = CC + "Sidebar.qml";
    add("fgSurface", "wellOn", T, S + " (avatar initial)");
    add("fgSurface", "raisedSide", T, S + " (user name)");
    add("inkDimmer", "raisedSide", T, S + " (host · niri, section label, footer)");
    add("inkDimmer", "raisedSide", T, CC + "atoms/Keycap.qml (footer keycaps)");
    const I = CC + "atoms/SidebarItem.qml";
    const idle = "raisedSide", hot = hover("raisedSide", 0.04), act = hover("raisedSide", 0.06);
    addOn("inkDim", idle, T, I + " (name)");
    addOn("fgSurface", hot, T, I + " (name, hot)");
    addOn("fgSurface", act, T, I + " (name, active)");
    for (const bg of [idle, hot, act]) addOn("inkDimmer", bg, T, I + " (meta)");
    add("inkDim", "well", M, I + " (badge icon)");
    add("fgSurface", "wellOn", M, I + " (active badge icon)");
    add("barAccent", "raisedSide", M, I + " (active edge bar)");
}
add("inkDimmer", "raised", T, CC + "atoms/GroupLabel.qml (label on the pane background)");
add("inkDimmer", "raised", M, CC + "atoms/GroupLabel.qml (scanning spinner)");
{
    const Q = CC + "atoms/QuickTile.qml";
    add("inkDim", "well", T, Q + " (label, off)");
    add("inkDim", "well", M, Q + " (icon, off)");
    add("inkDimmer", "well", T, Q + " (sub, off)");
    add("inkDim", "wellHot", T, Q + " (label, hot)");
    add("inkDim", "wellHot", M, Q + " (icon, hot)");
    add("inkDimmer", "wellHot", T, Q + " (sub, hot)");
    add("fgSurface", "wellOn", T, Q + " (label, on)");
    add("fgSurface", "wellOn", M, Q + " (filled icon, on)");
    add("inkDim", "wellOn", T, Q + " (sub, on)");
    add("lineOn", "raised", M, Q + " (on outline against the pane)");
    add("barAccent", "raised", M, Q + " (on edge bar, over the border)");
    add("barAccent", "wellOn", M, Q + " (on edge bar, inner half)");
    add("inkDimmer", "raised", T, Q + " (label/sub, unavailable: transparent fill)");
    add("inkFaint", "raised", M, Q + " (icon, unavailable)");
}
for (const bg of ["well", "wellHot"]) {
    const D = CC + "atoms/DeviceRow.qml";
    add("fgSurface", bg, T, D + " (name), ToggleRow, SliderRow, DevicePicker, NoteRow, WallpaperRow, PowerPane rows");
    add("inkDim", bg, T, D + " (nameColor inkDim: empty/scan rows; trailingText)");
    add("inkDimmer", bg, T, D + " (meta), every row sub/caption");
    add("live", bg, M, D + " (connected dot)");
    add("busy", bg, M, D + " (connecting dot)");
    add("inkDimmer", bg, M, D + " (lock, chevron)");
    add("fgSurface", bg, M, D + " (signal bar, lit)");
    add("inkFaint", bg, M, D + " (signal bar, unlit)");
    add("fgSurface", bg, T, CC + "atoms/GhostButton.qml (text, at rest over the row)");
}
add("fgSurface", "fgSurface", T, CC + "atoms/GhostButton.qml (text, hot: fgSurface@0.04 over well)", { bgAlpha: 0.04, bgOver: "well" });
add("inkDimmer", "well", T, CC + "atoms/GhostButton.qml (unavailable)");
{
    const W = CC + "atoms/WifiPasswordRow.qml";
    add("fgSurface", "raised", T, W + " (password text)");
    add("inkDimmer", "raised", T, W + " (placeholder)");
    add("lineOn", "raised", M, W + " (focused outline)");
    add("warning", "well", T, W + " (failure message)");
}
{
    const B = CC + "atoms/IconBadge.qml";
    add("inkDim", "raised", M, B + " (icon)");
    add("fgSurface", "raised", M, B + " (icon, on)");
    add("inkFaint", "raised", M, B + " (icon, unavailable)");
    add("lineOn", "well", M, B + " (on outline)");
}
{
    const C = CC + "atoms/Chip.qml";
    for (const fg of ["inkDim", "live", "warning", "error"]) add(fg, "well", T, C + " (text; no fill, sits on a well)");
}
{
    const S = CC + "atoms/SettingsSwitch.qml";
    add("inkDimmer", "raised", M, S + " (off knob)");
    add("raised", "barAccent", M, S + " (on knob)");
    add("barAccent", "well", M, S + " (on track against the row)");
    add("inkFaint", "raised", M, S + " (unavailable knob)");
}
{
    const S = CC + "atoms/SliderRow.qml";
    add("barAccent", "line", M, S + " (fill on track)");
    add("barAccent", "well", M, S + " (fill against the row)");
    add("fgSurface", "well", M, S + " (knob, with a well ring)");
    add("inkDim", "well", T, S + " (value)");
    add("inkDimmer", "well", T, S + " (label/value, unavailable)");
    add("inkFaint", "well", M, S + " (fill/knob, unavailable)");
}
{
    const S = CC + "atoms/SegmentedControl.qml";
    add("fgSurface", "wellOn", T, S + " (selected)");
    add("fgSurface", "wellOn", M, S + " (selected icon)");
    add("barAccent", "wellOn", M, S + " (selected underline)");
    add("inkDim", "well", T, S + " (option)");
    add("inkDim", "well", M, S + " (option icon)");
    addOn("fgSurface", hover("well", 0.03), T, S + " (option, hot)");
    add("inkDimmer", "well", T, S + " (unavailable / probing)");
    add("inkFaint", "well", M, S + " (icon, unavailable / probing)");
}
{
    const P = CC + "atoms/DevicePicker.qml";
    add("fgSurface", "well", T, P + " (value)");
    add("inkDim", "well", M, P + " (box icon)");
    add("inkDimmer", "well", M, P + " (expand_more)");
    add("lineOn", "well", M, P + " (box outline, hot/expanded)");
    for (const bg of ["well", "wellHot"]) {
        add("inkDim", bg, T, P + " (option)");
        add("fgSurface", bg, T, P + " (current option)");
        add("barAccent", bg, M, P + " (check)");
    }
    add("inkDimmer", "well", T, P + " (disabled; DurationPicker unavailable)");
    add("inkFaint", "well", M, P + " (disabled icons)");
}
{
    const B = CC + "atoms/BatteryCard.qml";
    add("fgSurface", "well", T, B + " (percentage, display)");
    add("inkDimmer", "well", T, B + " (status)");
    add("inkDim", "well", M, B + " (state icon)");
    add("error", "well", M, B + " (state icon, low)");
    add("barAccent", "line", M, B + " (gauge fill on track)");
    add("error", "line", M, B + " (gauge fill, low)");
}
{
    const A = CC + "atoms/AppearancePreview.qml";
    add("inkDim", "well", T, A + " (label)");
    add("fgSurface", "well", T, A + " (label, selected)");
    add("lineOn", "well", M, A + " (radio ring, selected outline)");
    add("fgSurface", "well", M, A + " (radio dot)");
}
{
    const S = CC + "atoms/SessionStripButton.qml";
    add("inkDim", "well", T, S + " (label)");
    add("inkDim", "well", M, S + " (icon)");
    add("fgSurface", "wellHot", T, S + " (label, hot)");
    add("fgSurface", "wellHot", M, S + " (icon, hot)");
    add("error", "wellHot", T, S + " (danger hot / armed hot)");
    add("error", "wellHot", M, S + " (danger hot icon)");
    add("error", "well", T, S + " (armed \"Confirm\")");
    add("error", "well", M, S + " (armed warning icon)");
}
{
    const A = CC + "panes/AiPane.qml";
    add("fgSurface", "raised", M, A + " (hero badge icon)");
    add("fgSurface", "well", T, A + " (hero name, heading)");
    add("fgSurface", "raised", T, A + " (Field text)");
    add("inkDimmer", "raised", T, A + " (Field placeholder)");
    add("lineOn", "well", M, A + " (Field focused outline)");
    add("inkDim", "well", M, A + " (outlined icon buttons)");
    add("fgSurface", "fgSurface", M, A + " (outlined icon button, hot: fgSurface@0.04 over well)", { bgAlpha: 0.04, bgOver: "well" });
    add("error", "well", T, A + " (key error)");
}
add("inkDimmer", "raised", T, "widgets/StyledText.qml (truncation tooltip: caption on raised)");

for (const bg of ["raised", "raisedSide", "well", "wellHot", "wellOn"]) {
    for (const fg of ["fgSurface", "inkDim", "inkDimmer"]) add(fg, bg, T, "spec §2 (" + bg + ")");
    for (const fg of ["barAccent", "lineOn"]) add(fg, bg, M, "spec §2 (" + bg + ")");
}
add("inkDimmer", "raised", T, "spec §2 (unavailable tile: transparent fill on raised)");
add("inkFaint", "well", M, "spec §2 / Greys (inkFaint icons on wells)");
add("inkFaint", "raised", M, "spec §2 / Greys (inkFaint icons on raised)");

{
    const L = "modules/leftpanel/";
    add("inkDimmer", "raised", T, L + "GeminiChat.qml:35");
    add("fgSurface", "raised", T, L + "StatusLine.qml:78");
    for (const fg of ["live", "warning", "primary", "error", "inkFaint"]) add(fg, "raised", M, L + "StatusLine.qml:14-31 (status dot)");
    add("inkDim", "raised", T, L + "StatusLine.qml:95, :116");
    add("inkDimmer", "raised", T, L + "StatusLine.qml:108 (model name)");
    add("inkDimmer", "raised", T, L + "ChatLog.qml:36 (empty state)");
    for (const bg of ["surfaceContainerHigh", "surfaceContainerLow"]) {
        add("inkDimmer", bg, T, L + "MessageBubble.qml:55");
        add("error", bg, T, L + "MessageBubble.qml:55");
        add("primary", bg, M, L + "MessageBubble.qml:40 (accent stripe)", { fgAlpha: 0.8 });
        add("error", bg, M, L + "MessageBubble.qml:40 (error stripe)", { fgAlpha: 0.8 });
        add("fgSurface", bg, T, L + "MessageBubble.qml:67");
        add("primary", bg, T, L + "MessageBubble.qml:68 (link)");
    }
    const fieldIdle = { bg: "surfaceContainerLow", bgAlpha: 0.4, bgOver: "raisedSide" };
    const fieldFocus = { bg: "surfaceContainer", bgAlpha: 0.4, bgOver: "raisedSide" };
    for (const f of [fieldIdle, fieldFocus]) {
        addOn("fgSurface", f, T, "widgets/StyledTextArea.qml:36 (Composer)");
        addOn("inkDimmer", f, T, "widgets/StyledTextArea.qml:37 (placeholder)");
    }
    add("inkDim", "well", M, L + "Composer.qml:79");
    add("primary", "well", M, L + "Composer.qml:79 (hot)");
    add("inkFaint", "well", M, L + "Composer.qml:79 (disabled send)");
    add("inkDim", "raised", M, L + "NeedsKeyPrompt.qml:22");
    add("fgSurface", "raised", T, L + "NeedsKeyPrompt.qml:30");
    add("inkDimmer", "raised", T, L + "NeedsKeyPrompt.qml:43");
    add("inkDim", "well", T, L + "NeedsKeyPrompt.qml:63");
    add("primary", "primary", T, L + "NeedsKeyPrompt.qml:63 (hot; fill primary@0.14 over raised)", { bgAlpha: 0.14, bgOver: "raised" });
}

{
    const B = "modules/mainbar/";
    add("inkDimmer", "barBg", T, "modules/MainBar.qml:119 (motto)");
    add("inkDim", "barBg", M, "modules/MainBar.qml:187 (caffeine symbol)");
    add("live", "barBg", M, "modules/MainBar.qml:84, " + B + "LiveDot.qml:20");
    for (const f of ["AiButton.qml:33", "ControlCenterButton.qml:38", "BrightnessButton.qml:53", "VolumeButton.qml:53", "BatteryButton.qml:132", "LangButton.qml:68"]) {
        add("inkDim", "barBg", T, B + f);
        add("fgSurface", "surfaceContainerLow", T, B + f + " (hovered)");
    }
    add("fgSurface", "barBg", T, B + "AiButton.qml:33, ControlCenterButton.qml:38 (active: transparent fill)");
    add("inkDim", "surfaceContainer", T, B + "NetworkButton.qml:125");
    add("fgSurface", "surfaceContainerLow", T, B + "NetworkButton.qml:125 (hovered/active)");
    add("inkDimmer", "surfaceContainer", T, B + "NetworkButton.qml:139");
    add("fgSurface", "surfaceContainerLow", T, B + "NetworkButton.qml:139 (hovered)");
    add("busy", "surfaceContainer", M, B + "NetworkButton.qml:21 (scan dot)");
    add("stale", "surfaceContainer", M, B + "NetworkButton.qml:21 (scan dot)");
    add("inkDim", "barBg", M, B + "BatteryButton.qml:58 (capsule outline)");
    add("fgSurface", "surfaceContainerLow", M, B + "BatteryButton.qml:58 (hovered)");
    for (const fg of ["inkDim", "live", "barAccent"]) add(fg, "barBg", M, B + "BatteryButton.qml:72-77 (fill)");
    for (const bg of ["barBg", "surfaceContainerLow"]) {
        add("error", bg, M, B + "BatteryButton.qml:75 (fill, < 5%)");
        add("warning", bg, M, B + "BatteryButton.qml:76 (fill, < 10%)");
    }
    for (const f of ["AiButton.qml:25 (spark)", "ControlCenterButton.qml:30 (tune)", "BrightnessButton.qml:42 (brightness)",
                     "VolumeButton.qml:41 (volume)", "NotificationButton.qml:41 (bell)", "BatteryButton.qml:121 (charging)"]) {
        add("inkDim", "barBg", M, B + f);
        add("fgSurface", "surfaceContainerLow", M, B + f + " (hovered)");
    }
    add("fgSurface", "barBg", M, B + "AiButton.qml:25, ControlCenterButton.qml:30 (icon, active)");
    for (const bg of ["surfaceContainer", "surfaceContainerLow"]) {
        add("inkDim", bg, M, B + "NetworkButton.qml:108 (lit arcs / ethernet, connected)");
        add("fgSurface", bg, M, B + "NetworkButton.qml:108 (lit arcs, hovered)");
        add("inkDimmer", bg, M, B + "NetworkButton.qml:100 (unlit arcs, connected/hovered; whole shape, no link)");
        add("inkDim", bg, M, B + "NetworkButton.qml:100 (whole shape, no link, hovered)");
    }
    add("fgSurface", "barBg", T, B + "ClockView.qml:28, :46");
    add("barAccent", "barBg", T, B + "ClockView.qml:34");
    add("inkDim", "barBg", T, B + "ClockView.qml:60");
    add("barAccent", "barAccent", M, B + "DockItem.qml:58 (focused dot; fill barAccent@0.05 over barBg)", { bgAlpha: 0.05, bgOver: "barBg" });
    add("inkFaint", "barBg", M, B + "DockItem.qml:58");
    add("inkFaint", "surfaceContainerLow", M, B + "DockItem.qml:58 (hovered)");
    add("barBg", "barAccent", T, B + "DockItem.qml:81 (badge text)");
    add("barAccent", "barBg", M, B + "DockItem.qml:72 (badge)");
    add("fgSurface", "surfaceContainerLow", T, B + "LangButton.qml:68 (announcing)");
    add("inkDim", "surfaceContainerLow", T, B + "LangButton.qml:79 (announcing)");
    add("inkDimmer", "surfaceContainerLow", T, B + "LangButton.qml:79 (announcing)");
    add("barBg", "barAccent", T, B + "NotificationButton.qml:70 (hovered badge)");
    add("barBg", "inkDim", T, B + "NotificationButton.qml:70 (badge)");
    add("inkDim", "barBg", M, B + "NotificationButton.qml:60 (badge)");
    add("barAccent", "surfaceContainerLow", M, B + "NotificationButton.qml:60 (hovered badge)");
    const R = B + "ribbon/";
    add("barBg", "barAccent", M, R + "RibbonSliver.qml:59, :74 (focused)");
    add("inkDim", "surfaceContainerHigh", M, R + "RibbonSliver.qml:59 (on)");
    add("inkDim", "surfaceContainer", M, R + "RibbonSliver.qml:59 (hovered)");
    add("inkDim", "barBg", M, R + "RibbonSliver.qml:59");
    add("barAccent", "surfaceContainerHigh", M, R + "RibbonSliver.qml:74 (urgent, on)");
    add("barAccent", "barBg", M, R + "RibbonSliver.qml:74 (urgent)");
    add("fgSurface", "surfaceContainerLow", T, R + "RibbonTip.qml:41");
    add("inkDim", "surfaceContainerLow", T, R + "RibbonTip.qml:46");
    add("barAccent", "barBg", M, R + "WorkspaceTicks.qml:39 (current)");
    add("barAccent", "barBg", M, R + "WorkspaceTicks.qml:39 (hovered)", { fgAlpha: 0.9 });
    add("barAccent", "barBg", M, R + "WorkspaceTicks.qml:39 (occupied)", { fgAlpha: 0.8 });
    add("barAccent", "barBg", M, R + "WorkspaceTicks.qml:39 (empty)", { fgAlpha: 0.5 });
    add("live", "barBg", M, R + "ColumnRibbon.qml:167 (edge dot lit)");
    add("barAccent", "barBg", M, R + "ColumnRibbon.qml:167-168 (edge dot unlit)", { fgAlpha: 0.5 });
    add("barAccent", "barBg", M, R + "ColumnRibbon.qml:88-90 (empty-workspace dashed outline)", { fgAlpha: 0.5 });
    add("barAccent", "barBg", M, R + "ColumnRibbon.qml:198 (floating dot)", { fgAlpha: 0.7 });
}

{
    const C = "modules/cliphist/";
    add("inkDimmer", "raised", T, C + "CliphistContent.qml:75 (FooterLabel, search row)");
    add("inkDimmer", "raisedSide", T, C + "CliphistContent.qml:75 (FooterLabel, footer)");
    add("inkDim", "raised", T, C + "CliphistContent.qml:95 (FooterKbd)");
    add("inkDim", "raisedSide", T, C + "CliphistContent.qml:95 (FooterKbd, footer)");
    add("fgSurface", "raised", M, C + "CliphistContent.qml:123", { fgAlpha: 0.56 });
    add("fgSurface", "raised", T, C + "CliphistContent.qml:134");
    add("inkDimmer", "raised", T, C + "CliphistContent.qml:133 (placeholder)");
    add("inkDimmer", "raised", T, C + "CliphistContent.qml:327");
    add("barAccent", "surfaceContainerLow", M, C + "CliphistRow.qml:53");
    add("fgSurface", "surfaceContainerLow", M, C + "CliphistRow.qml:80 (selected)");
    add("inkDim", "raised", M, C + "CliphistRow.qml:80");
    for (const bg of ["raised", "surfaceContainerLow"]) {
        add("fgSurface", bg, T, C + "CliphistRow.qml:89");
        add("warning", bg, T, C + "CliphistRow.qml:87 (match highlight)");
    }
    add("inkDim", "surfaceContainerLow", T, C + "CliphistRow.qml:99 (selected)");
    add("inkDimmer", "raised", T, C + "CliphistRow.qml:99");
    add("inkDimmer", "raisedSide", T, C + "CliphistDetail.qml:45, :56");
    add("fgSurface", "raisedSide", T, C + "CliphistDetail.qml:81");
    add("warning", "raisedSide", T, C + "CliphistDetail.qml:78 (match highlight)");
    add("inkDim", "raisedSide", T, C + "CliphistDetail.qml:139, :147");
    add("fgSurface", "wellHot", T, C + "CliphistDetail.qml:139, :147 (hot)");
    add("error", "wellHot", T, C + "CliphistDetail.qml:138, :146 (danger hot)");
    add("inkDim", "raisedSide", M, C + "CliphistDetail.qml:140 (chip icon)");
    add("fgSurface", "wellHot", M, C + "CliphistDetail.qml:140 (chip icon, hot)");
    add("error", "wellHot", M, C + "CliphistDetail.qml:140 (danger chip icon, hot)");
}

{
    const K = "modules/keybindhints/";
    add("inkDim", "raised", T, K + "KeybindHintsOverlay.qml:77 (KeyChip)");
    add("fgSurface", "raised", M, K + "KeybindHintsOverlay.qml:218", { fgAlpha: 0.56 });
    add("fgSurface", "raised", T, K + "KeybindHintsOverlay.qml:230");
    add("inkDimmer", "raised", T, K + "KeybindHintsOverlay.qml:229 (placeholder)");
    add("inkDim", "raised", T, K + "KeybindHintsOverlay.qml:259, :343");
    add("inkDimmer", "raised", T, K + "KeybindHintsOverlay.qml:301 (no match)");
    add("inkDimmer", "raised", T, K + "KeybindHintsOverlay.qml:334, :365, :379");
    for (const bg of ["raised", "surfaceContainerLow"]) {
        add("inkDim", bg, T, K + "RowItem.qml:64");
        add("fgSurface", bg, T, K + "RowItem.qml:77");
    }
    add("inkDimmer", "raised", T, K + "SectionRow.qml:34");
    add("inkDim", "raised", T, K + "SectionRow.qml:46");
}

{
    const N = "modules/networkoverlay/";
    for (const bg of ["raised", "surfaceContainerLow"]) {
        add("fgSurface", bg, M, N + "ConnectionCard.qml:34");
        add("fgSurface", bg, T, N + "ConnectionCard.qml:44");
        add("live", bg, M, N + "ConnectionCard.qml:60");
        add("inkDimmer", bg, T, N + "ConnectionCard.qml:65");
        add("inkDim", bg, M, N + "ConnectionCard.qml:78");
        add("fgSurface", bg, M, N + "WifiRow.qml:69", { fgAlpha: 0.78 });
        add("inkDim", bg, M, N + "WifiRow.qml:69 (weak)", { fgAlpha: 0.65 });
        add("barAccent", bg, M, N + "WifiRow.qml:79");
        add("fgSurface", bg, T, N + "WifiRow.qml:102, :117");
        add("inkDim", bg, T, N + "WifiRow.qml:102 (weak), :138");
        add("live", bg, T, N + "WifiRow.qml:118");
        add("inkDimmer", bg, T, N + "WifiRow.qml:118");
        add("inkDimmer", bg, M, N + "WifiRow.qml:130");
    }
    add("inkDimmer", "raised", T, N + "OverlayHeader.qml:22");
    add("inkDim", "raised", T, N + "OverlayHeader.qml:34");
    add("barAccent", "barAccent", M, N + "Switch.qml:28 (on knob; fill barAccent@0.12 over raised)", { bgAlpha: 0.12, bgOver: "raised" });
    add("inkDimmer", "raised", M, N + "Switch.qml:28 (off knob)");
    add("inkDimmer", "raised", T, N + "WifiPasswordEntry.qml:47");
    add("fgSurface", "raised", T, N + "WifiPasswordEntry.qml:69");
    add("inkDimmer", "raised", T, N + "WifiPasswordEntry.qml:82 (placeholder)");
    add("warning", "raised", T, N + "WifiPasswordEntry.qml:107");
    add("inkFaint", "raised", M, N + "WifiPasswordEntry.qml:97 (focused underline)");
    add("fgSurface", "surfaceContainerLow", T, N + "WifiPasswordEntry.qml:134, :177 (hot)");
    add("inkDim", "raised", T, N + "WifiPasswordEntry.qml:134, :178");
    add("inkDimmer", "raised", T, N + "WifiPasswordEntry.qml:178 (connect disabled)");
    add("inkDimmer", "raised", T, N + "WifiSection.qml:35, :111");
    add("barAccent", "raised", M, N + "WifiSection.qml:47 (scanning dot, peak)");
    add("inkDim", "raised", T, N + "WifiSection.qml:59, :76");
    add("inkFaint", "raised", M, N + "WifiSection.qml:70 (off dot)");
    add("inkDimmer", "raised", T, N + "WifiSection.qml:125 (empty list)");
    add("inkFaint", "raised", M, "widgets/StyledScrollBar.qml:44 (thumb, at rest 0.9)", { fgAlpha: 0.9 });
    add("inkFaint", "raised", M, "widgets/StyledScrollBar.qml:43 (thumb hovered)");
    add("inkDim", "raised", M, "widgets/StyledScrollBar.qml:43 (thumb pressed)");
    add("inkFaint", "raised", M, "modules/controlcenter/atoms/PaneScrollBar.qml via widgets/StyledScrollBar.qml:44 (always-on thumb, 0.9)", { fgAlpha: 0.9 });
}

{
    const P = "modules/powerprofileoverlay/";
    add("inkDimmer", "raised", T, P + "OverlayContent.qml:37");
    add("inkDim", "raisedSide", M, P + "OverlayContent.qml:96");
    add("inkDim", "raisedSide", T, P + "OverlayContent.qml:102");
    add("barAccent", "surfaceContainerLow", M, P + "ProfileRow.qml:29, :99, :107 (active)");
    add("inkFaint", "raised", M, P + "ProfileRow.qml:99 (unselected radio ring)");
    add("inkFaint", "surfaceContainerLow", M, P + "ProfileRow.qml:99 (unselected radio ring, hot)");
    add("fgSurface", "well", M, P + "ProfileRow.qml:60 (active/hot badge)");
    add("inkDim", "well", M, P + "ProfileRow.qml:60");
    add("fgSurface", "well", M, P + "ProfileRow.qml:60 (badge well over the active/hot row)");
    for (const bg of ["raised", "surfaceContainerLow"]) {
        add("fgSurface", bg, T, P + "ProfileRow.qml:73");
        add("inkDimmer", bg, T, P + "ProfileRow.qml:83");
    }
}

{
    const N = "modules/notifications/PopupCard.qml";
    for (const bg of ["raised", "well", "wellHot"]) {
        add("inkDimmer", bg, T, N + " (app name, time)");
        add("inkFaint", bg, M, N + " (dismiss ×)");
        add("fgSurface", bg, T, N + " (summary)");
        add("inkDim", bg, T, N + " (summary, low urgency)");
        add("inkDimmer", bg, T, N + " (body: peek, or low urgency)");
    }
    add("fgSurface", "raised", M, N + " (dismiss hot)");
    add("inkDim", "raised", T, N + " (body, active)");
    add("primary", "well", T, N + " (app chip initial)");
    add("error", "criticalChipFill", T, N + " (critical chip; fill over raised)", { bgAlpha: 1, bgOver: "raised" });
    add("inkDim", "well", T, N + " (merge count chip)");
    add("primary", "raised", M, N + " (progress)", { fgAlpha: 0.9 });
    add("error", "raised", M, N + " (critical bar)");
}

{
    const O = "modules/osd/";
    add("barAccent", "line", M, O + "OsdPill.qml:80 (fill on the line track)");
    add("barAccent", "raised", M, O + "OsdPill.qml:80");
    add("warning", "raised", M, O + "OsdPill.qml:95 (overdrive)");
    add("inkDimmer", "line", M, O + "OsdPill.qml:80 (muted fill on the line track)");
    add("inkDimmer", "raised", M, O + "OsdPill.qml:80 (muted fill)");
    add("fgSurface", "raised", M, O + "OsdPill.qml:58 (volume/brightness icon)");
    add("inkDimmer", "raised", M, O + "OsdPill.qml:58 (icon, muted)");
    add("inkDimmer", "raised", T, O + "OsdPill.qml:111 (muted)");
    add("warning", "raised", T, O + "OsdPill.qml:111 (overdrive)");
    add("inkDim", "raised", T, O + "OsdPill.qml:111");
    add("fgSurface", "well", T, O + "LangOsdPill.qml:79 (code tile, well)");
    add("fgSurface", "raised", T, O + "LangOsdPill.qml:93");
    add("inkDimmer", "raised", T, O + "LangOsdPill.qml:104");
}

{
    const R = "modules/rightpanel/";
    add("barAccent", "surfaceContainerHigh", T, R + "Header.qml:38 (avatar, gradient top)");
    add("barAccent", "surfaceContainerLow", T, R + "Header.qml:38 (avatar, gradient bottom)");
    add("fgSurface", "raised", T, R + "Header.qml:47");
    add("inkDimmer", "raised", T, R + "NotificationCenter.qml:27, SectionHead.qml:24");
    add("inkDim", "raised", T, R + "NotificationCenter.qml:33, :53, :80, SectionHead.qml:33");
    add("fgSurface", "raised", T, R + "NotificationCenter.qml:53 (silent)");
    add("fgSurface", "surfaceContainerLow", T, R + "NotificationCenter.qml:53, :80 (hot)");
    add("inkDim", "surfaceContainerLow", T, R + "NotificationCenter.qml:53 (hot)");
    add("inkDimmer", "raised", T, R + "NotificationCenter.qml:109 (empty state)");
    add("barAccent", "raised", M, R + "NotificationGroup.qml:100 (unread bar)");
    add("barAccent", "well", T, R + "NotificationGroup.qml:142 (app initial)");
    for (const bg of ["raised", "surfaceContainerLow"]) {
        add("fgSurface", bg, T, R + "NotificationGroup.qml:159, :189");
        add("inkDim", bg, T, R + "NotificationGroup.qml:176");
        add("inkDimmer", bg, T, R + "NotificationGroup.qml:197");
        add("fgSurface", bg, M, R + "NotificationGroup.qml:206 (open)");
        add("inkDimmer", bg, M, R + "NotificationGroup.qml:206");
        add("barAccent", bg, M, R + "NotificationItem.qml:44", { fgAlpha: 0.55 });
        add("fgSurface", bg, T, R + "NotificationItem.qml:68");
        add("inkDimmer", bg, T, R + "NotificationItem.qml:76, :98");
        add("inkDim", bg, T, R + "NotificationItem.qml:85");
    }
    add("inkFaint", "surfaceContainerLow", M, R + "NotificationItem.qml:104 (dismiss, shown on hover)");
    add("fgSurface", "surfaceContainerLow", M, R + "NotificationItem.qml:104 (dismiss hot)");
    add("fgSurface", "surfaceContainerLow", M, R + "QuickToggles.qml:86, :95 (hot/on)");
    add("inkFaint", "surfaceContainerLow", M, R + "QuickToggles.qml:58 (on indicator line)");
    add("inkDim", "raised", M, R + "QuickToggles.qml:86, :95 (icon, off)");
    add("fgSurface", "surfaceContainerLow", T, R + "QuickToggles.qml:111 (hot/on)");
    add("inkDim", "raised", T, R + "QuickToggles.qml:111");
    add("barAccent", "hair", M, R + "SliderRow.qml:64 (fill on track)");
    add("barAccent", "raised", M, R + "SliderRow.qml:64, :72 (fill, thumb)");
    add("fgSurface", "raised", T, R + "SliderRow.qml:102");
    add("inkDim", "raised", M, R + "SliderRow.qml:37 (brightness/volume icon)");
}

{
    const L = "modules/lockscreen/";
    add("fgSurface", "surfaceContainerLowest", T, L + "LockClock.qml:16, :41, LockDateLine.qml:30");
    add("barAccent", "surfaceContainerLowest", T, L + "LockClock.qml:27");
    add("inkDimmer", "surfaceContainerLowest", T, L + "LockDateLine.qml:22, :39 (· separator), :46");
    add("inkDimmer", "surfaceContainerLowest", T, L + "LockPasswordField.qml:40");
    add("error", "surfaceContainerLowest", T, L + "LockPasswordField.qml:39 (failure)");
    add("barAccent", "surfaceContainerLowest", M, L + "LockPasswordField.qml:19 (accent)");
    add("error", "surfaceContainerLowest", M, L + "LockPasswordField.qml:118, :124 (accent / border flash)");
    add("live", "surfaceContainerLowest", M, L + "LockPasswordField.qml:132 (accent flash)");
    add("fgSurface", "surfaceContainerLow", T, L + "LockPasswordField.qml:65");
    add("fgSurface", "surfaceContainerLow", T, L + "LockPasswordField.qml:51 (read-only)", { bgAlpha: 0.65, bgOver: "surfaceContainerLowest", fgAlpha: 0.65 });
    add("surfaceContainerLowest", "barAccent", T, L + "LockPasswordField.qml:67 (selected text)");
    add("inkDim", "surfaceContainerLowest", T, L + "LockStatusChips.qml:19, :66");
    add("warning", "surfaceContainerLowest", T, L + "LockStatusChips.qml:65");
    add("live", "surfaceContainerLowest", M, L + "LockStatusChips.qml:54");
    add("stale", "surfaceContainerLowest", M, L + "LockStatusChips.qml:55");
}

{
    const W = "modules/wallpaperpicker/";
    add("inkDim", "raisedSide", M, W + "NavButton.qml:30");
    add("fgSurface", "surfaceContainerLow", M, W + "NavButton.qml:30 (hot)");
    add("inkFaint", "raisedSide", M, W + "NavButton.qml:30 (disabled)");
    add("inkDim", "raised", T, W + "PickerContent.qml:132");
    add("inkDimmer", "raised", T, W + "PickerContent.qml:140");
    add("fgSurface", "well", T, W + "PickerHeader.qml:51");
    add("inkDimmer", "raisedSide", T, W + "PickerHeader.qml:61");
    for (const bg of ["well", "wellHot"]) {
        add("inkDim", bg, M, W + "PickerTile.qml:58 (folder)");
        add("inkFaint", bg, M, W + "PickerTile.qml:58 (loading)");
    }
    add("raised", "barAccent", M, W + "PickerTile.qml:78 (selected check)");
    add("barAccent", "well", M, W + "PickerTile.qml:29 (selected 2px frame)");
    add("fgSurface", "raised", T, W + "PickerTile.qml:90");
    add("inkDim", "raised", T, W + "PickerTile.qml:90 (folder)");
    add("inkDimmer", "raised", T, W + "PickerTile.qml:90");
}

{
    const A = "modules/AppLauncherPanel.qml";
    add("inkDim", "raised", T, A + ":65 (FooterKbd)");
    add("fgSurface", "raised", M, A + ":236", { fgAlpha: 0.56 });
    add("fgSurface", "raised", T, A + ":248");
    add("inkDimmer", "raised", T, A + ":247 (placeholder)");
    add("inkDimmer", "raised", T, A + ":389, :426, :448, :463, :478");
    const I = "components/applauncher/AppLauncherItem.qml";
    add("fgSurface", "surfaceContainerLow", M, I + ":44 (selection bar)");
    for (const bg of ["raised", "surfaceContainerLow"]) {
        add("fgSurface", bg, T, I + ":118");
        add("inkDimmer", bg, T, I + ":128");
    }
    add("fgSurface", "surfaceContainerLow", M, I + ":139", { fgAlpha: 0.56 });
    for (const bg of ["raised", "surfaceContainerLow"])
        add("inkDim", bg, T, I + " highlightContent (match highlight)");
}

{
    const A = "modules/controlcenter/panes/AiPane.qml (system prompt StyledTextArea, fill raised)";
    add("fgSurface", "raised", T, A);
    add("inkDimmer", "raised", T, A + " (placeholder)");
    add("lineOn", "raised", M, A + " (focused outline)");
    add("fgSurface", "hairHot", T, A + " (selected text)");
}

add("fgSurface", "hairHot", T, "modules/cliphist/CliphistContent.qml:136, modules/keybindhints/KeybindHintsOverlay.qml:232, modules/AppLauncherPanel.qml:250, modules/networkoverlay/WifiPasswordEntry.qml:71 (selectionColor hairHot)");
add("fgSurface", "surfaceContainer", T, "widgets/StyledTextArea.qml:39, widgets/StyledTextField.qml:35 (selectionColor focusedBgColor)");

if (typeof module !== "undefined") module.exports = pairs;
