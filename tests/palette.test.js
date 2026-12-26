const test = require("node:test");
const assert = require("node:assert/strict");
const P = require("../common/Palette.js");

const { dark, light } = P.palette;

test("modes share one token set", () => {
    assert.deepEqual(Object.keys(dark).sort(), Object.keys(light).sort());
    assert.equal(Object.keys(dark).length, 51);
});

test("values are #rrggbb or #aarrggbb", () => {
    for (const mode of [dark, light])
        for (const [k, v] of Object.entries(mode))
            assert.match(v, /^#([0-9a-f]{6}|[0-9a-f]{8})$/, `${k} = ${v}`);
});

test("contrast", () => {
    const near = (a, b, tol) => assert.ok(Math.abs(a - b) <= tol, `${a} vs ${b}`);
    near(P.contrast("#ffffff", "#000000"), 21, 0.01);
    near(P.contrast("#6b6b6b", "#1b1b1f"), 3.22, 0.02);
    near(P.contrast("#8c8c8c", "#1b1b1f"), 5.1, 0.05);
});

test("malformed colors throw", () => {
    assert.throws(() => P.contrast("#fff", "#000"));
    assert.throws(() => P.contrast("ffffff", "#000000"));
    assert.throws(() => P.contrast("#ffffff", "#00000g"));
    assert.throws(() => P.relLuminance("#1234567"));
    assert.throws(() => P.blend(undefined, "#000000"));
    assert.doesNotThrow(() => P.contrast("#80ffffff", "#000000"));
});

test("pinned values", () => {
    assert.equal(dark.panelBg, "#0f0f13");
    assert.equal(light.panelBg, "#f5f2f7");
    assert.equal(dark.inkDim, "#a8a8a8");
    assert.equal(dark.inkDimmer, "#8c8c8c");
    assert.equal(dark.hair, "#272727");
    assert.equal(dark.primary, "#d0bcff");
    assert.equal(light.primary, "#6750a4");
    assert.equal(dark.hairCatch, "#8ce3e3e3");
    assert.equal(dark.criticalHalo, "#59f2b8b5");
    assert.equal(dark.raised, "#161619");
    assert.equal(dark.raisedSide, "#121215");
    assert.equal(dark.well, "#1b1b1f");
    assert.equal(dark.wellHot, "#202025");
    assert.equal(dark.wellOn, "#222227");
    assert.equal(dark.line, "#2a2a2e");
    assert.equal(dark.lineOn, "#6c6c72");
});
