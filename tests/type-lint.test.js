const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const ROOT = path.join(__dirname, "..");
const DIRS = ["modules", "widgets", "components"];

const RULES = [
    ["raw Text {}", /^\s*Text\s*\{/],
    ["pixelSize", /pixelSize\s*:/],
    ["font.weight", /font\.weight\s*:/],
    ["letterSpacing", /letterSpacing\s*:/],
    ["lineHeight", /lineHeight\s*:/],
    ["iconSize", /iconSize\s*:/],
];

const EXEMPT = new Set([
    "widgets/StyledText.qml",
    "widgets/MaterialSymbol.qml",
    "modules/lockscreen/LockClock.qml",
    "modules/lockscreen/LockDateLine.qml",
]);

const EXCEPTION = /\/\/\s*type-exception:\s*\S/;

function lintLine(file, line) {
    if (EXEMPT.has(file) || EXCEPTION.test(line)) return [];
    return RULES.filter(([, re]) => re.test(line)).map(([name]) => name);
}

function qmlFiles(dir) {
    return fs.readdirSync(dir, { withFileTypes: true, recursive: true })
        .filter(e => e.isFile() && e.name.endsWith(".qml"))
        .map(e => path.relative(ROOT, path.join(e.parentPath, e.name)).split(path.sep).join("/"));
}

test("rules", () => {
    const F = "modules/x/X.qml";
    const hits = [
        ["Text{", "raw Text {}"],
        ["    Text {", "raw Text {}"],
        ["font.pixelSize: 3", "pixelSize"],
        ["    font { pixelSize: 12 }", "pixelSize"],
        ["font.weight: Font.Medium", "font.weight"],
        ["font.letterSpacing: 1.2", "letterSpacing"],
        ["lineHeight: 1.4", "lineHeight"],
        ["iconSize:2", "iconSize"],
        ["font.pixelSize: 3 // type-exception:", "pixelSize"],
    ];
    for (const [line, rule] of hits)
        assert.deepEqual(lintLine(F, line), [rule], line);

    const misses = [
        "wrapMode: Text.Wrap",
        "horizontalAlignment: Text.AlignHCenter",
        "StyledText {",
        "contentItem: Text {",
        "role: \"caption\"",
        "iconRole: \"lg\"",
        "font: Theme.font.fonts.body",
        "font.family: \"JetBrains Mono\"",
        "font.pixelSize: 3 // type-exception: fixture",
    ];
    for (const line of misses)
        assert.deepEqual(lintLine(F, line), [], line);

    assert.deepEqual(lintLine("widgets/StyledText.qml", "font.pixelSize: 3"), []);
    assert.deepEqual(lintLine("modules/lockscreen/LockClock.qml", "font.pixelSize: s"), []);
});

test("no hardcoded type", () => {
    const offenders = [];
    for (const dir of DIRS) {
        const files = qmlFiles(path.join(ROOT, dir));
        assert.ok(files.length > 0, `nothing scanned in ${dir}/`);
        for (const file of files)
            fs.readFileSync(path.join(ROOT, file), "utf8").split("\n").forEach((line, i) => {
                for (const rule of lintLine(file, line))
                    offenders.push(`${file}:${i + 1} [${rule}] ${line.trim()}`);
            });
    }
    assert.deepEqual(offenders, []);
});
