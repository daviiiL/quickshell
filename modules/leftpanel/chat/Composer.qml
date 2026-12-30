pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import "../controls"
import "../PanelState.js" as State
import "../PanelActions.js" as Actions
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P

Item {
    id: root

    property var session: null
    property var draft: null
    property bool ready: false
    property bool restoring: false
    property bool shellMode: false
    readonly property string sessionID: session?.sessionID || ""
    property string previousSessionID: ""
    property int pasteEpoch: 0
    onShellModeChanged: ++pasteEpoch
    onSessionKeyChanged: {
        ++pasteEpoch;
        shellMode = false;
    }
    onSessionIDChanged: {
        if (previousSessionID || !sessionID) {
            ++pasteEpoch;
            shellMode = false;
        }
        previousSessionID = sessionID;
    }
    readonly property bool saveDraft: ready && !!draft && !restoring

    function restoreDraft(): void {
        ++pasteEpoch;
        shellMode = false;
        if (!ready || !draft || restoring) return;
        restoring = true;
        field.text = draft.text;
        input.cursorPosition = draft.cursor;
        mentions = JSON.parse(draft.mentions);
        files = JSON.parse(draft.files);
        restoring = false;
    }

    onDraftChanged: restoreDraft()
    onFilesChanged: if (saveDraft) draft.files = JSON.stringify(files)
    onMentionsChanged: if (saveDraft) draft.mentions = JSON.stringify(mentions)

    Connections {
        target: root.draft
        function onReloaded(): void { root.restoreDraft(); }
    }
    Connections {
        target: root.input
        function onCursorPositionChanged(): void {
            if (root.saveDraft) root.draft.cursor = root.input.cursorPosition;
        }
    }
    property Item card: null
    property real fieldLimit: 120
    readonly property Item input: field.textArea
    readonly property int sessionKey: session ? session.key : 0
    property bool allowSuggestions: true
    property var mentions: []
    property var files: []
    property bool reading: false
    readonly property var tags: P.fileTags(files).map(tag => tag.label)

    function addFiles(items: var): void {
        files = files.concat(items);
        focusField();
        Qt.callLater(() => strip.positionViewAtEnd());
    }

    function removeFile(index: int): void {
        files = files.filter((f, i) => i !== index);
        focusField();
    }

    function readFiles(urls: var): void {
        if (reading || !canSend || !allowSuggestions) return;
        const epoch = pasteEpoch;
        reading = true;
        if (!Opencode.readFiles(urls, result => {
            reading = false;
            if (result.error) Opencode.toast(result.error);
            else if (result.files) addFiles(result.files);
            else if (result.paste && epoch === pasteEpoch && input.activeFocus && allowSuggestions) input.paste();
        })) {
            reading = false;
            Opencode.toast("Clipboard is busy. Try again.");
        }
    }
    property string previousText: ""
    property var catalog: []
    property var request: null
    property bool dismissed: false
    readonly property string directory: session?.directory || ""
    readonly property string token: {
        if (shellMode || !visible || !enabled || !allowSuggestions || !canSend || !input?.activeFocus
                || input.selectionStart !== input.selectionEnd) return "";
        const text = field.text;
        if (/^\/(?:rename|btw)\s/i.test(text)) return "";
        if (input.cursorPosition === text.length && /^\/(?:[a-z]*|(?:models|effort) [^\n]*)$/i.test(text))
            return text;
        return /(?:^|\s)(@[^\s@]*)$/.exec(text.slice(0,input.cursorPosition))?.[1] || "";
    }
    readonly property string mode: token.startsWith("@") ? "skill" : token.includes(" ")
        ? token.slice(1,token.indexOf(" ")).toLowerCase() : "command"
    readonly property string query: token.slice(Math.max(1, token.indexOf(" ") + 1)).toLowerCase()
    readonly property var commands: [
        {id:"clear",name:"Close tab and start a new chat here"},
        {id:"branch",name:"Fork the full conversation"},
        {id:"btw",name:"Ask a side question"},
        {id:"compact",name:"Compact conversation"},
        {id:"delete",name:"Request session deletion"},
        {id:"effort",name:"Choose effort"},
        {id:"models",name:"Choose model"},
        {id:"rename",name:"Rename session"}
    ]
    readonly property var modelRef: P.parseModelRef(session?.model)
    readonly property var variants: State.modelIndex(Opencode.models)[State.modelKey(modelRef)]?.variants ?? []
    readonly property var matches: {
        if (!token || dismissed) return [];
        if (mode === "command") return commands.filter(c => c.id.startsWith(query));
        if (mode === "effort") return ["default"].concat(variants).filter(v => v.toLowerCase().includes(query)).map(id => ({id,name:id}));
        if (mode === "models") {
            const rows = [];
            for (const group of Opencode.models)
                for (const m of group.models)
                    if ((m.name + " " + m.ref + " " + group.name).toLowerCase().includes(query))
                        rows.push({id:m.ref,name:m.name,note:group.name});
            return rows;
        }
        return catalog.filter(s => s.id.toLowerCase().includes(query) || s.name.toLowerCase().includes(query));
    }
    z: popup.visible ? 1 : 0
    onTokenChanged: {
        dismissed = false;
        if (token.startsWith("@")) fetchSkills();
    }
    onDirectoryChanged: {
        ++pasteEpoch;
        shellMode = false;
        resetSkills();
    }
    onCanSendChanged: if (!canSend) resetSkills()
    onVisibleChanged: if (!visible) resetSkills()

    function resetSkills(): void {
        const pending = request;
        request = null;
        if (pending?.cancel) pending.cancel();
        catalog = [];
        if (visible && canSend && token) Qt.callLater(fetchSkills);
    }

    function fetchSkills(): void {
        if (!token.startsWith("@") || request || catalog.length) return;
        const job = {};
        request = job;
        job.cancel = Opencode.loadSkills(directory, rows => {
            if (request !== job) return;
            request = null;
            catalog = rows;
        });
    }

    function command(action: string, id: string): void {
        if (!canSend || !allowSuggestions || reading) return;
        if (["branch","btw","delete"].includes(action)) {
            if (sessionKey !== Opencode.activeSession?.key || sessionID !== Opencode.activeSession?.sessionID) return;
            if (files.length || attachments().length) {
                Opencode.toast("Remove attachments before using /" + action);
                return;
            }
            if (action === "btw" && !id) {
                if (!sessionID) {
                    Opencode.toast("Send a message before asking a side question");
                    return;
                }
                field.text = "/btw ";
                input.cursorPosition = field.text.length;
                focusField();
                return;
            }
            const accepted = action === "branch" ? Opencode.branchSession()
                : action === "delete" ? Opencode.requestDeletion() : Opencode.askAside(id);
            if (accepted) field.text = "";
            return;
        }
        if (action === "clear" && session.sessionID && Opencode._syncing) {
            Opencode.toast("Sessions are still loading. Try /clear again in a moment.");
            return;
        }
        if (action === "rename") {
            if (!session.sessionID) {
                Opencode.toast("Send a message before renaming this session");
                return;
            }
            const prefix = "/rename ";
            field.text = prefix + (session.title || "");
            focusField();
            input.select(prefix.length,field.text.length);
            return;
        }
        if (action === "compact" && !Opencode.canCompact) {
            Opencode.toast("Compact is unavailable for this session right now");
            return;
        }
        const isEffort = action === "effort";
        if (action === "models" || isEffort) {
            if (!Actions.canPickModel(Opencode.online,session) || (isEffort ? !variants.length : !Opencode.models.length)) {
                Opencode.toast(isEffort ? "No effort levels available" : "No models available");
                return;
            }
            if (!id) {
                field.text = "/" + action + " ";
                input.cursorPosition = field.text.length;
                focusField();
                return;
            }
        }
        if (action === "clear" && !Opencode.clearSession()) return;
        field.text = "";
        if (action === "compact") Opencode.compact();
        else if (action === "models") Opencode.setModel(State.selection(State.modelIndex(Opencode.models),id,modelRef?.variant));
        else if (isEffort) Opencode.setEffort(id);
        focusField();
    }

    function choose(id: string): void {
        const end = input.cursorPosition, start = end - token.length;
        if (!token) return;
        if (mode !== "skill") {
            if (mode === "command") command(id,"");
            else command(mode,id);
            return;
        }
        input.remove(start,end);
        input.insert(start,"@" + id + " ");
        const mentionEnd = start + id.length + 1;
        mentions = mentions.concat({id, start, end:mentionEnd});
        input.cursorPosition = mentionEnd + 1;
        focusField();
    }

    function trackEdits(text: string): void {
        const old = previousText;
        previousText = text;
        if (!mentions.length || old === text) return;
        let start = 0, end = old.length;
        const delta = text.length - end;
        while (start < end && old[start] === text[start]) ++start;
        while (end > start && end + delta > start && old[end-1] === text[end+delta-1]) --end;
        mentions = mentions.filter(m => m.end <= start || m.start >= end).map(m =>
            m.end <= start ? m : {id:m.id,start:m.start + delta,end:m.end + delta});
    }

    function attachments(): var {
        const text = field.text, offset = text.search(/\S/);
        return mentions.filter(m => text.slice(m.start,m.end) === "@" + m.id
            && (!m.start || /\s/.test(text[m.start-1])) && (m.end === text.length || /\s/.test(text[m.end])))
            .map(m => ({id:m.id,mention:{start:m.start-offset,end:m.end-offset,text:"@" + m.id}}));
    }

    function enterShell(event: var): bool {
        if (!shellMode && !reading && !event.isAutoRepeat && event.text === "!"
                && !(event.modifiers & ~Qt.ShiftModifier) && !input.length && !input.inputMethodComposing) {
            shellMode = true;
            return true;
        }
        return false;
    }

    function inputKey(event: var): bool {
        const mods = event.modifiers & ~Qt.KeypadModifier;
        if (enterShell(event)) return true;
        if (shellMode && ((!mods && (event.key === Qt.Key_Escape || (!input.length && event.key === Qt.Key_Backspace)))
                || (!input.length && event.key === Qt.Key_C && mods === Qt.ControlModifier))) {
            shellMode = false;
            return true;
        }
        if (event.key === Qt.Key_C && mods === Qt.ControlModifier) {
            if (!event.isAutoRepeat)
                input.clear();
            return true;
        }
        if (event.key === Qt.Key_C && mods === (Qt.ControlModifier | Qt.ShiftModifier)) {
            input.copy();
            return true;
        }
        if ((event.key === Qt.Key_Home || event.key === Qt.Key_End) && !(mods & (Qt.AltModifier | Qt.MetaModifier))) {
            const end = event.key === Qt.Key_End ? input.length : 0;
            if (mods & Qt.ShiftModifier) input.moveCursorSelection(end);
            else input.cursorPosition = end;
            return true;
        }
        if (!card && !popup.visible && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
            const forward = event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier);
            input.nextItemInFocusChain(forward).forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason);
            return true;
        }
        if (event.matches(StandardKey.Paste)) {
            if (!event.isAutoRepeat) readFiles([]);
            return true;
        }
        if (!popup.visible || event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.ShiftModifier | Qt.MetaModifier)) return false;
        switch (event.key) {
        case Qt.Key_Escape: dismissed = true; break;
        case Qt.Key_Up: list.decrementCurrentIndex(); break;
        case Qt.Key_Down: list.incrementCurrentIndex(); break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Tab:
            if (!event.isAutoRepeat && matches[list.currentIndex]) choose(matches[list.currentIndex].id);
            break;
        default: return false;
        }
        return true;
    }

    Component.onCompleted: {
        field.textArea.KeyNavigation.priority = KeyNavigation.BeforeItem;
        field.textArea.KeyNavigation.tab = Qt.binding(() => root.card);
        ready = true;
        restoreDraft();
    }

    readonly property bool canSend: Opencode.connection === "online" && !!session
    readonly property string action: shellMode || files.length ? "send" : State.composer(P.isBusy(session?.status), Opencode.waitingCount, field.text)

    signal aboutToSend()
    signal shellSent()
    signal sent(Item source, string text)

    implicitHeight: content.implicitHeight + 14 + Theme.ui.mainBarHairWidth + strip.height

    function focusField(): void {
        field.textArea.forceActiveFocus();
    }

    function type(text: string, event = null): void {
        if (!root.canSend)
            return;
        if (!event || !enterShell(event))
            field.textArea.insert(field.textArea.cursorPosition, text);
        root.focusField();
    }

    function insertEdit(text: string): void {
        shellMode = false;
        const insert = P.editInsertion(field.text, text);
        field.textArea.insert(0, insert.text);
        field.textArea.cursorPosition = insert.cursor;
        root.focusField();
    }

    function submit(): void {
        if (!root.canSend || reading)
            return;
        let txt = field.text.trim();
        if (shellMode) {
            if (txt && Opencode.sendShell(sessionKey, sessionID, field.text)) {
                shellMode = false;
                field.text = "";
                shellSent();
            }
            return;
        }
        if (txt.length === 0 && !files.length)
            return;
        if (/^\/btw\s/i.test(txt)) {
            command("btw",txt.slice(4).trim());
            return;
        }
        if (/^\/rename\s/i.test(txt)) {
            if (Opencode.renameSession(txt.slice(8))) field.text = "";
            return;
        }
        const lower = txt.toLowerCase();
        const local = commands.find(c => "/" + c.id === lower);
        if (local) {
            command(local.id,"");
            return;
        }
        const payload = files.map((f, i) => {
            if (txt) txt += " ";
            const start = txt.length;
            txt += tags[i];
            return {uri:f.uri, name:f.name, mention:{start, end:txt.length, text:tags[i]}};
        });
        root.aboutToSend();
        if (Opencode.send(txt, attachments(), payload) === false)
            return;
        root.sent(field, field.text.trim() || tags.join(" "));
        files = [];
        field.text = "";
    }

    Rectangle {
        id: popup
        visible: root.matches.length > 0 && height > 10
        anchors.bottom: parent.top
        x: content.x
        width: content.width
        height: Math.max(0, Math.min(root.y, 10 + Math.min(6, list.count) * PanelTheme.sheetRow.height))
        radius: Theme.ui.radius.md
        color: Colors.raised
        border.color: Colors.hair

        PanelReveal { target: popup }

        ListView {
            id: list
            objectName: "skillList"
            anchors.fill: parent
            anchors.margins: 5
            clip: true
            model: root.matches
            keyNavigationWraps: true
            onModelChanged: currentIndex = 0
            delegate: PanelRow {
                required property var modelData
                required property int index
                width: list.width
                intent: root.mode
                targetKey: modelData.id
                text: root.mode === "skill" ? "@" + modelData.id : root.mode === "command" ? "/" + modelData.id : modelData.name
                note: root.mode === "command" ? modelData.name : modelData.note || ""
                selected: index === list.currentIndex
                onClicked: root.choose(modelData.id)
            }
        }
    }

    Rectangle {
        anchors.top: parent.top
        width: parent.width
        height: Theme.ui.mainBarHairWidth
        color: Colors.hair
    }

    PanelAttachments {
        id: strip
        x: content.x
        width: content.width
        anchors.bottom: content.top
        model: root.tags
        files: root.files
        onRemoved: index => root.removeFile(index)
    }

    RowLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 13
        anchors.rightMargin: 13
        anchors.bottomMargin: 3
        spacing: 10

        StyledText {
            typeScale: PanelTheme.composerFont
            visible: root.shellMode
            text: "Shell"
            role: "caption"
            color: PanelTheme.alert
            Layout.alignment: Qt.AlignBottom
            Layout.bottomMargin: (field.baseHeight - implicitHeight) / 2
        }

        StyledTextArea {
            id: field
            objectName: "composerField"
            border.color: root.shellMode ? PanelTheme.alert : root.input.activeFocus ? Qt.darker(PanelTheme.primary, 1 / 0.6) : Colors.lineOn
            border.width: root.input.activeFocus ? 3 : 1
            textArea.selectionColor: Colors.primary
            textArea.font: PanelTheme.composerFont.fonts.body
            textArea.selectedTextColor: Colors.fgPrimary
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignBottom
            enabled: root.canSend
            submitOnAutoRepeat: false
            handleKey: root.inputKey
            onTextChanged: {
                if (root.saveDraft) root.draft.text = text;
                root.trackEdits(text);
            }
            maxHeight: root.fieldLimit
            placeholderText: root.reading ? "Reading attachment…" : root.shellMode ? "Command…" : "Message…"
            onSubmitted: root.submit()
        }

        PanelIconButton {
            intent: root.action
            layoutPreset: PanelTheme.Composer
            targetKey: JSON.stringify([root.sessionKey, root.sessionID, root.shellMode])
            enabled: root.canSend
            Layout.alignment: Qt.AlignBottom
            onTriggered: action => action === "stop" ? Opencode.stop() : root.submit()
        }
    }

    PanelFileDrop {
        anchors.fill: parent
        enabled: root.canSend && root.allowSuggestions && !root.reading
        onFiles: urls => root.readFiles(urls)
    }
}
