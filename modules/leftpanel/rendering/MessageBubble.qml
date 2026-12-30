pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import "../controls"
import "../PanelActions.js" as Actions
import qs.common
import qs.services
import qs.widgets
import "../../../common/Markdown.js" as Markdown

Item {
    id: root

    property string role: "assistant"
    property string text: ""
    property var fileTags: []
    property string author: ""
    property string deliveryStatus: ""
    property bool streaming: false
    property string appendGeneration: ""
    property bool outlined: false
    readonly property Item frame: bubble
    readonly property bool mine: role === "user"
    readonly property bool isError: role === "error"
    readonly property bool expanded: !mine && !isError && !streaming && (view ? view.width : width) > PanelTheme.compactWidth
    readonly property real proseWidth: expanded ? Math.min(limit, PanelTheme.proseWidth) : limit
    readonly property real proseOffset: expanded ? PanelTheme.readingInset(limit) : 0

    readonly property int padX: mine ? 12 : 0
    readonly property int padY: mine ? 9 : 0
    readonly property real maxWidth: mine ? Math.min(Math.floor(width * 0.9), PanelTheme.proseWidth) : width
    property int limit: 1
    Binding on limit {
        when: column.visible
        restoreMode: Binding.RestoreNone
        value: Math.max(1, root.maxWidth - 2 * root.padX)
    }
    readonly property real naturalWidth: Math.ceil(Math.max(who.implicitWidth, fileTags.length * 90,
        single ? single.naturalWidth : text ? limit : 0))
    readonly property int pending: visible && (schedule.running || reveal.running || dirty) ? 1 : 0
    readonly property int measureLimit: 240
    readonly property int streamLimit: 4096
    readonly property int sliceMs: 8
    readonly property int throttleMs: 40
    readonly property var view: parent ? parent.ListView.view : null
    readonly property string owner: JSON.stringify([view ? view.sessionKey : 0, parent ? parent.mid : "", role])
    readonly property real viewport: view ? view.contentY - parent.y - y - column.y : 0
    readonly property real extent: view ? view.height : height
    readonly property int buffer: 360
    property Item single: null
    property Item last: null
    property var planState: null
    property var records: []
    property var rendered: []
    property string displaying: ""
    property bool layingOut: false
    property bool ready: false
    property bool dirty: false
    property bool live: false
    property string shown: ""

    signal typed(var event)

    function request(): void {
        if (!ready) return;
        dirty = true;
        if (!visible)
            displaying = "";
        else if (!streaming || !schedule.running)
            Qt.callLater(refresh);
    }

    function refresh(): void {
        if (!dirty || !visible) return;
        dirty = false;
        const raw = root.text;
        if (!appendGeneration && live && streaming && displaying === owner && raw === shown) return;
        const prior = planState;
        const continued = prior?.live && prior.owner === owner && prior.generation === appendGeneration
            && raw.length >= prior.offset && (appendGeneration || raw.startsWith(prior.raw));
        let blocks;
        if (streaming) {
            if (!continued)
                planState = { live: true, owner, generation: appendGeneration, offset: 0, parts: [], kind: "literal", start: 0 };
            planState.raw = raw;
            planState.parts[0] = raw.length <= streamLimit ? {kind: "stream", start: 0, text: raw, open: true}
                : Markdown.rangePart(planState, raw.length, true);
            planState.offset = raw.length;
            blocks = planState.parts;
        } else {
            planState = Markdown.plan(raw, { plain: mine || isError || role === "shell", owner, appendGeneration });
            blocks = Markdown.documents(planState);
        }
        if (continued && blocks.length === 1 && blocks[0].start === 0 && records[0].block.kind === blocks[0].kind) {
            records[0].block = blocks[0];
        } else {
            const reader = continued ? readingPosition() : null;
            for (const r of records) discard(r);
            records = blocks.map(block => ({ block, item: null, height: 0 }));
            if (reader) {
                const target = records.filter(r => r.block.start <= reader.at).pop() || records[0];
                if (target) target.reader = reader;
            } else if (prior?.live && prior.owner === owner && !streaming && view?.follow !== false && records.length) {
                records[records.length - 1].followEnd = true;
            }
        }
        displaying = owner;
        shown = raw;
        live = streaming;
        if (streaming && visible) schedule.restart();
        else schedule.stop();
        fill();
    }

    function sourceOffset(from: int, length: int): int {
        const raw = shown;
        let at = from;
        for (let i = 0; i < length; ++i) {
            if (raw[at] === "\r" && raw[at + 1] === "\n") ++at;
            ++at;
        }
        return at;
    }

    function readingPosition(): var {
        const row = records[0].item;
        if (!row) return null;
        const edit = row.editor, paged = row.factory === codeBlock;
        const a = edit.selectionStart, b = edit.selectionEnd;
        if (a === b && (paged ? row.followed : view?.follow !== false)) return null;
        const y = paged ? row.savePosition().y + Math.max(0, viewport - row.headHeight) : Math.max(0, viewport);
        const pos = a !== b ? a : edit.positionAt(0, y + 1);
        const at = sourceOffset(paged ? Markdown.edge(shown, row.offset) : 0, pos);
        const line = edit.positionToRectangle(pos);
        const screenY = view && viewport < row.height && viewport + extent > 0
            ? Math.max(0, Math.min(extent - line.height, edit.mapToItem(view, 0, line.y).y)) : null;
        return {at, end: sourceOffset(at, b - a), screenY, text: edit.getText(a, b),
            backwards: edit.cursorPosition === a, focus: edit.activeFocus};
    }

    function restoreReader(row: Item, reader: var): void {
        const b = row.block;
        let start = b.start;
        if (b.kind === "code") {
            const end = /[\r\n]/g;
            end.lastIndex = start;
            const match = end.exec(shown);
            if (!match) return;
            start = Markdown.afterLine(shown, match.index);
        }
        const offset = Math.max(0, reader.at - start);
        const edit = row.editor;
        let a, content, mappedEnd;
        if (row.factory === codeBlock) {
            const page = row.pageOffset(offset);
            a = Markdown.windowText(b, page, Math.min(offset, row.units) - page).length;
            const span = Math.max(0, Math.min(row.units, reader.end - start) - page);
            row.restorePosition({selected: page, span, followed: false, at: a});
            if (reader.text && b.indent) mappedEnd = Markdown.windowText(b, page, span).length;
        } else {
            content = edit.getText(0, edit.length);
            const range = Markdown.readerRange(b, shown, content, reader.at, reader.end);
            a = range.at;
            mappedEnd = range.end;
        }
        reader.position = a;
        if (!reader.text || reader.at < start) return;
        if (content === undefined) content = edit.getText(0, edit.length);
        const end = a + reader.text.length;
        if (mappedEnd !== undefined && mappedEnd !== end) return;
        const selected = content.slice(a, end);
        if (selected !== reader.text && selected.replace(/\u2028/g, "\n") !== reader.text) return;
        if (reader.focus) edit.forceActiveFocus();
        edit.select(reader.backwards ? end : a, reader.backwards ? a : end);
    }

    function positionReader(row: Item, reader: var): void {
        if (!view || reader.screenY === null || view.moving || view.pageAnchor) return;
        view.forceLayout();
        const edit = row.editor;
        const line = edit ? edit.positionToRectangle(Math.min(reader.position || 0, edit.length)).y : 0;
        const y = (edit || row).mapToItem(view.contentItem, 0, line).y;
        const top = view.originY, bottom = Math.max(top, top + view.contentHeight - view.height);
        if (view.follow && y >= bottom) return;
        view.follow = false;
        view.contentY = Math.max(top, Math.min(bottom, y - reader.screenY));
    }

    function discard(r: var): void {
        const old = r.item;
        if (!old) return;
        if (old.factory === codeBlock)
            r.position = old.savePosition();
        else if (old.factory === tableBlock)
            r.scroll = old.scroll;
        old.visible = false;
        old.destroy();
        r.item = null;
    }

    function relayout(): void {
        if (ready && visible && !layingOut && !reveal.running) Qt.callLater(fill);
    }

    function displayBlock(r: var): var {
        const b = r.block;
        if (b.kind !== "table") return b;
        if (!r.display)
            r.display = Markdown.tableView(b, { link: Colors.primary, codeBg: Colors.surfaceContainerHigh, ink: Colors.fgSurface,
                mono: Theme.font.family.mono, strongWeight: PanelTheme.reading.strongWeight, body: PanelTheme.reading.cell });
        return r.display;
    }

    function create(r: var): void {
        const b = displayBlock(r);
        const factory = b.kind === "stream" ? streamBlock : b.kind === "table" ? tableBlock
            : b.kind === "prose" || b.kind === "plain" ? proseBlock : codeBlock;
        const props = { block: Qt.binding(() => b) };
        if (factory === codeBlock && r.followEnd) props.followed = true;
        r.item = factory.createObject(column, props);
        if (r.position && factory === codeBlock) r.item.restorePosition(r.position);
        if (r.reader && factory !== tableBlock) restoreReader(r.item, r.reader);
        if (r.scroll && factory === tableBlock) r.item.scroll = r.scroll;
    }

    function fill(): void {
        if (!ready || !visible || displaying !== owner || layingOut) return;
        layingOut = true;
        reveal.stop();
        const until = Date.now() + sliceMs, active = [];
        const top = viewport - buffer, bottom = viewport + extent + buffer;
        const reading = expanded ? PanelTheme.expandedReading : PanelTheme.reading;
        const gap = live ? 0 : mine || isError ? 8 : reading.gap;
        let y = 0, more = false, anchor = null;
        for (let i = 0; i < records.length; ++i) {
            const r = records[i];
            if (i && !live && r.block.heading)
                y += reading.sectionGap - gap;
            const followingTail = live && view?.follow && i === records.length - 1;
            const near = !view || (y + r.height >= top && (y <= bottom || followingTail));
            if (r.item) {
                const b = displayBlock(r);
                if (r.item.block.kind !== b.kind) discard(r);
                else if (r.item.block !== b) r.item.block = b;
            }
            if (!r.item && (near || !r.height || r.width !== limit)) {
                if (Date.now() >= until) more = true;
                else create(r);
            }
            if (r.item) {
                r.height = Math.max(1, r.item.height);
                r.width = limit;
                if (view && !r.reader && (y + r.height < top || (y > bottom && !followingTail))) discard(r);
                else {
                    if (r.reader) anchor = r;
                    r.item.y = y;
                    active.push(r.item);
                }
            }
            if (r.height) y += r.height + gap;
        }
        rendered = active;
        single = records.length === 1 ? records[0].item : null;
        last = records.length ? records[records.length - 1].item : null;
        column.height = Math.max(0, y - gap);
        layingOut = false;
        if (more && visible) reveal.restart();
        if (anchor && (!more || view?.follow)) {
            positionReader(anchor.item, anchor.reader);
            if (!more || !view?.follow) anchor.reader = null;
        }
    }

    function copy(text: string, block: Item): void {
        if (!block.visible) return;
        if (!text) {
            Opencode.toast("Could not copy");
            return;
        }
        const version = block.copyVersion, visibility = block.visibilityVersion;
        Opencode.copy(text, ok => {
            if (!block || !block.visible || block.visibilityVersion !== visibility)
                return;
            if (!ok)
                Opencode.toast("Could not copy");
            else if (block.copyVersion === version)
                block.confirmCopy();
        });
    }

    onTextChanged: request()
    onStreamingChanged: request()
    onVisibleChanged: {
        if (!ready) return;
        if (!visible) {
            schedule.stop();
            reveal.stop();
            if (dirty) displaying = "";
        } else if (dirty) {
            Qt.callLater(refresh);
        } else {
            fill();
        }
    }
    onAppendGenerationChanged: {
        if (!streaming && !live && displaying === owner && shown === text && view?.session?.confirmed?.includes(parent.mid)) return;
        displaying = "";
        schedule.stop();
        request();
    }
    onOwnerChanged: {
        schedule.stop();
        request();
    }
    onViewportChanged: relayout()
    onExtentChanged: relayout()
    onLimitChanged: relayout()
    onExpandedChanged: relayout()
    Component.onCompleted: {
        ready = true;
        dirty = true;
        refresh();
    }

    implicitHeight: bubble.height

    Timer {
        id: schedule
        interval: root.throttleMs
        onTriggered: root.refresh()
    }

    Timer {
        id: reveal
        interval: 8
        onTriggered: root.fill()
    }

    Rectangle {
        id: bubble

        x: root.mine ? Math.min(root.width, PanelTheme.readingInset(root.width) + PanelTheme.proseWidth) - width : 0
        width: root.mine ? Math.min(root.naturalWidth + 2 * root.padX, root.maxWidth) : root.width
        height: column.y + column.height + root.padY + (tags.visible ? tags.height + 4 : 0)

        radius: root.mine ? Theme.ui.radius.lg : 0
        topRightRadius: root.mine ? Theme.ui.radius.sm : 0
        color: root.deliveryStatus ? PanelTheme.pendingBubble : root.mine ? PanelTheme.bubble : "transparent"
        border.width: 0

        MessageOutline {
            visible: root.mine && root.outlined
        }

        Loader {
            active: !!root.deliveryStatus
            anchors.fill: parent
            sourceComponent: Shape {
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Qt.alpha(PanelTheme.author, 0.36)
                    strokeWidth: 1
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [4, 4]
                    PathRectangle {
                        width: bubble.width
                        height: bubble.height
                        radius: bubble.radius
                        topRightRadius: bubble.topRightRadius
                        strokeAdjustment: 1
                    }
                }
                MaterialSymbol {
                    x: who.x
                    y: who.y + (who.height - height) / 2
                    icon: "schedule"
                    iconRole: "sm"
                    fontColor: who.color
                    Accessible.ignored: true
                }
            }
        }

        StyledText {
            id: who
            typeScale: PanelTheme.chatFont
            objectName: root.deliveryStatus ? "pendingStatus" : ""
            x: root.padX + root.proseOffset
            y: root.padY
            leftPadding: root.deliveryStatus ? Theme.font.icons.sm + 4 : 0
            width: Math.min(implicitWidth, column.width)
            role: "caption"
            caps: !root.deliveryStatus
            font.underline: !root.mine && root.outlined
            text: root.deliveryStatus || (root.mine ? "you" : root.isError ? "error" : root.role === "shell" ? "Shell" : (root.author || "assistant"))
            textFormat: Text.PlainText
            color: root.isError ? PanelTheme.alert : PanelTheme.author
        }

        Flow {
            id: tags
            x: root.padX
            y: column.y + column.height + 4
            width: column.width
            spacing: 5
            visible: root.mine && root.fileTags.length > 0
            Repeater {
                model: root.fileTags
                delegate: Rectangle {
                    id: chip
                    required property int index
                    required property var modelData
                    width: caption.implicitWidth + 16
                    height: caption.implicitHeight + 6
                    color: Qt.alpha(PanelTheme.primary, 0.09)
                    border.color: Qt.alpha(PanelTheme.primary, 0.18)
                    radius: Theme.ui.radius.sm
                    StyledText {
                        id: caption
                        typeScale: PanelTheme.chatFont
                        objectName: "attachment-" + chip.index
                        anchors.centerIn: parent
                        role: "caption"
                        color: GlobalStates.darkMode ? PanelTheme.primary : Colors.fgPrimaryContainer
                        textFormat: Text.PlainText
                        text: chip.modelData.label
                    }
                    HoverHandler { id: hover }
                    ToolTip {
                        visible: hover.hovered && !!chip.modelData.name
                        contentItem: StyledText {
                            text: chip.modelData.name
                            textFormat: Text.PlainText
                        }
                    }
                }
            }
        }

        Item {
            id: column
            x: root.padX
            y: who.y + who.height + 3
            width: bubble.width - 2 * root.padX
            visible: root.owner === root.displaying
            clip: true

            StreamCursor {
                readonly property Item tail: root.last?.factory === streamBlock ? root.last : null
                readonly property rect pos: tail ? tail.endRect : Qt.rect(0, 0, 0, 0)
                visible: root.live && !!tail
                x: Math.min(column.width - width, pos.x + 2)
                y: tail ? tail.y + pos.y : 0
                height: pos.height
                z: 1
            }
        }
    }

    Component {
        id: streamBlock
        Item {
            id: row
            required property var block
            readonly property Component factory: streamBlock
            readonly property TextEdit editor: edit
            readonly property real naturalWidth: root.limit
            readonly property rect endRect: {
                const metrics = [edit.length, edit.width, edit.implicitHeight];
                return edit.positionToRectangle(edit.length);
            }
            property int consumed: 0
            property bool ready: false
            width: root.limit
            height: edit.implicitHeight
            onHeightChanged: root.relayout()

            function appendText(): void {
                const raw = block.text;
                const split = consumed > 0 && raw[consumed - 1] === "\r" && raw[consumed] === "\n";
                const tail = raw.slice(consumed + (split ? 1 : 0));
                consumed = raw.length;
                if (!tail.length) return;
                const a = edit.selectionStart, b = edit.selectionEnd, cursor = edit.cursorPosition;
                edit.insert(edit.length, tail);
                if (a !== b && edit.selectionEnd !== b)
                    edit.select(cursor === a ? b : a, cursor);
            }
            onBlockChanged: if (ready) appendText()
            Component.onCompleted: {
                ready = true;
                appendText();
            }

            TextEdit {
                id: edit
                width: row.width
                height: row.height
                textFormat: TextEdit.PlainText
                font: PanelTheme.chatFont.fonts.body
                color: Colors.fgSurface
                selectionColor: Colors.primary
                selectedTextColor: Colors.fgPrimary
                wrapMode: TextEdit.Wrap
                readOnly: true
                selectByMouse: true
                cursorVisible: false
                onActiveFocusChanged: if (!activeFocus) deselect()
                Keys.onPressed: event => {
                    if (Actions.isSelectionCopy(event, edit)) {
                        const source = row.block.text.replace(/\r\n?/g, "\n");
                        Opencode.copy(source.slice(edit.selectionStart, edit.selectionEnd), ok => {
                            if (!ok) Opencode.toast("Could not copy");
                        });
                        event.accepted = true;
                        return;
                    }
                    Actions.forwardTyping(event, root)
                }
            }
        }
    }

    Component {
        id: proseBlock
        Item {
            id: row
            required property var block
            readonly property Component factory: proseBlock
            readonly property TextEdit editor: edit
            readonly property real naturalWidth: block.text.length > root.measureLimit ? root.limit : edit.implicitWidth
            x: root.proseOffset
            width: root.proseWidth
            height: edit.implicitHeight
            onHeightChanged: root.relayout()

            ProseBlock {
                id: edit
                expanded: root.expanded
                width: row.width
                block: row.block
                onLinkActivated: link => Opencode.openLink(link)
                onTyped: event => root.typed(event)
            }
        }
    }

    Component {
        id: tableBlock
        TableBlock {
            readonly property Component factory: tableBlock
            x: Math.min(root.proseOffset, Math.floor((root.limit - width) / 2))
            width: Math.min(root.limit, naturalWidth)
            onHeightChanged: root.relayout()
            onLinkActivated: link => Opencode.openLink(link)
            onTyped: event => root.typed(event)
        }
    }

    Component {
        id: codeBlock
        CodeBlock {
            id: codeItem
            x: Math.min(root.proseOffset, Math.floor((root.limit - width) / 2))
            readonly property Component factory: codeBlock
            availableWidth: root.limit
            Binding on width {
                when: codeItem.visible
                restoreMode: Binding.RestoreNone
                value: Math.min(root.limit, codeItem.naturalWidth)
            }
            onHeightChanged: root.relayout()
            onCopyRequested: text => root.copy(text, codeItem)
            onTyped: event => root.typed(event)
        }
    }
}
