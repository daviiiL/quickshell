pragma ComponentBehavior: Bound

import QtQuick
import org.kde.syntaxhighlighting

Instantiator {
    id: root

    required property TextEdit target
    required property string language
    required property bool completed
    required property int blockLength
    required property bool dark

    readonly property int limit: 1200
    readonly property bool eligible: completed && blockLength > 0 && blockLength <= limit
        && target && target.textFormat === TextEdit.PlainText && target.length > 0 && target.length <= limit
        && target.lineCount > 0 && target.lineCount <= 128
    readonly property string syntaxName: eligible ? nameFor(language) : ""
    readonly property string schemeName: {
        const custom = dark ? "Quickshell Code Dark" : "Quickshell Code Light";
        return Repository.theme(custom).name === custom ? custom
            : Repository.defaultTheme(dark ? Repository.DarkTheme : Repository.LightTheme).name;
    }

    function nameFor(tag: string): string {
        const names = {
            python: "Python", python3: "Python", py: "Python", py3: "Python",
            javascript: "JavaScript", js: "JavaScript", mjs: "JavaScript", cjs: "JavaScript",
            typescript: "TypeScript", ts: "TypeScript", mts: "TypeScript", cts: "TypeScript",
            jsx: "JavaScript React (JSX)", javascriptreact: "JavaScript React (JSX)",
            tsx: "TypeScript React (TSX)", typescriptreact: "TypeScript React (TSX)",
            json: "JSON", jsonl: "JSON", yaml: "YAML", yml: "YAML", toml: "TOML",
            sh: "Bash", shell: "Bash", bash: "Bash", zsh: "Zsh", fish: "Fish",
            rust: "Rust", rs: "Rust", go: "Go", golang: "Go", c: "C", h: "C",
            "c++": "C++", cpp: "C++", cc: "C++", cxx: "C++", hpp: "C++",
            qml: "QML", nix: "Nix", html: "HTML", htm: "HTML", xml: "XML", svg: "XML",
            css: "CSS", sql: "SQL", markdown: "Markdown", md: "Markdown", diff: "Diff",
            patch: "Diff", ini: "INI Files", dockerfile: "Dockerfile", docker: "Dockerfile",
            lua: "Lua", kdl: "KDL"
        };
        const name = names[tag.toLowerCase()];
        return typeof name === "string" ? name : "";
    }

    active: syntaxName !== "" && Repository.definitionForName(syntaxName).name === syntaxName
        && Repository.theme(schemeName).name === schemeName
    model: [target]
    delegate: SyntaxHighlighter {
        required property TextEdit modelData
        definition: Repository.definitionForName(root.syntaxName)
        theme: Repository.theme(root.schemeName)
        Component.onCompleted: textEdit = modelData
    }
}
