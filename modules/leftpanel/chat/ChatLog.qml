pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../rendering"
import "../PanelState.js" as State
import qs.common
import qs.services
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P
import "FollowLogic.js" as Follow

ListView {
    id: root

    property var session: null
    property var modelInfo: ({})
    property var agents: []
    property string sendingID: ""
    property string sendingServerID: ""
    onSendingIDChanged: sendingServerID = ""
    function isSending(local: var, id: var): bool {
        return !!sendingID && (local === sendingID || (!!sendingServerID && id === sendingServerID));
    }
    property real revealSend: 1
    property real sendOffset: 0
    property Item sendTarget: null
    property var expandedGroups: ({})
    property var expandedThoughts: ({})

    readonly property var messages: visibleRows()
    function visibleRows(): var {
        const rows = P.withThoughts(session?.messages || [], session?.thoughts);
        const hidden = (row, i) => {
            if (row.inbox) return true;
            let prior = i - 1;
            while (rows[prior]?.role === "thought") --prior;
            const prev = rows[prior];
            if (!prev || row.streaming || prev.streaming || !row.text || prev.text !== row.text
                    || row.role !== "assistant" || prev.role !== "assistant") return false;
            const id = P.targetID(row.id);
            return !!id && id === P.targetID(prev.id);
        };
        let result = null;
        for (let i = 0; i < rows.length; ++i) {
            const row = rows[i];
            if (hidden(row, i)) {
                if (!result) result = rows.slice(0,i);
                continue;
            }
            if (row.tool?.state === "done" && row.role === "tool") {
                let end = i + 1;
                while (end < rows.length && rows[end].tool?.state === "done" && rows[end].role === "tool") ++end;
                if (end - i >= 5) {
                    if (!result) result = rows.slice(0,i);
                    const id = "group:" + P.transcriptKey(row);
                    const open = !!expandedGroups[id];
                    result.push({id,role:"group",text:open ? "Hide earlier calls" : (end-i-2) + " earlier calls",
                        tool:{state:open ? "expanded" : "collapsed"}});
                    if (!open) i = end - 2;
                }
                if (result) for (let j = i; j < end; ++j) result.push(rows[j]);
                i = end - 1;
            } else if (result) result.push(row);
        }
        return result || rows;
    }

    function toggleGroup(id: string, index: int): void {
        const item = itemAtIndex(index);
        if (!item || item.mid !== id || item.role !== "group") return;
        glide.stop();
        const next = Object.assign({}, expandedGroups);
        if (next[id]) delete next[id];
        else next[id] = true;
        const pinEnd = follow || atYEnd;
        if (!pinEnd) pageAnchor = { mid:id, index, offset:item.y - contentY };
        expandedGroups = next;
        sync();
        forceLayout();
        if (pinEnd || atYEnd) {
            resume();
            toEnd();
            return;
        }
        restoreAnchor();
        returnToBounds();
    }
    readonly property int sessionKey: session ? session.key : 0
    readonly property bool shown: visible && Opencode.panelVisible
    readonly property var pendingRows: shown && Opencode.online && sessionKey === Opencode.activeSession?.key
        ? Opencode.queuedMessages.concat(Opencode.waitingMessages) : []
    property bool follow: true
    property bool pinning: false
    property real lastY: 0
    readonly property var motion: ({ away: 0, direction: 0, fromDrag: false, flickVelocity: 0 })
    property var synced: []
    property var syncedRevision: null
    property int syncedKey: 0
    property var pageAnchor: null
    readonly property var positions: new Map()
    property var earlierDemand: null
    property string menuID: ""

    signal typed(var event)
    signal childRequested(string id)
    signal menuRequested(Item item, string id, bool keyboard)

    function menuKey(event: var): bool {
        return event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && !!(event.modifiers & Qt.ShiftModifier));
    }

    function keyboardMenu(): void {
        for (let i = count - 1; i >= 0; --i) {
            const row = itemAtIndex(i);
            if (row && row.y + row.height > contentY && row.y < contentY + height && row.openMenu())
                return;
        }
    }

    function messageText(m: var): string {
        let text = m.text || "";
        const tags = m.fileTags;
        for (let i = (tags?.length || 0) - 1; i >= 0; --i) {
            const tag = tags[i];
            if (tag.end !== text.length || tag.token !== tag.label || text.slice(tag.start) !== tag.label) break;
            text = text.slice(0,tag.start).replace(/ $/, "");
        }
        return text;
    }

    function entry(m: var): var {
        return {
            mid: P.transcriptKey(m) || "",
            localID: m.localID || "",
            role: m.role,
            text: messageText(m),
            fileTags: m.fileTags ? JSON.stringify(m.fileTags) : "",
            streaming: !!m.streaming,
            appendGeneration: P.appendGeneration(root.session, m),
            author: m.model || "",
            thoughtDuration: m.duration || "",
            toolName: m.tool?.summary || m.tool?.name || "",
            childID: m.tool?.childID || "",
            toolState: m.tool ? m.tool.state : ""
        };
    }

    function requestEarlier(): void {
        if (!shown || !atYBeginning || follow || !session?.earlier)
            return;
        if (!earlierDemand)
            earlierDemand = {};
        Opencode.loadEarlier(sessionKey, earlierDemand);
    }

    function cancelDemand(): void {
        if (earlierDemand)
            earlierDemand.cancelled = true;
        earlierDemand = null;
    }

    function rememberPosition(): void {
        positions.delete(sessionKey);
        if (follow) return;
        saveAnchor(0);
        if (pageAnchor) positions.set(sessionKey,pageAnchor);
        if (positions.size > 3) positions.delete(positions.keys().next().value);
    }

    function saveAnchor(added: int): void {
        pageAnchor = null;
        for (let i = 0; i < count; ++i) {
            const item = itemAtIndex(i);
            if (item && item.y + item.height > contentY && item.y < contentY + height) {
                pageAnchor = { mid: entries.get(i).mid, index: i + added, offset: item.y - contentY };
                return;
            }
        }
    }

    function restoreAnchor(): void {
        const a = pageAnchor;
        if (!shown || !a || follow || dragging)
            return;
        const item = itemAtIndex(a.index);
        if (item && entries.get(a.index)?.mid === a.mid)
            contentY = item.y - a.offset;
    }

    function positionAnchor(): void {
        if (!shown || !pageAnchor || follow)
            return;
        root.forceLayout();
        if (!itemAtIndex(pageAnchor.index))
            positionViewAtIndex(pageAnchor.index, ListView.Beginning);
        restoreAnchor();
    }

    function display(): void {
        if (!shown) {
            glide.stop();
            cancelDemand();
            if (!follow && model)
                saveAnchor(0);
            model = null;
            entries.clear();
            synced = [];
            syncedRevision = null;
            return;
        }
        sync();
        model = entries;
        if (follow && entries.count)
            positionViewAtEnd();
        else
            positionAnchor();
        settle();
    }

    function sync(): void {
        if (!shown)
            return;
        const list = visibleRows(), before = root.synced;
        const source = P.textSource(root.session), revision = source && source.revision;
        const unchanged = revision === root.syncedRevision;
        const key = root.session?.key || 0;
        if (key === syncedKey && unchanged && list === before)
            return;
        const recheck = !unchanged && !P.directTextStep(list, root.syncedRevision, revision);
        let shift = 0;
        if (before.length && list.length && key === syncedKey && list[0] !== before[0]) {
            const first = P.transcriptKey(before[0]);
            shift = Math.max(0, list.findIndex(m => P.transcriptKey(m) === first));
        }
        if (shift && !follow) {
            glide.stop();
            saveAnchor(shift);
        }
        const a = pageAnchor;
        const row = a && list[a.index];
        const retained = row && (row === before[a.index - shift] || P.transcriptKey(row) === a.mid);
        let moved = false;
        if (a && (key !== syncedKey || !a.mid))
            pageAnchor = null;
        else if (a && !retained) {
            const index = list.findIndex(m => P.transcriptKey(m) === a.mid);
            pageAnchor = index < 0 ? null : { mid: a.mid, index, offset: a.offset };
            moved = index >= 0;
        }
        if (shift)
            entries.insert(0, list.slice(0, shift).map(m => root.entry(m)));
        const shared = Math.min(list.length, entries.count);
        for (let i = shift; i < shared; ++i) {
            if (list[i] === before[i - shift]) {
                if (recheck && list[i].role === "assistant") {
                    const generation = P.appendGeneration(root.session, list[i]);
                    if (entries.get(i).appendGeneration !== generation)
                        entries.setProperty(i, "appendGeneration", generation);
                }
                continue;
            }
            const want = root.entry(list[i]), have = entries.get(i);
            for (const key in want)
                if (have[key] !== want[key])
                    entries.setProperty(i, key, want[key]);
        }
        if (entries.count > list.length)
            entries.remove(list.length, entries.count - list.length);
        for (let i = entries.count; i < list.length; ++i)
            entries.append(root.entry(list[i]));
        root.synced = list;
        root.syncedRevision = revision;
        root.syncedKey = key;
        if (model && (shift || moved))
            positionAnchor();
        root.settle();
    }

    function settle(): void {
        if (!shown || !model)
            return;
        if (root.follow)
            Qt.callLater(root.toEnd);
        else if (pageAnchor)
            Qt.callLater(root.restoreAnchor);
    }

    function resume(): void {
        glide.stop();
        cancelDemand();
        pageAnchor = null;
        root.follow = true;
        if (!shown)
            return;
        root.pinning = true;
        root.cancelFlick();
        root.resetMotion();
        root.pinning = false;
        root.settle();
    }

    function toEnd(): void {
        if (!shown || !model || !Follow.mayPin(root.follow, root.moving || root.dragging || glide.running))
            return;
        root.pinning = true;
        root.forceLayout();
        if (shown && model) {
            if (!count && pendingRows.length)
                contentY = originY + contentHeight - height;
            else
                root.positionViewAtEnd();
        }
        root.resetMotion();
        root.pinning = false;
    }

    function resetMotion(): void {
        root.lastY = root.contentY;
        root.motion.away = 0;
        root.motion.direction = 0;
        root.motion.fromDrag = false;
        root.motion.flickVelocity = 0;
    }

    function input(delta: real, fromDrag: bool): void {
        if (delta === 0)
            return;
        pageAnchor = null;
        if (delta > 0 && shown && atYBeginning && session?.earlier) {
            follow = false;
            Qt.callLater(root.requestEarlier);
        }
        if (delta * root.motion.direction < 0)
            root.motion.away = 0;
        root.motion.direction = Math.sign(delta);
        root.motion.fromDrag = fromDrag;
        if (!fromDrag)
            root.motion.flickVelocity = 0;
    }

    onSessionChanged: {
        if (sendingID && !sendingServerID) {
            const row = session?.messages.find(m => m.localID === sendingID);
            if (row?.id && row.id !== sendingID) sendingServerID = row.id;
        }
        sync();
    }
    onSessionKeyChanged: {
        expandedGroups = {};
        expandedThoughts = {};
        resume();
        sync();
        const saved = positions.get(sessionKey);
        if (saved) {
            positions.delete(sessionKey);
            const index = synced.findIndex(m => P.transcriptKey(m) === saved.mid);
            if (index >= 0) {
                follow = false;
                pageAnchor = Object.assign({},saved,{index});
                positionAnchor();
                settle();
            }
        }
    }
    Component.onCompleted: display()
    Component.onDestruction: cancelDemand()

    clip: true
    contentItem.z: 1
    spacing: 14
    ListModel {
        id: entries
    }
    boundsBehavior: Flickable.StopAtBounds
    property bool aligning: false
    function alignHistory(): void {
        if (aligning) {
            Qt.callLater(root.alignHistory);
            return;
        }
        aligning = true;
        topMargin = shown && (count || pendingRows.length) && contentHeight >= 0
            ? Math.max(0, height - contentHeight) : 0;
        aligning = false;
    }
    leftMargin: width > PanelTheme.compactWidth ? 24 : 16
    rightMargin: leftMargin
    cacheBuffer: 2000
    header: StyledText {
        id: earlierLabel
        width: root.width - root.leftMargin - root.rightMargin
        height: Math.max(18, earlierLabel.implicitHeight)
        visible: root.shown && !!root.session?.loadingEarlier
        text: "Loading earlier messages"
        role: "caption"
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        color: Colors.inkDimmer
        tooltipWhenTruncated: false
    }
    readonly property real thoughtHeightLimit: Math.min(240, height * 0.4)

    footer: Item {
        id: tail
        width: root.width - root.leftMargin - root.rightMargin
        height: queue.y + (root.pendingRows.length ? queue.implicitHeight : 0) + 16
        readonly property bool active: root.shown && !!Opencode.online

        Item {
            id: thinking
            visible: tail.active && (thinkingLabel.compacting || Opencode.reasoning || (root.session?.status === "thinking" && !root.session.thoughtFinished)) && !root.session.permission && !root.session.form
            x: PanelTheme.readingInset(parent.width)
            y: root.count ? root.spacing : 0
            width: Math.max(0, tail.width - 2 * x)
            height: liveBody.y + liveBody.height
            readonly property bool available: visible && !thinkingLabel.compacting
                && root.sessionKey === Opencode.activeSession?.key && !!Opencode.reasoningText
            property bool expanded: false
            onAvailableChanged: {
                if (!available) {
                    expanded = false;
                    thinkingLabel.focus = false;
                }
                thinkingLabel.activeFocusOnTab = available;
            }
            function toggle(): void {
                if (!available) return;
                expanded = !expanded;
            }
            transform: Translate { y: root.sendOffset }

            Row {
                id: thinkingLabel
                objectName: "thinkingTag"
                y: (24 - height) / 2
                readonly property bool compacting: Opencode.compacting && root.sessionKey === Opencode.activeSession.key
                readonly property string text: compacting ? "Compacting" : "Thinking"
                readonly property bool animating: visible && !Power.savingPower
                property int highlight: 0
                onAnimatingChanged: highlight = 0
                onTextChanged: highlight = 0
                Timer {
                    running: thinkingLabel.animating
                    interval: 190
                    repeat: true
                    onTriggered: thinkingLabel.highlight = (thinkingLabel.highlight + 1) % thinkingLabel.text.length
                }
                Keys.enabled: thinking.available
                Keys.onSpacePressed: thinking.toggle()
                Keys.onReturnPressed: thinking.toggle()
                Keys.onEnterPressed: thinking.toggle()
                Accessible.role: thinking.available ? Accessible.Button : Accessible.StaticText
                Accessible.onPressAction: thinking.toggle()
                Accessible.expandable: thinking.available
                Accessible.expanded: thinking.expanded
                Accessible.name: text
                Repeater {
                    model: thinkingLabel.text.length
                    StyledText {
                        required property int index
                        textFormat: Text.PlainText
                        text: thinkingLabel.text.charAt(index)
                        Accessible.ignored: true
                        role: "bodyStrong"
                        readonly property bool lit: thinkingLabel.animating && thinkingLabel.highlight === index
                        color: GlobalStates.darkMode ? (lit ? "white" : "#a4a3ab")
                            : lit ? Colors.fgSurface : Colors.inkDimmer
                    }
                }
            }
            StyledText {
                x: thinkingLabel.width + 5
                height: 24
                visible: thinking.available
                text: "›"
                Accessible.ignored: true
                color: hit.containsMouse || thinkingLabel.activeFocus ? Colors.fgSurface : Colors.inkDimmer
                rotation: liveBody.reveal * 90
            }
            MouseArea {
                id: hit
                enabled: thinking.available
                width: thinkingLabel.width + 24
                height: 24
                hoverEnabled: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: thinking.toggle()
            }
            ThoughtBody {
                id: liveBody
                heightLimit: root.thoughtHeightLimit
                live: true
                available: thinking.available
                expanded: thinking.expanded
                message: visible ? Opencode.reasoningText : ""
            }
        }

        Column {
            id: queue
            width: tail.width
            spacing: root.spacing
            y: (thinking.visible ? thinking.y + thinking.height : 0) + (root.pendingRows.length ? spacing : 0)

            Repeater {
                model: root.pendingRows.length
                delegate: MessageBubble {
                    id: waiting
                    required property int index
                    readonly property var message: root.pendingRows[index]
                    readonly property bool sending: root.isSending(message?.localID, message?.id)
                    onSendingChanged: {
                        if (sending) root.sendTarget = frame;
                        else if (root.sendTarget === frame) root.sendTarget = null;
                    }
                    opacity: sending ? root.revealSend : 1
                    transform: Translate { y: waiting.sending ? 0 : root.sendOffset }
                    objectName: "pendingMessage-" + index
                    width: queue.width
                    role: "user"
                    deliveryStatus: message?.inbox ? "Queued" : "Waiting for sync"
                    text: message ? root.messageText(message) : ""
                    fileTags: message?.fileTags || []
                    onTyped: event => root.typed(event)
                }
            }

            PanelRow {
                objectName: "resendQueued"
                layoutPreset: PanelTheme.Menu
                width: Math.min(queue.width, naturalWidth)
                visible: root.pendingRows.length > 0 && Opencode.canResendQueued
                x: Math.min(queue.width, PanelTheme.readingInset(queue.width) + PanelTheme.proseWidth) - width
                intent: "resendQueued"
                text: loading ? "Retrying…" : Opencode.queuedCount > 1 ? "Retry all" : defaults.label
                targetKey: String(root.sessionKey)
                loading: Opencode.resending
                onTriggered: Opencode.resendQueued()
            }
        }
    }

    onContentHeightChanged: {
        alignHistory();
        settle();
    }
    onTopMarginChanged: settle()
    onHeightChanged: { alignHistory(); settle(); }
    onShownChanged: { display(); alignHistory(); }
    onCountChanged: alignHistory()
    onPendingRowsChanged: alignHistory()
    onAtYBeginningChanged: {
        if (!atYBeginning)
            cancelDemand();
        else if (shown && !follow)
            Qt.callLater(root.requestEarlier);
    }
    onFollowChanged: {
        if (follow) {
            cancelDemand();
            pageAnchor = null;
        } else if (shown && atYBeginning)
            Qt.callLater(root.requestEarlier);
    }
    onMovementStarted: {
        glide.stop();
        pageAnchor = null;
    }
    onFlickStarted: {
        if (motion.fromDrag && flickingVertically)
            motion.flickVelocity = verticalVelocity;
    }
    onMovementEnded: {
        if (!motion.fromDrag && motion.direction < 0 && atYEnd)
            follow = true;
        resetMotion();
        settle();
    }
    onContentYChanged: if (!pointer.active) trackPosition()

    function trackPosition(): void {
        const rise = lastY - contentY;
        const userMoving = glide.running || dragging || (motion.fromDrag ? flickingVertically : moving);
        lastY = contentY;
        follow = Follow.afterStep(follow, {
            user: !pinning && userMoving,
            direction: motion.direction,
            flickVelocity: motion.flickVelocity,
            rise: rise,
            atEnd: atYEnd,
            gap: originY + contentHeight - height - contentY
        }, motion);
    }

    NumberAnimation {
        id: glide
        target: root
        property: "contentY"
        duration: 130
        property real boost: 1
        onFinished: {
            if (root.motion.direction < 0 && root.atYEnd)
                root.follow = true;
            root.settle();
        }
    }

    MouseArea {
        parent: root
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: event => {
            const notch = event.angleDelta.y !== 0 && event.angleDelta.y % 120 === 0
                && event.pixelDelta.y * 8 === event.angleDelta.y;
            if (event.device.type === PointerDevice.TouchPad && !notch && (event.phase !== Qt.NoScrollPhase || event.pixelDelta.y)) {
                glide.stop();
                root.input(event.pixelDelta.y || event.angleDelta.y, false);
                event.accepted = false;
                return;
            }
            const delta = event.angleDelta.y || event.pixelDelta.y * 2;
            if (!delta) {
                event.accepted = false;
                return;
            }
            event.accepted = true;
            root.cancelFlick();
            const distance = (delta / 120) * (event.inverted ? -64 : 64);
            const continuing = glide.running && (glide.to - root.contentY) * distance > 0;
            const start = continuing ? glide.to : root.contentY;
            glide.stop();
            glide.boost = continuing ? Math.min(3, glide.boost + 0.25) : 1;
            glide.easing.type = continuing ? Easing.OutQuad : Easing.InOutQuad;
            root.input(-distance, false);
            glide.to = Math.max(root.originY - root.topMargin, Math.min(start + distance * glide.boost, root.originY + root.contentHeight - root.height));
            if (glide.to !== root.contentY)
                glide.start();
        }
    }

    PointHandler {
        id: pointer
        parent: root
        target: null
        property real previousY: 0
        onActiveChanged: if (active) {
            previousY = point.scenePosition.y;
            root.resetMotion();
        }
        onPointChanged: if (active) {
            root.input(point.scenePosition.y - previousY, true);
            previousY = point.scenePosition.y;
            root.trackPosition();
        }
    }

    delegate: Loader {
        id: row

        required property int index
        required property string mid
        required property string localID
        required property string fileTags
        required property string role
        required property string text
        required property bool streaming
        required property string appendGeneration
        required property string author
        required property string thoughtDuration
        required property string toolName
        required property string childID
        required property string toolState
        readonly property bool sending: role === "user" && root.isSending(localID, mid)
        onSendingChanged: {
            if (sending && item) root.sendTarget = item.frame;
            else if (item && root.sendTarget === item.frame) root.sendTarget = null;
        }
        onLoaded: if (sending) root.sendTarget = item.frame
        opacity: sending ? root.revealSend : 1
        transform: Translate { y: row.sending ? 0 : root.sendOffset }

        width: ListView.view.width - root.leftMargin - root.rightMargin
        sourceComponent: role === "thought" ? thought : role === "tool" || role === "group" || role === "report" ? chip : role === "note" ? note : bubble

        function openMenu(): bool {
            if (!item || role === "note" || role === "group" || role === "thought" || streaming || !mid)
                return false;
            root.menuRequested(item.frame, mid, true);
            return true;
        }

        Keys.onPressed: event => {
            if (root.menuKey(event)) {
                row.openMenu();
                event.accepted = true;
            }
        }

        MouseArea {
            readonly property Item frame: row.item ? row.item.frame ?? null : null

            visible: !!frame && row.role !== "group"
            x: frame ? frame.x : 0
            y: frame ? frame.y : 0
            z: 1
            width: frame ? frame.width : 0
            height: frame ? frame.height : 0
            acceptedButtons: Qt.RightButton
            onPressed: root.menuRequested(frame, row.mid, false)
        }

        Component {
            id: thought

            Item {
                id: block
                implicitHeight: savedBody.y + savedBody.height
                readonly property string key: root.sessionKey + ":" + row.mid
                readonly property bool expanded: !!root.expandedThoughts[key]
                function toggle(): void {
                    glide.stop();
                    if (!root.follow)
                        root.pageAnchor = { mid:row.mid, index:row.index, offset:row.y - root.contentY };
                    const next = Object.assign({}, root.expandedThoughts);
                    if (expanded) delete next[key];
                    else next[key] = true;
                    root.expandedThoughts = next;
                    root.settle();
                }
                StyledText {
                    id: header
                    objectName: "thoughtTag"
                    text: "Thought · " + row.thoughtDuration
                    height: 24
                    color: press.containsMouse || activeFocus ? Colors.fgSurface : Colors.inkDimmer
                    textFormat: Text.PlainText
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: text
                    Accessible.expandable: true
                    Accessible.expanded: block.expanded
                    Accessible.onPressAction: block.toggle()
                    Keys.onSpacePressed: block.toggle()
                    Keys.onReturnPressed: block.toggle()
                    Keys.onEnterPressed: block.toggle()
                    StyledText {
                        x: header.width + 5
                        height: 24
                        text: "›"
                        color: header.color
                        rotation: savedBody.reveal * 90
                        Accessible.ignored: true
                    }
                    MouseArea {
                        id: press
                        width: header.width + 24
                        height: 24
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: block.toggle()
                    }
                }
                ThoughtBody {
                    id: savedBody
                    heightLimit: root.thoughtHeightLimit
                    expanded: block.expanded
                    message: visible ? row.text : ""
                }
            }
        }

        Component {
            id: bubble

            MessageBubble {
                role: row.role
                fileTags: row.fileTags ? JSON.parse(row.fileTags) : []
                text: row.text
                streaming: row.streaming
                appendGeneration: row.appendGeneration
                author: State.modelLabel(root.modelInfo, P.parseModelRef(row.author), false)
                outlined: row.mid !== "" && row.mid === root.menuID
                onTyped: event => root.typed(event)
            }
        }

        Component {
            id: chip

            ToolChip {
                name: row.toolName || row.text
                toolState: row.toolState
                disclosure: row.role === "group"
                filled: row.role !== "report" && /^subagent( started:|$)/.test(row.toolName)
                linked: !!row.childID && root.agents.some(a => a.id === row.childID)
                onToggled: {
                    if (row.childID) root.childRequested(row.childID);
                    else root.toggleGroup(row.mid, row.index);
                }
                outlined: row.mid !== "" && row.mid === root.menuID
            }
        }

        Component {
            id: note

            StyledText {
                readonly property var switchedModel: row.text.startsWith("model: ") ? P.parseModelRef(row.text.slice(7)) : null
                role: "caption"
                caps: !switchedModel
                horizontalAlignment: Text.AlignHCenter
                text: switchedModel ? "Switched model to " + State.modelLabel(root.modelInfo, switchedModel, false) : row.text
                textFormat: Text.PlainText
                color: Colors.inkDimmer
            }
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: root.shown && root.count === 0 && !root.pendingRows.length
        width: parent.width - 64
        role: "body"
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        maximumLineCount: 4
        textFormat: Text.PlainText
        text: root.session ? "Ask anything.\n" + P.shortDir(root.session.directory, Opencode.home) : "No session open."
        color: Colors.inkDimmer
        tooltipWhenTruncated: false
    }
}
