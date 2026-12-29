const { palette } = require("../common/Palette.js");

const styles = {
    fgSurface: ["Normal"],
    primary: ["Keyword", "ControlFlow", "BuiltIn", "Preprocessor", "Import", "Constant"],
    tertiary: ["Function", "Extension", "SpecialChar", "SpecialString", "DataType", "Annotation"],
    secondary: ["Variable", "Attribute", "CommentVar", "RegionMarker", "Information", "Others"],
    inkDim: ["Operator", "Comment", "Documentation"],
    live: ["Char", "String", "VerbatimString"],
    warning: ["DecVal", "BaseN", "Float", "Warning"],
    error: ["Alert", "Error"]
};

function theme(mode) {
    const p = palette[mode];
    const text = token => ({ "text-color": p[token] });
    const onWell = token => ({ ...text(token), "background-color": p.well });
    const doc = {
        Entities: text("primary"), "Dot Graph": text("inkDim"),
        Formulas: text("inkDim"), "Message Sequence Chart": text("inkDim")
    };
    const standard = {};
    for (const [token, kinds] of Object.entries(styles))
        for (const kind of kinds) standard[kind] = text(token);
    return {
        metadata: { name: mode === "dark" ? "Quickshell Code Dark" : "Quickshell Code Light", revision: 1 },
        "editor-colors": { BackgroundColor: p.well, TextSelection: p.hairHot },
        "text-styles": standard,
        "custom-styles": {
            Diff: {
                "Added line": text("live"), "Changed line (new)": text("live"),
                "Removed line": text("error"), "Changed line (old)": text("error")
            },
            Alerts: {
                "Alert Level 1": onWell("error"), "Alert Level 2": onWell("warning"),
                "Alert Level 3": text("primary")
            },
            Markdown: { "Line Break": text("inkDim") },
            YAML: { Alert: onWell("error") },
            Doxygen: doc, DoxygenLua: doc,
            "ISO C++": { Internals: text("inkDim") },
            "SQL (MySQL)": { Name: text("live") },
            CMake: {
                "True Special Arg": text("live"), "False Special Arg": text("error"),
                "Builtin Variable": text("warning"), "Generator Expression Keyword": text("primary"),
                "Generator Expression Sub-Command": text("primary"), "Generator Expression": text("secondary")
            }
        }
    };
}

if (require.main === module) {
    const fs = require("node:fs");
    const path = require("node:path");
    const dir = path.join(process.argv[2], "org.kde.syntax-highlighting", "themes");
    fs.mkdirSync(dir, { recursive: true });
    for (const mode of ["dark", "light"])
        fs.writeFileSync(path.join(dir, `quickshell-code-${mode}.theme`), JSON.stringify(theme(mode), null, 4) + "\n");
}

module.exports = { styles, theme };
