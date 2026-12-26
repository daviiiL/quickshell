const test = require("node:test");
const assert = require("node:assert/strict");
const TS = require("../common/TypeScale.js");

const m = (role, rem) => TS.metrics(role, rem);
const REMS = [12, 13, 14, 15, 16, 17, 18, 19];

test("constants", () => {
    assert.equal(TS.REM_BASE, 14);
    assert.equal(TS.MIN_PX, 11);
    assert.equal(TS.CAPS_TRACK_PX, 0.7);
    assert.deepEqual(TS.ICON_ROLES, { sm: 16, md: 18, lg: 21, xl: 27, xxl: 37 });
});

test("remFor", () => {
    assert.equal(TS.remFor(0), 14);
    assert.equal(TS.remFor(-2), 12);
    assert.equal(TS.remFor(5), 19);
});

test("roles", () => {
    assert.deepEqual(TS.ROLES, {
        caption:    { px: 12, lh: 16, weight: 400, trackEm: 0,      color: "inkDimmer" },
        label:      { px: 12, lh: 16, weight: 500, trackEm: 0,      color: "inkDimmer" },
        body:       { px: 14, lh: 20, weight: 400, trackEm: -0.006, color: "fgSurface" },
        bodyStrong: { px: 14, lh: 20, weight: 500, trackEm: -0.006, color: "fgSurface" },
        heading:    { px: 16, lh: 22, weight: 500, trackEm: -0.011, color: "fgSurface" },
        title:      { px: 20, lh: 26, weight: 500, trackEm: -0.017, color: "fgSurface" },
        display:    { px: 32, lh: 36, weight: 500, trackEm: -0.021, color: "fgSurface" },
    });
});

test("metrics at base rem", () => {
    for (const [role, r] of Object.entries(TS.ROLES)) {
        const got = m(role, 14);
        assert.equal(got.px, r.px, role);
        assert.equal(got.lineHeight, r.lh, role);
        assert.equal(got.weight, r.weight, role);
        assert.equal(got.color, r.color, role);
    }
});

test("scaling", () => {
    assert.equal(m("caption", 12).px, 11);
    assert.equal(m("label", 12).px, 11);
    assert.equal(m("body", 19).px, 19);
    assert.equal(m("display", 19).px, 43);
});

test("letterSpacing", () => {
    assert.equal(m("display", 14).letterSpacing, -0.67);
    assert.equal(m("caption", 14).letterSpacing, 0);
    assert.equal(m("body", 14).letterSpacing, -0.08);
});

test("iconPx", () => {
    assert.equal(TS.iconPx("sm", 14), 16);
    assert.equal(TS.iconPx("xl", 14), 27);
    assert.equal(TS.iconPx("xxl", 19), 50);
});

test("unknown roles throw", () => {
    assert.throws(() => TS.metrics("nope", 14));
    assert.throws(() => TS.iconPx("nope", 14));
});

test("sizes stay ordered", () => {
    for (const rem of REMS) {
        const px = r => m(r, rem).px;
        assert.ok(px("caption") <= px("body"), `rem ${rem}`);
        assert.ok(px("body") < px("heading"), `rem ${rem}`);
        assert.ok(px("heading") < px("title"), `rem ${rem}`);
        assert.ok(px("title") < px("display"), `rem ${rem}`);
    }
});

test("only caption and label hit the floor", () => {
    let hit = false;
    for (const rem of REMS)
        for (const [role, r] of Object.entries(TS.ROLES))
            if (Math.round(r.px * rem / TS.REM_BASE) < TS.MIN_PX) {
                hit = true;
                assert.ok(role === "caption" || role === "label", `${role} @ rem ${rem}`);
            }
    assert.ok(hit);
});
