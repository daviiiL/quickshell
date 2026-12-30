pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import "../controls"
import qs.common
import qs.widgets

Column {
    id: root

    property var form
    readonly property var fields: form?.fields || []
    readonly property bool supported: fields.length > 0 && fields.every(f =>
        ["string", "integer", "number", "boolean", "multiselect"].includes(f.type))
    property var values: Object.create(null)
    readonly property var answer: collect()
    readonly property var pages: supported ? fields.filter(f => active(f)) : []
    property int page: 0
    readonly property var current: pages[page]
    readonly property bool paged: pages.length > 1 || (pages.length === 1
        && !(pages[0].type === "boolean" || (pages[0].type === "string" && pages[0].options?.length)))
    readonly property bool review: paged && page >= pages.length
    readonly property bool canAdvance: !!current && collect([current]) !== null
    signal moved()
    function move(delta: int): void {
        if (!paged || !enabled || (delta > 0 && !canAdvance)) return;
        const dest = Math.max(0,Math.min(page + delta,pages.length));
        if (dest === page) return;
        page = dest;
        moved();
    }
    spacing: 8
    signal reveal(Item item)

    function stops(): var {
        const items = [];
        for (let i = 0; i < groups.count; ++i) {
            const group = groups.itemAt(i);
            if (group?.visible && group.enabled) group.appendStops(items);
        }
        return items;
    }

    function update(key: string, value: var): void {
        const next = Object.assign(Object.create(null), values);
        next[key] = value;
        values = next;
    }

    function active(field: var): bool {
        return (field.when || []).every(rule => {
            const value = values[rule.key] ?? fields.find(f => f.key === rule.key)?.default;
            const matches = Array.isArray(value) ? value.includes(rule.value) : value === rule.value;
            return rule.op === "eq" ? matches : !matches;
        });
    }

    function collect(list = fields): var {
        if (!supported) return null;
        const result = Object.create(null);
        for (const f of list) {
            if (!active(f)) continue;
            let v = values[f.key] ?? f.default;
            if (v === undefined || v === "" || (Array.isArray(v) && !v.length)) {
                if (f.required || f.minItems > 0) return null;
                continue;
            }
            if (f.type === "integer" || f.type === "number") {
                if (!String(v).trim()) return null;
                v = Number(v);
                if (!Number.isFinite(v) || (f.type === "integer" && !Number.isInteger(v))
                        || v < f.minimum || v > f.maximum) return null;
            }
            if (v.length < f.minItems || v.length > f.maxItems || v.length < f.minLength || v.length > f.maxLength)
                return null;
            result[f.key] = v;
        }
        return result;
    }

    component Caption: StyledText {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        maximumLineCount: 10000
        elide: Text.ElideNone
        color: Colors.fgSurface
        visible: text !== ""
    }

    Caption { text: root.form?.title === "Questions" ? "" : root.form?.title || "" }
    Caption {
        text: root.review ? "Review answers" : root.paged ? "Question " + (root.page+1) + " of " + root.pages.length : ""
        role: "caption"
        color: PanelTheme.primary
    }
    Repeater {
        model: root.review ? root.pages : []
        delegate: Column {
            id: summary
            required property var modelData
            required property int index
            width: root.width
            readonly property var value: root.values[modelData.key] ?? modelData.default
            Caption { text: (summary.index+1) + ". " + (summary.modelData.title || summary.modelData.key) }
            Caption {
                objectName: "review-" + summary.modelData.key
                color: Colors.inkDim
                text: {
                    const v = summary.value, spec = summary.modelData;
                    if (v === undefined || v === "" || (Array.isArray(v) && !v.length)) return "Not answered";
                    if (spec.hidden) return "••••••";
                    if (spec.type === "boolean") return v ? "Yes" : "No";
                    const values = spec.type === "multiselect" ? Array.from(v) : [v];
                    return values.map(a => spec.options?.find(o => o.value === a)?.label ?? String(a)).join(", ");
                }
            }
        }
    }

    Repeater {
        id: groups
        model: root.supported ? root.fields : []
        delegate: Column {
            id: group
            required property var modelData
            readonly property var spec: modelData
            readonly property bool many: spec.type === "multiselect"
            readonly property var choices: spec.type === "boolean" ? [{label:"Yes",value:true},{label:"No",value:false}] : spec.options || []
            readonly property var value: root.values[spec.key] ?? spec.default ?? (many ? [] : undefined)
            property bool editing: false
            function appendStops(items: var): void {
                for (let i = 0; i < options.count; ++i) items.push(options.itemAt(i));
                if (custom.visible) items.push(custom);
            }
            width: root.width
            spacing: 4
            visible: root.current?.key === spec.key

            Caption { text: (group.spec.title || group.spec.key) + (group.spec.required ? " *" : "") }
            Caption { text: group.spec.description || ""; role: "caption"; color: Colors.inkDim }

            Repeater {
                id: options
                model: group.choices.length && group.spec.custom ? group.choices.concat([{other:true,label:"Type your own answer"}]) : group.choices
                delegate: PanelButton {
                    id: choice
                    required property var modelData
                    required property int index
                    readonly property bool other: !!modelData.other
                    objectName: other ? "other-" + group.spec.key : "option-" + group.spec.key + "-" + modelData.value
                    targetKey: objectName
                    width: group.width
                    height: labels.implicitHeight + 14
                    intent: "option"
                    surface: Colors.well
                    selectedSurface: Qt.alpha(PanelTheme.primary,0.13)
                    text: modelData.label
                    selected: other ? group.editing : group.many ? group.value.includes(modelData.value)
                        : !group.editing && group.value === modelData.value
                    Accessible.role: group.many ? Accessible.CheckBox : Accessible.RadioButton
                    Accessible.checkable: true
                    Accessible.checked: selected
                    onActiveFocusChanged: if (activeFocus) root.reveal(choice)
                    onClicked: {
                        forceActiveFocus();
                        if (other) {
                            group.editing = !group.many || !group.editing;
                            custom.apply();
                            if (group.editing) custom.forceActiveFocus();
                            return;
                        }
                        const v = modelData.value;
                        if (!group.many) group.editing = false;
                        root.update(group.spec.key, !group.many ? v : selected
                            ? group.value.filter(item => item !== v) : group.value.concat(v));
                        if (!group.many) root.move(1);
                    }
                    Rectangle {
                        x: 10
                        width: 16
                        height: 16
                        radius: group.many ? 3 : 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: "transparent"
                        border.color: choice.selected ? PanelTheme.primary : Colors.inkDim
                        Rectangle {
                            anchors.centerIn: parent
                            visible: choice.selected && !group.many
                            width: 8
                            height: 8
                            radius: 4
                            color: PanelTheme.primary
                        }
                        StyledText {
                            anchors.centerIn: parent
                            visible: choice.selected && group.many
                            text: "✓"
                            color: PanelTheme.primary
                        }
                    }
                    Column {
                        id: labels
                        x: 36
                        width: parent.width - 46
                        anchors.verticalCenter: parent.verticalCenter
                        Caption {
                            text: (choice.index + 1) + ".  " + choice.text
                            color: choice.selected ? PanelTheme.primary : Colors.fgSurface
                        }
                        Caption { text: choice.modelData.description || ""; role: "caption"; color: Colors.inkDim }
                    }
                }
            }

            TextField {
                id: custom
                objectName: "custom-" + group.spec.key
                width: parent.width
                visible: !group.choices.length || group.editing
                onActiveFocusChanged: if (activeFocus) Qt.callLater(() => root.reveal(custom))
                placeholderText: group.spec.placeholder || (group.choices.length ? "Other…" : "Your answer")
                echoMode: group.spec.hidden ? TextInput.Password : TextInput.Normal
                text: group.choices.length ? "" : String(group.spec.default ?? "")
                color: Colors.fgSurface
                placeholderTextColor: Colors.inkDimmer
                Accessible.name: group.spec.title || group.spec.key
                selectionColor: Colors.primary
                selectedTextColor: Colors.fgPrimary
                background: Rectangle {
                    color: Colors.well
                    radius: Theme.ui.radius.sm
                    border.color: custom.activeFocus ? PanelTheme.primary : Colors.lineOn
                    border.width: custom.activeFocus ? 3 : 1
                }
                onTextEdited: apply()
                function apply(): void {
                    const options = group.choices.map(o => o.value);
                    const picked = group.many ? group.value.filter(v => options.includes(v)) : [];
                    const answer = group.choices.length && !group.editing ? "" : text;
                    root.update(group.spec.key, group.many ? picked.concat(answer && !picked.includes(answer) ? [answer] : []) : answer);
                }
            }
        }
    }
}
