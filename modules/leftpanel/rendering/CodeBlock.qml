pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../PanelActions.js" as Actions
import QtQuick.Controls
import qs.common
import qs.widgets
import "../../../common/Markdown.js" as Markdown

Rectangle {
    id: root

    required property var block
    required property real availableWidth
    readonly property string lang: block.lang
    readonly property bool streaming: block.open
    readonly property bool literal: block.kind === "literal"
    readonly property bool liveText: literal && streaming
    readonly property TextEdit editor: edit
    readonly property int units: block.raw !== undefined ? block.end - block.from : block.text.length
    readonly property var limits: Markdown.limits()
    readonly property int step: block.kind === "code" && block.pageSize === limits.pageChars ? limits.maxBlockChars : block.pageSize
    property var savedRuns: []
    readonly property int pageCount: pageAt(savedRuns, Math.max(0, units - 1)) + 1
    readonly property int page: selected >= 0 ? pageAt(savedRuns, selected) : followed ? pageCount - 1 : 0
    readonly property int offset: selected >= 0 ? Math.min(selected, Math.max(0, units - 1)) : pageStart(savedRuns, page)
    readonly property bool atLast: offset + span >= units
    readonly property int span: pageStart(savedRuns, page + 1) - pageStart(savedRuns, page)
    property int selected: -1
    property int selectedSize: 0
    property bool followed: false
    property int copyVersion: 0
    property int visibilityVersion: 0
    property bool jumping: false
    property int maxHeight: 320

    readonly property int inset: 10
    readonly property int headHeight: 28
    readonly property string shown: visible ? Markdown.windowText(block, offset, span) : applied
    readonly property bool atLiveEnd: atLast && flick.atYEnd
    readonly property real naturalWidth: literal || streaming || pageCount > 1 || offset > 0 ? availableWidth : Math.max(edit.implicitWidth, tag.implicitWidth + 36) + 2 * inset
    property string applied: ""

    signal copyRequested(string text)
    signal typed(var event)

    function confirmCopy(): void {
        if (visible)
            copied.restart();
    }

    function resetContent(): void {
        syntax.completed = false;
        ++copyVersion;
        copied.stop();
    }

    function nextRun(pages: var, key: string, value: int): int {
        let lo = 0, hi = pages.length;
        while (lo < hi) {
            const mid = (lo + hi) >> 1;
            if (pages[mid][key] <= value) lo = mid + 1;
            else hi = mid;
        }
        return lo;
    }

    function pageStart(pages: var, index: int): int {
        if (!pages.length || pages[0].step !== step) return index * step;
        const run = pages[nextRun(pages, "page", index) - 1];
        return run ? run.at + (index - run.page) * step : index * step;
    }

    function pageAt(pages: var, at: int): int {
        if (!pages.length || pages[0].step !== step) return Math.floor(at / step);
        const i = nextRun(pages, "at", at);
        const run = pages[i - 1];
        const index = run ? run.page + Math.floor((at - run.at) / step) : Math.floor(at / step);
        return i < pages.length ? Math.min(index, pages[i].page - 1) : index;
    }

    function updateRuns(): void {
        const pages = savedRuns;
        let changed = pages.length && pages[0].step !== step;
        if (changed) pages.length = 0;
        if (selected >= 0 && units > step) {
            let index = pageAt(pages, selected);
            if (pageStart(pages, index) !== selected) {
                pages.length = nextRun(pages, "at", selected);
                pages.push({page: ++index, at: selected, step});
                changed = true;
            }
            if (selectedSize >= step) {
                const end = selected + selectedSize;
                const at = end + (sourceSpan(selected, selectedSize) < selectedSize ? 1 : 0);
                if (at > pageStart(pages, index + 1)) {
                    pages.length = nextRun(pages, "page", index);
                    pages.push({page: index + 1, at, step});
                    changed = true;
                }
            }
        }
        if (changed) savedRunsChanged();
    }

    function pageOffset(at: int): int {
        return pageStart(savedRuns, pageAt(savedRuns, Math.max(0, Math.min(at, units - 1))));
    }

    function sourceSpan(start: int, size: int): int {
        const from = (block.from || 0) + start;
        return Math.min(units - start, Markdown.edge(block.raw ?? block.text, from + size) - from);
    }

    function hold(): void {
        if (selected >= 0) return;
        selectedSize = sourceSpan(offset, span);
        selected = offset;
        followed = false;
    }

    function jump(at: int): void {
        jumping = true;
        updateRuns();
        selectedSize = 0;
        selected = Math.max(0, Math.min(at, units - 1));
        followed = false;
        Qt.callLater(place);
    }

    function goEnd(): void {
        jumping = true;
        updateRuns();
        followed = true;
        selected = -1;
        Qt.callLater(place);
    }

    function place(): void {
        if (!jumping || !visible || syntax.retiring) return;
        apply();
        flick.contentY = followed ? Math.max(0, flick.contentHeight - flick.height) : 0;
        flick.contentX = 0;
        jumping = false;
    }

    function savePosition(): var {
        return { selected: selected, span: selectedSize, runs: savedRuns, followed: followed, x: flick.contentX, y: flick.contentY };
    }

    function restorePosition(pos: var): void {
        savedRuns = pos.runs || [];
        selectedSize = pos.span;
        selected = pos.selected;
        followed = pos.followed;
        apply();
        const anchor = pos.at === undefined ? pos : edit.positionToRectangle(pos.at);
        flick.contentX = Math.min(anchor.x, Math.max(0, flick.contentWidth - flick.width));
        const end = Math.max(0, flick.contentHeight - flick.height);
        flick.contentY = followed ? end : Math.min(anchor.y, end);
    }

    function apply(): void {
        if (!visible || syntax.retiring) return;
        updateRuns();
        if (shown !== applied) updateText(shown, applied);
        if (selected >= 0) selectedSize = sourceSpan(offset, span);
        syntax.completed = visible && block.kind === "code" && !streaming && block.closed === true
            && pageCount === 1 && offset === 0 && applied === shown;
    }

    function updateText(next: string, have: string): void {
        const end = Math.min(next.length, have.length);
        let keep = next.startsWith(have) ? have.length : 0;
        while (keep < end && next.charCodeAt(keep) === have.charCodeAt(keep))
            ++keep;
        const a = edit.selectionStart, b = edit.selectionEnd, cursor = edit.cursorPosition;
        if (keep < have.length)
            edit.remove(keep, have.length);
        if (keep < next.length)
            edit.insert(keep, next.slice(keep));
        if (liveText && a !== b && b <= keep && edit.selectionEnd !== b)
            edit.select(cursor === a ? b : a, cursor);
        root.applied = next;
        if (root.followed)
            flick.contentY = Math.max(0, flick.contentHeight - flick.height);
    }

    onShownChanged: if (visible) Qt.callLater(apply)
    onOffsetChanged: resetContent()
    onBlockChanged: {
        resetContent();
        if (visible && (block.closed || selected >= 0 || savedRuns.length)) Qt.callLater(apply);
    }
    onVisibleChanged: {
        if (!visible) {
            ++visibilityVersion;
            resetContent();
        } else if (jumping) {
            Qt.callLater(place);
        } else {
            Qt.callLater(apply);
        }
    }
    Component.onCompleted: {
        if (streaming) followed = true;
        apply();
        if (followed && !literal) flick.contentX = Math.max(0, edit.positionToRectangle(edit.length).x - flick.width);
    }

    implicitHeight: headHeight + flick.height + inset
    radius: Theme.ui.radius.sm
    color: literal ? "transparent" : PanelTheme.code
    border.width: literal ? 0 : Theme.ui.mainBarHairWidth
    border.color: Colors.hair
    clip: true

    CodeHighlighter {
        id: syntax
        target: edit
        language: root.lang
        completed: false
        blockLength: root.units
        dark: GlobalStates.darkMode

        property QtObject retiring
        onObjectRemoved: (index, object) => retiring = object
        onRetiringChanged: if (!retiring && root.visible) Qt.callLater(root.jumping ? root.place : root.apply)
    }

    StyledText {
        id: tag
        typeScale: PanelTheme.chatFont
        x: root.inset
        height: root.headHeight
        width: Math.min(implicitWidth, Math.max(0, root.width - 36 - 2 * root.inset - pages.width))
        role: "caption"
        caps: true
        text: root.liveText ? "text" : root.lang || "code"
        textFormat: Text.PlainText
        color: PanelTheme.author
        tooltipWhenTruncated: false
    }

    Row {
        id: pages
        visible: root.pageCount > 1 || root.offset > 0 || (root.streaming && flick.contentHeight > flick.height)
        width: visible ? implicitWidth : 0
        anchors.right: copy.left

        Repeater {
            model: pages.visible ? ["«", "‹", (root.page + 1) + " / " + root.pageCount, "›", root.streaming ? "Live" : "»"] : []
            PanelLabelButton {
                required property int index
                required property string modelData
                intent: ["first", "previous", "page", "next", "last"][index]
                layoutPreset: PanelTheme.Pager
                theme: PanelTheme.Primary
                text: modelData
                height: root.headHeight
                enabled: index === 0 ? root.offset > 0 || !flick.atYBeginning : index === 1 ? root.offset > 0
                    : index === 3 ? !root.atLast : index === 4 && (!root.atLiveEnd || (root.streaming && !root.followed))
                onTriggered: action => {
                    if (action === "last") root.goEnd();
                    else root.jump(action === "first" ? 0 : root.pageStart(root.savedRuns, root.page + (action === "previous" ? -1 : 1)));
                }
            }
        }
    }

    PanelIconButton {
        id: copy
        intent: "copy"
        theme: copied.running ? PanelTheme.Success : PanelTheme.Default
        icon: copied.running ? "check" : defaults.icon
        anchors.right: parent.right
        height: root.headHeight
        onTriggered: root.copyRequested(Markdown.payload(root.block))

        Timer {
            id: copied
            interval: 1500
        }
    }

    MouseArea {
        anchors.fill: flick
        enabled: root.block.kind === "code" && flick.contentHeight > flick.height
        acceptedButtons: Qt.NoButton
        onWheel: event => event.accepted = !!(event.angleDelta.y || event.pixelDelta.y)
    }

    Flickable {
        id: flick
        x: root.inset
        y: root.headHeight
        width: root.width - 2 * root.inset
        height: Math.min(contentHeight, root.maxHeight - root.headHeight - root.inset)
        contentWidth: root.literal ? flick.width : edit.implicitWidth
        contentHeight: edit.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: contentHeight > height ? Flickable.AutoFlickIfNeeded : Flickable.HorizontalFlick
        onContentHeightChanged: if (root.visible && root.followed) contentY = Math.max(0, contentHeight - height)
        onMovingVerticallyChanged: {
            if (movingVertically) root.hold();
            else if (root.visible && root.atLiveEnd && root.streaming) root.goEnd();
        }

        ScrollBar.horizontal: horizontal.object as StyledScrollBar
        ScrollBar.vertical: vertical.object as StyledScrollBar

        readonly property bool barsAttached: !!flick.ScrollBar.horizontal || !!flick.ScrollBar.vertical
        onBarsAttachedChanged: if (!barsAttached) cancelFlick()

        Instantiator {
            id: horizontal
            active: root.visible
            delegate: StyledScrollBar {
                parent: root
                x: flick.x
                y: root.height - height - 1
                width: flick.width
            }
        }

        Instantiator {
            id: vertical
            active: root.visible
            delegate: StyledScrollBar {
                parent: flick
                onPressedChanged: {
                    if (pressed) root.hold();
                    else if (root.visible && root.atLiveEnd && root.streaming) root.goEnd();
                }
            }
        }

        TextEdit {
            id: edit
            width: root.literal ? Math.max(1, flick.width) : Math.max(implicitWidth, flick.width)
            Binding on font {
                when: edit.visible
                restoreMode: Binding.RestoreNone
                value: root.literal ? PanelTheme.chatFont.fonts.body : PanelTheme.chatFont.code
            }
            textFormat: TextEdit.PlainText
            color: Colors.fgSurface
            selectionColor: Colors.primary
            selectedTextColor: Colors.fgPrimary
            wrapMode: root.literal ? TextEdit.Wrap : TextEdit.NoWrap
            readOnly: true
            selectByMouse: true
            cursorVisible: false
            onActiveFocusChanged: if (!activeFocus) deselect()
            onSelectedTextChanged: if (root.liveText && selectionStart !== selectionEnd) root.hold()
            Keys.onPressed: event => {
                if (Actions.isSelectionCopy(event, edit)) {
                    event.accepted = true;
                    if (root.literal || root.block.kind === "code")
                        root.copyRequested(root.applied.slice(edit.selectionStart, edit.selectionEnd));
                    else
                        edit.copy();
                    return;
                }
                Actions.forwardTyping(event, root)
            }
        }

        StreamCursor {
            readonly property rect tail: {
                const metrics = [root.applied, edit.width, edit.implicitHeight];
                return edit.positionToRectangle(edit.length);
            }
            visible: root.streaming && root.atLiveEnd
            x: Math.min(flick.contentWidth - width, tail.x + 1)
            y: tail.y
            height: tail.height
        }
    }
}
