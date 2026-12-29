pragma ComponentBehavior: Bound

import QtQuick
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

    readonly property var messages: visibleRows()
    function visibleRows(): var {
        const rows = session?.messages || [];
        return rows.some(row => row.inbox) ? rows.filter(row => !row.inbox) : rows;
    }
    readonly property int sessionKey: session ? session.key : 0
    readonly property bool shown: visible && Opencode.panelVisible
    property bool follow: true
    property bool pinning: false
    property real lastY: 0
    readonly property var motion: ({ away: 0, direction: 0, fromDrag: false, flickVelocity: 0 })
    property var synced: []
    property var syncedRevision: null
    property int syncedKey: 0
    property var pageAnchor: null
    property var earlierDemand: null
    property string menuID: ""

    signal typed(string text)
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

    function entry(m: var): var {
        return {
            mid: P.transcriptKey(m) || "",
            role: m.role,
            text: m.text || "",
            streaming: !!m.streaming,
            appendGeneration: P.appendGeneration(root.session, m),
            author: m.model || "",
            toolName: m.tool ? m.tool.summary || m.tool.name : "",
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
        if (shift && !follow)
            saveAnchor(shift);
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
        if (!shown || !model || !Follow.mayPin(root.follow, root.moving || root.dragging))
            return;
        root.pinning = true;
        root.forceLayout();
        if (shown && model)
            root.positionViewAtEnd();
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

    onSessionChanged: sync()
    onSessionKeyChanged: resume()
    Component.onCompleted: display()
    Component.onDestruction: cancelDemand()

    clip: true
    spacing: 14
    ListModel {
        id: entries
    }
    boundsBehavior: Flickable.StopAtBounds
    leftMargin: 16
    rightMargin: 16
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
    footer: Item {
        height: 10
    }

    onContentHeightChanged: settle()
    onHeightChanged: settle()
    onShownChanged: display()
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
    onMovementStarted: pageAnchor = null
    onFlickStarted: {
        if (motion.fromDrag && flickingVertically)
            motion.flickVelocity = verticalVelocity;
    }
    onMovementEnded: {
        resetMotion();
        settle();
    }
    onContentYChanged: if (!pointer.active) trackPosition()

    function trackPosition(): void {
        const rise = lastY - contentY;
        const userMoving = dragging || (motion.fromDrag ? flickingVertically : moving);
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

    WheelHandler {
        parent: root
        target: null
        blocking: false
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => root.input(event.pixelDelta.y || event.angleDelta.y, false)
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

        required property string mid
        required property string role
        required property string text
        required property bool streaming
        required property string appendGeneration
        required property string author
        required property string toolName
        required property string toolState

        width: ListView.view.width - root.leftMargin - root.rightMargin
        sourceComponent: role === "tool" ? chip : role === "note" ? note : bubble

        function openMenu(): bool {
            if (!item || role === "note" || streaming || !mid)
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

            visible: !!frame
            x: frame ? frame.x : 0
            y: frame ? frame.y : 0
            z: 1
            width: frame ? frame.width : 0
            height: frame ? frame.height : 0
            acceptedButtons: Qt.RightButton
            onPressed: root.menuRequested(frame, row.mid, false)
        }

        Component {
            id: bubble

            MessageBubble {
                role: row.role
                text: row.text
                streaming: row.streaming
                appendGeneration: row.appendGeneration
                author: State.modelLabel(root.modelInfo, P.parseModelRef(row.author), false)
                outlined: row.mid !== "" && row.mid === root.menuID
                onTyped: text => root.typed(text)
            }
        }

        Component {
            id: chip

            ToolChip {
                name: row.toolName || row.text
                toolState: row.toolState
                outlined: row.mid !== "" && row.mid === root.menuID
            }
        }

        Component {
            id: note

            StyledText {
                role: "caption"
                caps: true
                horizontalAlignment: Text.AlignHCenter
                text: row.text
                textFormat: Text.PlainText
                color: Colors.inkDimmer
            }
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: root.shown && root.count === 0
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
