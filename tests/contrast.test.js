const test = require("node:test");
const assert = require("node:assert/strict");
const P = require("../common/Palette.js");
const pairs = require("./contrast-pairs.js");

const MIN = { text: 4.5, mark: 3.0 };

const withAlpha = (hex, a) => "#" + Math.round(a * 255).toString(16).padStart(2, "0") + hex.slice(-6);

function token(mode, name, where) {
    const v = P.palette[mode][name];
    if (v === undefined) throw new Error(`unknown token ${name} (${mode}) at ${where}`);
    return v;
}

function resolve(mode, p) {
    let bg = token(mode, p.bg, p.where);
    if (p.bgOver !== undefined) {
        const fill = p.bgAlpha === undefined || p.bgAlpha === 1 ? bg : withAlpha(bg, p.bgAlpha);
        bg = P.blend(fill, token(mode, p.bgOver, p.where));
    } else if (bg.length === 9) {
        throw new Error(`translucent bg ${p.bg} needs bgOver at ${p.where}`);
    }
    let fg = token(mode, p.fg, p.where);
    if (p.fgAlpha !== undefined) fg = withAlpha(P.blend(fg, bg), p.fgAlpha);
    return { fg, bg };
}

function label(p) {
    const mods = [];
    if (p.fgAlpha !== undefined) mods.push(`fg@${p.fgAlpha}`);
    if (p.bgOver !== undefined) mods.push(`${p.bg}@${p.bgAlpha ?? 1} over ${p.bgOver}`);
    return `${p.fg} on ${p.bg}` + (mods.length ? ` [${mods.join(", ")}]` : "");
}

test("pairs are well formed", () => {
    assert.ok(pairs.length > 100, `only ${pairs.length} pairs`);
    for (const p of pairs) {
        assert.ok(p.kind in MIN, `bad kind ${p.kind} at ${p.where}`);
        assert.equal(typeof p.where, "string");
        assert.ok(p.bgAlpha === undefined || p.bgOver !== undefined, `bgAlpha without bgOver at ${p.where}`);
    }
});

for (const mode of ["dark", "light"]) {
    test(`WCAG AA, ${mode}`, () => {
        const failures = [];
        for (const p of pairs) {
            try {
                const { fg, bg } = resolve(mode, p);
                const r = P.contrast(fg, bg);
                if (!(r >= MIN[p.kind]))
                    failures.push(`${label(p)} | ${p.kind} ${r.toFixed(2)} < ${MIN[p.kind]} | ${p.where}`);
            } catch (e) {
                failures.push(`${label(p)} | ${e.message}`);
            }
        }
        assert.equal(failures.length, 0, `${failures.length} failing:\n` + failures.join("\n"));
    });
}
