pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import "../controls"
import qs.common
import qs.services
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P

Column {
    id: root

    property var form
    readonly property var fields: {
        const list = Array.isArray(form?.fields) ? form.fields : [];
        return form?.id && form.id === Opencode.deletionFormID ? list.map(f => Object.assign({}, f, { custom: false })) : list;
    }
    readonly property bool supported: fields.length > 0 && fields.every(f => typeof f?.key === "string"
        && ["string", "integer", "number", "boolean", "multiselect"].includes(f.type))
    property var values: Object.create(null)
    readonly property var answer: collect()
    readonly property var activeKeys: resolve()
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
    property real heightLimit: 320
    readonly property Item currentGroup: current && groups.count ? groups.itemAt(fields.indexOf(current)) : null
    function scrollKey(key: int): bool {
        if (!currentGroup || ![Qt.Key_End,Qt.Key_Home,Qt.Key_PageDown,Qt.Key_PageUp,Qt.Key_Space].includes(key)) return false;
        const up = key === Qt.Key_PageUp || key === Qt.Key_Home;
        const panes = up ? [currentGroup.list,heading] : [heading,currentGroup.list];
        const jump = key === Qt.Key_Home || key === Qt.Key_End;
        for (const pane of panes) {
            const end = pane.contentHeight - pane.height;
            if (end <= 0 || (up ? pane.contentY <= 0 : pane.contentY >= end)) continue;
            const delta = jump ? end : Math.max(16,pane.height - 20);
            pane.contentY = Math.max(0,Math.min(end,pane.contentY + (up ? -delta : delta)));
            if (!jump) return true;
        }
        return false;
    }
    signal reveal(Item item)
    signal accepted()
    signal leave(Item from, int delta)
    property Item editor: null
    property Item holder: null
    property Item reader: null
    property bool reading: false
    property int reads: 0
    property var unsaved: []
    readonly property bool saveFailed: unsaved.some(key => pages.some(f => f.key === key))
    onFormChanged: unsaved = []

    function paths(files: var): var {
        return files.map(f => decodeURIComponent(f.uri.replace(/^file:\/\//, "")));
    }

    function combine(text: string, files: var): string {
        if (!files.length) return text;
        const list = paths(files), head = text.replace(/\s+$/, "");
        const separator = list.some(path => /\s/.test(path)) ? "\n" : " ";
        return (head ? head + "\n" : "") + "inspect:" + separator + list.join(separator);
    }

    function drop(files: var): void {
        Opencode.discardFiles(paths(files.filter(f => f.owned)));
    }

    function release(files: var): void {
        Opencode.releaseFormFiles(paths(files.filter(f => f.owned)));
    }

    function sentPaths(): var {
        let list = [];
        for (let i = 0; i < groups.count; ++i) list = list.concat(groups.itemAt(i)?.sentPaths() ?? []);
        return list;
    }

    function cancelRead(): void {
        ++reads;
        reader = null;
        reading = false;
    }

    function read(group: Item, urls: var): void {
        if (reading || !enabled || !group.attachable) return;
        const serial = ++reads;
        reading = true;
        reader = group;
        if (!Opencode.readFiles(urls, result => {
            if (serial !== root.reads) {
                root.drop(result.files || []);
                return;
            }
            root.reader = null;
            root.reading = false;
            if (result.error) {
                if (result.saveFailed && !root.unsaved.includes(group.spec.key))
                    root.unsaved = root.unsaved.concat(group.spec.key);
                Opencode.toast(result.error);
            } else if (result.files) group.accept(result.files);
            else if (result.paste) group.paste();
        }, true)) {
            cancelRead();
            Opencode.toast("Clipboard is busy. Try again.");
        }
    }

    function attach(urls: var): void {
        if (holder) read(holder, urls);
    }

    function stops(): var {
        const items = [];
        for (let i = 0; i < summaries.count; ++i) items.push(summaries.itemAt(i));
        for (let i = 0; i < groups.count; ++i) {
            const group = groups.itemAt(i);
            if (group?.visible && group.enabled) group.appendStops(items);
        }
        return items;
    }

    function update(key: string, value: var): void {
        if (key in values && JSON.stringify(values[key]) === JSON.stringify(value)) return;
        const next = Object.assign(Object.create(null), values);
        next[key] = value;
        values = next;
        if (unsaved.includes(key)) unsaved = unsaved.filter(k => k !== key);
    }

    function resolve(): var {
        const given = Object.create(null), on = Object.create(null);
        if (!supported) return on;
        for (const field of fields) {
            on[field.key] = (field.when || []).every(rule => {
                const value = given[rule.key];
                if (value === undefined) return false;
                const matches = Array.isArray(value) ? value.includes(rule.value) : value === rule.value;
                return rule.op === "eq" ? matches : !matches;
            });
            if (!on[field.key]) continue;
            const v = values[field.key] ?? field.default;
            if (v === undefined || v === "" || (Array.isArray(v) && !v.length)) continue;
            if (field.type !== "integer" && field.type !== "number") given[field.key] = v;
            else if (String(v).trim()) given[field.key] = Number(v);
        }
        return on;
    }

    function active(field: var): bool {
        return !!activeKeys[field.key];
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
        property bool singleLine: false
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: singleLine ? Text.NoWrap : Text.Wrap
        maximumLineCount: singleLine ? 1 : 10000
        elide: singleLine ? Text.ElideRight : Text.ElideNone
        color: Colors.fgSurface
        visible: text !== ""
    }

    Flickable {
        id: heading
        objectName: "questionHeading"
        x: 16
        width: root.width - 20
        height: root.review ? contentHeight : Math.min(contentHeight,Math.max(32,root.heightLimit - progress.height - 32 - (root.currentGroup?.dockHeight ?? 0)))
        contentHeight: titles.height
        contentWidth: width
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Connections {
            target: root
            function onMoved(): void { heading.contentY = 0; }
            function onFormChanged(): void { heading.contentY = 0; }
        }
        Column {
            id: titles
            width: heading.width - 12
            spacing: 2
            Caption {
                text: !root.form?.title || ["Questions","Question",root.current?.title].includes(root.form.title) ? "" : root.form.title
                role: "caption"
                color: Colors.inkDim
            }
            Caption {
                role: "heading"
                text: root.review ? "Review your answers" : (root.current?.title || root.current?.key || "") + (root.current?.required ? " *" : "")
            }
            Caption {
                text: root.review ? "Nothing is sent until you press Submit. Pick a line to change it." : root.current?.description || ""
                color: Colors.inkDim
            }
        }
        ScrollBar.vertical: ScrollBar {
            visible: size < 1
            minimumSize: 0.08
            width: 8
            padding: 2
            background: null
            contentItem: Rectangle { radius: 2; color: Colors.inkDim }
        }
    }
    Item {
        id: progress
        width: root.width
        height: root.paged ? 20 : 9
        Row {
            id: track
            x: 16
            y: 8
            width: parent.width - 32
            spacing: Math.min(4,width / (2 * (root.pages.length + 1)))
            Repeater {
                model: root.paged ? root.pages.length + 1 : 0
                delegate: Rectangle {
                    required property int index
                    objectName: "progress-" + index
                    width: (track.width - track.spacing * root.pages.length) / (root.pages.length + 1)
                    height: 3
                    radius: 2
                    color: index <= root.page ? Colors.primary : Colors.lineOn
                    opacity: index < root.page ? 0.7 : 1
                }
            }
        }
        Rectangle { width: parent.width; height: 1; anchors.bottom: parent.bottom; color: Colors.hair }
    }
    Repeater {
        id: summaries
        model: root.review ? root.pages : []
        delegate: PanelButton {
            id: summary
            required property var modelData
            required property int index
            width: root.width
            readonly property var value: root.values[modelData.key] ?? modelData.default
            objectName: "edit-" + modelData.key
            targetKey: objectName
            intent: "edit"
            text: "Edit " + (modelData.title || modelData.key)
            Accessible.description: answerLabel.text
            radius: 0
            readonly property bool stacked: width < 420
            height: Math.max(32,10 + Math.max(questionLabel.height,answerLabel.y - 5 + answerLabel.height))
            onActiveFocusChanged: if (activeFocus) root.reveal(summary)
            onTriggered: root.move(index - root.page)
            Rectangle { x: 16; width: parent.width - 32; height: 1; visible: summary.index > 0; color: Colors.hair }
            Caption {
                id: questionLabel
                x: 16
                y: 5
                width: summary.stacked ? editLabel.x - 26 : 150
                role: "caption"
                color: Colors.inkDimmer
                text: summary.modelData.title || summary.modelData.key
            }
            Caption {
                id: editLabel
                x: parent.width - width - 20
                width: implicitWidth
                y: 5
                role: "label"
                color: Colors.primary
                text: "Edit"
            }
            Caption {
                id: answerLabel
                x: summary.stacked ? 16 : 178
                y: summary.stacked ? questionLabel.y + questionLabel.height : 5
                width: editLabel.x - x - 14
                objectName: "review-" + summary.modelData.key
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
            readonly property var preset: many && spec.default && typeof spec.default === "object" ? Array.from(spec.default) : []
            readonly property var extras: spec.custom ? preset.filter(v => !choices.some(o => o.value === v)) : []
            property bool editing: extras.length > 0
            property var picked: preset.filter(v => choices.some(o => o.value === v))
            property var files: []
            readonly property bool attachable: visible && custom.visible && !custom.secret
                && spec.type !== "integer" && spec.type !== "number"
            onAttachableChanged: {
                if (attachable) root.holder = group;
                else {
                    if (root.holder === group) root.holder = null;
                    if (root.reader === group) root.cancelRead();
                }
            }
            Component.onCompleted: if (attachable) root.holder = group
            Component.onDestruction: {
                if (root.holder === group) root.holder = null;
                if (root.reader === group) root.cancelRead();
                root.release(files);
            }
            function sentPaths(): var {
                return root.active(spec) && (!choices.length || editing) ? root.paths(files.filter(f => f.owned)) : [];
            }
            function accept(list: var): void {
                files = files.concat(list);
                custom.apply();
                if (custom.visible && custom.enabled) custom.input.forceActiveFocus();
            }
            function paste(): void {
                if (custom.activeFocus) custom.input.paste();
            }
            function removeFile(index: int): void {
                const gone = files[index];
                files = files.filter((f, i) => i !== index);
                root.release([gone]);
                custom.apply();
                custom.input.forceActiveFocus();
            }
            function appendStops(items: var): void {
                for (let i = 0; i < options.count; ++i) items.push(options.itemAt(i));
                if (own.count) items.push(own.itemAt(0));
                if (custom.visible) {
                    if (strip.count) items.push(strip);
                    items.push(custom);
                }
            }
            width: root.width
            readonly property alias list: viewport
            readonly property real dockHeight: dock.height + (custom.visible ? custom.height : 0)
            visible: root.current?.key === spec.key

            Flickable {
                id: viewport
                width: group.width
                height: Math.min(contentHeight,Math.max(32,root.heightLimit - heading.height - progress.height - group.dockHeight))
                contentHeight: optionRows.height
                contentWidth: width
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                property Item focusedChoice: null
                function refollow(): void {
                    if (focusedChoice?.activeFocus && focusedChoice.visible) follow(focusedChoice);
                }
                onHeightChanged: if (focusedChoice) Qt.callLater(refollow)
                Connections {
                    target: viewport.focusedChoice
                    function onYChanged(): void { Qt.callLater(viewport.refollow); }
                    function onHeightChanged(): void { Qt.callLater(viewport.refollow); }
                }
                function follow(item: Item): void {
                    cancelFlick();
                    if (item.y < contentY || item.height > height) contentY = item.y;
                    else if (item.y + item.height > contentY + height) contentY = item.y + item.height - height;
                    root.reveal(viewport);
                }
                Column {
                    id: optionRows
                    width: viewport.width
                    Repeater {
                        id: options
                        model: group.choices
                        delegate: optionButton
                    }
                }
                ScrollBar.vertical: ScrollBar {
                    visible: size < 1
                    minimumSize: 0.08
                    width: 8
                    padding: 2
                    background: null
                    contentItem: Rectangle { radius: 2; color: Colors.inkDim }
                }
            }

            Item {
                id: dock
                width: group.width
                height: !group.choices.length ? 8 : !own.count ? 0 : 7 + own.itemAt(0).height + (group.editing ? 6 : 0)
                Rectangle { width: parent.width; height: 1; visible: own.count > 0; color: Colors.hair }
                Repeater {
                    id: own
                    model: group.choices.length && group.spec.custom ? [{other:true}] : []
                    delegate: optionButton
                }
            }

            Component {
                id: optionButton
                PanelButton {
                    id: choice
                    required property var modelData
                    required property int index
                    readonly property bool other: !!modelData.other
                    objectName: other ? "other-" + group.spec.key : "option-" + group.spec.key + "-" + modelData.value
                    targetKey: objectName
                    x: other ? 16 : 0
                    y: other ? 7 : 0
                    width: group.width - 2 * x
                    height: other && selected ? Math.max(22,labels.height) : Math.max(32, labels.height + 10)
                    intent: "option"
                    radius: other ? 8 : 0
                    color: other ? selected ? "transparent" : hovered ? Colors.wellHot : Colors.well
                        : selected || down ? Colors.wellOn : hovered ? Colors.well : "transparent"
                    border.width: other && !selected ? 1 : 0
                    border.color: Colors.lineOn
                    text: other ? selected ? "Your own answer" : "Type your own answer…" : modelData.label
                    selected: other ? group.editing : group.many ? group.picked.includes(modelData.value)
                        : !group.editing && group.value === modelData.value
                    Accessible.role: group.many ? Accessible.CheckBox : Accessible.RadioButton
                    Accessible.checkable: true
                    Accessible.checked: selected
                    Accessible.name: detail.text ? text + ": " + detail.text : text
                    Accessible.description: detail.text
                    onActiveFocusChanged: {
                        if (activeFocus && other) root.reveal(choice);
                        else if (activeFocus) {
                            viewport.focusedChoice = choice;
                            viewport.follow(choice);
                        } else if (viewport.focusedChoice === choice) viewport.focusedChoice = null;
                    }
                    onClicked: {
                        forceActiveFocus();
                        if (other) {
                            if (!group.many && group.editing) {
                                custom.input.forceActiveFocus();
                                return;
                            }
                            group.editing = !group.many || !group.editing;
                            custom.apply();
                            if (group.editing) custom.input.forceActiveFocus();
                            return;
                        }
                        const v = modelData.value;
                        if (group.many) {
                            group.picked = selected ? group.picked.filter(item => item !== v) : group.picked.concat(v);
                            custom.apply();
                            return;
                        }
                        group.editing = false;
                        root.update(group.spec.key, v);
                        root.move(1);
                    }
                    Rectangle { visible: !choice.other && choice.index > 0; x: 44; width: parent.width - 60; height: 1; color: Colors.hair }
                    Rectangle { visible: !choice.other && choice.selected; width: 3; height: parent.height; color: Colors.primary }
                    Rectangle {
                        visible: choice.activeFocus
                        anchors.fill: parent
                        anchors.margins: choice.other ? -4 : 2
                        radius: choice.other ? 12 : 6
                        color: "transparent"
                        border.width: 2
                        border.color: Colors.primary
                    }
                    Rectangle {
                        id: mark
                        objectName: "mark"
                        x: choice.other ? choice.selected ? 0 : 10 : 16
                        width: 18
                        height: 18
                        radius: group.many ? 4 : 9
                        anchors.verticalCenter: parent.verticalCenter
                        color: choice.selected && group.many ? Colors.primary : "transparent"
                        border.width: choice.selected ? 2 : 1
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
                            color: Colors.fgPrimary
                        }
                    }
                    Item {
                        id: labels
                        x: mark.x + 28
                        width: parent.width - x - (choice.other ? 10 : 16)
                        readonly property bool stacked: width < 340
                        height: Math.max(label.height,detail.visible ? detail.y + detail.height : 0)
                        anchors.verticalCenter: parent.verticalCenter
                        TextMetrics { id: labelSize; text: choice.text; font: label.font }
                        Caption {
                            id: label
                            singleLine: !choice.other && !labels.stacked
                            width: labels.stacked || !detail.visible ? labels.width : Math.min(Math.ceil(labelSize.advanceWidth) + 2,labels.width * 0.7)
                            role: choice.other && !choice.selected ? "body" : "bodyStrong"
                            text: choice.text
                            color: choice.other && !choice.selected ? Colors.inkDimmer : Colors.fgSurface
                        }
                        Caption {
                            id: detail
                            singleLine: !labels.stacked
                            objectName: "description"
                            x: labels.stacked ? 0 : label.width + 10
                            y: labels.stacked ? label.height : 0
                            width: Math.max(0,labels.width - x)
                            text: choice.modelData.description || ""
                            color: Colors.inkDim
                        }
                    }
                }
            }

            FocusScope {
                id: custom
                objectName: "custom-" + group.spec.key
                readonly property bool secret: !!group.spec.hidden
                readonly property string initial: group.choices.length ? group.extras.join("\n") : String(group.spec.default ?? "")
                readonly property Item input: secret ? masked : area.textArea
                readonly property string text: input.text
                x: 16
                width: parent.width - 32
                height: secret ? masked.height : area.y + area.height
                visible: !group.choices.length || group.editing
                onActiveFocusChanged: {
                    if (activeFocus) {
                        root.editor = custom;
                        Qt.callLater(() => root.reveal(custom));
                    } else if (root.editor === custom) {
                        root.editor = null;
                    }
                }
                Connections {
                    target: custom.input
                    function onCursorRectangleChanged(): void {
                        if (custom.activeFocus) root.reveal(custom);
                    }
                }
                FontMetrics { id: lineSize; font: masked.font }
                Rectangle {
                    anchors.fill: parent
                    visible: !custom.secret
                    color: Colors.well
                    radius: 8
                    border.color: custom.activeFocus ? PanelTheme.primary : Colors.lineOn
                    border.width: custom.activeFocus ? 2 : 1
                }
                PanelAttachments {
                    id: strip
                    objectName: "tags-" + group.spec.key
                    x: 10
                    y: 8
                    width: parent.width - 20
                    model: P.fileTags(group.files).map(tag => tag.label)
                    files: group.files
                    surface: Colors.well
                    tabChain: false
                    onRemoved: index => group.removeFile(index)
                }
                TextField {
                    id: masked
                    width: parent.width
                    visible: custom.secret
                    focus: custom.secret
                    placeholderText: area.placeholderText
                    text: custom.secret ? custom.initial : ""
                    echoMode: TextInput.Password
                    font: Theme.font.fonts.body
                    color: Colors.fgSurface
                    placeholderTextColor: Colors.inkDimmer
                    Accessible.name: group.spec.title || group.spec.key
                    selectionColor: Colors.primary
                    selectedTextColor: Colors.fgPrimary
                    background: Rectangle {
                        color: Colors.well
                        radius: 8
                        border.color: masked.activeFocus ? PanelTheme.primary : Colors.lineOn
                        border.width: masked.activeFocus ? 2 : 1
                    }
                    onTextEdited: custom.apply()
                    onAccepted: root.accepted()
                }
                StyledTextArea {
                    id: area
                    y: strip.height ? strip.y + strip.height : 0
                    width: parent.width
                    height: implicitHeight
                    visible: !custom.secret
                    baseHeight: Math.max(38,masked.implicitHeight)
                    maxHeight: Math.max(baseHeight,Math.min(baseHeight + 5 * lineSize.height,
                        root.heightLimit - progress.height - dock.height - y - 64))
                    submitOnAutoRepeat: false
                    placeholderText: group.spec.placeholder || (group.choices.length ? "Other…" : "Your answer")
                    text: custom.secret ? "" : custom.initial
                    color: "transparent"
                    border.width: 0
                    textArea.focus: !custom.secret
                    textArea.font: masked.font
                    textArea.leftPadding: 10
                    textArea.rightPadding: 10
                    textArea.selectionColor: Colors.primary
                    textArea.selectedTextColor: Colors.fgPrimary
                    textArea.Accessible.name: group.spec.title || group.spec.key
                    handleKey: event => {
                        if (event.matches(StandardKey.Paste)) {
                            if (!group.attachable) return false;
                            if (!event.isAutoRepeat) root.read(group, []);
                            return true;
                        }
                        if (event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab) return false;
                        root.leave(custom, event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier) ? 1 : -1);
                        return true;
                    }
                    onTextChanged: if (textArea.activeFocus) custom.apply()
                    onSubmitted: root.accepted()
                }
                function apply(): void {
                    const picked = group.picked;
                    const answer = group.choices.length && !group.editing ? "" : root.combine(input.text, group.files);
                    const own = group.editing && group.extras.length && answer === initial ? group.extras
                        : answer && !picked.includes(answer) ? [answer] : [];
                    root.update(group.spec.key, group.many ? picked.concat(own) : answer);
                }
            }
        }
    }
}
