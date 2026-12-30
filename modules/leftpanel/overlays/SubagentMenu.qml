pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import qs.services
import "../../../services/OpencodeProtocol.js" as P

Item {
    id: root

    required property Item review
    required property Item header
    required property Item status
    property bool open: false
    property bool below: true
    readonly property string currentID: Opencode.online ? Opencode.activeSession?.sessionID || "" : ""
    readonly property string family: Opencode._syncing ? "" : P.rootSession(currentID,Opencode.parents)
    readonly property string jobKey: family ? family + ":" + currentID : ""
    readonly property var agents: P.activeAgents(currentID,Opencode.parents,Opencode.runningIDs,jobs,Opencode.askers)
    readonly property var shells: P.activeShells(currentID,Opencode.parents,jobs,Opencode.askers)
    property string tab: "agents"
    readonly property var entries: tab === "shells" ? shells : agents
    readonly property int total: agents.length + shells.length
    property var jobs: []
    property var request: null
    readonly property bool ready: Opencode.online && !Opencode._syncing
    property bool settled: false
    property string viewed: ""
    property bool entered: false
    property bool resized: false
    property bool keyboardOpen: false
    property int closeDelay: 5000
    property string expanded: ""
    property string touched: ""
    readonly property var detail: expanded ? jobs.find(j => j.id === expanded) || null : null
    readonly property bool ticking: clock.running
    property real now: 0
    property real extra: 0
    signal picked(string sessionID)

    function update(info: var): void {
        if (!info?.id || !P.isSessionID(info.sessionID)) return;
        if (request) request.changed.add(info.id);
        const next = jobs.filter(j => j.id !== info.id);
        if (info.status === "running") {
            if (P.rootSession(info.sessionID,Opencode.parents) !== family
                    && (info.kind !== "shell" || Opencode.placed(info.sessionID))) return;
            Opencode.noteJob(info);
            next.push(info);
        }
        if (next.length || jobs.length) jobs = next;
    }

    onReadyChanged: if (!ready) settled = false
    onJobKeyChanged: {
        const previous = request;
        request = null;
        if (previous?.cancel) previous.cancel();
        jobs = [];
        expanded = "";
        if (!family) {
            settled = ready;
            viewed = "";
            return;
        }
        if (settled && viewed !== currentID) Opencode.refreshActive();
        settled = true;
        viewed = currentID;
        const read = request = {changed:new Set()};
        read.cancel = Opencode.listJobs(family, data => {
            if (request !== read) return;
            for (const job of data || []) {
                if (!job?.id || read.changed.has(job.id) || job.status !== "running") continue;
                Opencode.noteJob(job);
                if (request !== read) return;
                jobs.push(job);
            }
            request = null;
            jobsChanged();
        });
    }
    Component.onDestruction: if (request?.cancel) request.cancel()
    Connections {
        target: Opencode
        enabled: !!root.family
        function onEvent(ev: var): void {
            if (ev.type === "experimental.job.updated") root.update(ev.data?.info);
        }
    }

    onEntriesChanged: if (box.current >= entries.length) box.current = entries.length - 1
    onShellsChanged: if (expanded && !shells.some(s => s.id === expanded)) expanded = ""
    onExpandedChanged: {
        if (!expanded) extra = 0;
        const index = entries.findIndex(e => e.id === expanded);
        if (index >= 0) Qt.callLater(() => list.positionViewAtIndex(index,ListView.Contain));
    }
    function show(fromHeader: bool, keyboard: bool): void {
        below = fromHeader;
        keyboardOpen = keyboard;
        tab = agents.length ? "agents" : "shells";
        open = fromHeader || total > 0;
    }
    function pick(name: string, keyboard: bool): void {
        if (tab === name) return;
        tab = name;
        expanded = "";
        touched = "";
        box.current = keyboard && entries.length ? 0 : -1;
    }
    function choose(id: string): void {
        if (shells.some(s => s.id === id)) {
            now = Date.now();
            expanded = expanded === id ? "" : id;
            return;
        }
        open = false;
        if (agents.some(a => a.id === id)) picked(id);
    }
    visible: open
    onOpenChanged: {
        grace.stop();
        entered = open && hover.hovered;
        expanded = "";
        touched = "";
        resized = false;
        if (open) box.takeFocus(root,keyboardOpen);
        else box.restoreFocus(true);
    }
    onVisibleChanged: if (!visible) grace.stop()
    Timer {
        id: clock
        interval: 1000
        repeat: true
        running: root.open && root.visible && !!root.detail
        onTriggered: root.now = Date.now()
    }
    Timer {
        id: grace
        interval: root.closeDelay
        onTriggered: if (root.entered && !hover.hovered) root.open = false
    }
    Keys.enabled: open
    Keys.onPressed: event => {
        if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) {
            const pane = list.itemAtIndex(entries.findIndex(e => e.id === expanded))?.pane;
            if (pane?.interactive) {
                const step = event.key === Qt.Key_PageUp ? -pane.height : pane.height;
                pane.contentY = Math.max(0,Math.min(pane.contentHeight - pane.height,pane.contentY + step));
            }
            event.accepted = true;
            return;
        }
        if (event.key !== Qt.Key_Left && event.key !== Qt.Key_Right) {
            const at = box.current < 0 && touched ? entries.findIndex(e => e.id === touched) : -1;
            if (at >= 0 && [Qt.Key_Return,Qt.Key_Enter,Qt.Key_Space,Qt.Key_Up,Qt.Key_Down,Qt.Key_Tab,Qt.Key_Backtab].includes(event.key))
                box.current = at;
            return box.navigate(event);
        }
        pick(tab === "agents" ? "shells" : "agents",true);
        event.accepted = true;
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: root.open = false
        onWheel: wheel => wheel.accepted = true
    }
    PanelMenu {
        id: box
        review: root.review
        entries: root.entries
        width: Math.min(410,root.header.width - 26)
        x: root.header.parent.x + (root.below ? root.header.width - width - 13 : 13)
        height: Math.min(410,Math.max(0,root.status.y-root.header.y-root.header.height),16+tabs.height+Math.max(1,entries.length)*40+root.extra)
        y: root.header.parent.y + (root.below ? root.header.y + root.header.height - 5 : root.status.y - height)
        onDismissed: root.open = false
        onActivated: index => root.choose(entries[index].id)
        onCurrentChanged: if (current >= 0) list.positionViewAtIndex(current,ListView.Contain)
        onHeightChanged: root.resized = root.open
        HoverHandler {
            id: hover
            onPointChanged: if (hovered) root.resized = false
            onHoveredChanged: {
                if (!root.open || !root.visible) return;
                if (hovered) {
                    root.entered = true;
                    grace.stop();
                } else if (root.resized) {
                    root.entered = root.resized = false;
                } else if (root.entered) grace.restart();
            }
        }
        Row {
            id: tabs
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 6
            spacing: 4
            PanelLabelButton {
                objectName: "agentsTab"
                layoutPreset: PanelTheme.Menu
                intent: "agentMenuTab"
                targetKey: "agents"
                selected: root.tab === targetKey
                text: "Agents " + root.agents.length
                Accessible.role: Accessible.PageTab
                Accessible.name: "Agents, " + root.agents.length
                Accessible.selected: selected
                onTriggered: root.pick(targetKey,false)
            }
            PanelLabelButton {
                objectName: "shellsTab"
                layoutPreset: PanelTheme.Menu
                intent: "agentMenuTab"
                targetKey: "shells"
                selected: root.tab === targetKey
                text: "Shells " + root.shells.length
                Accessible.role: Accessible.PageTab
                Accessible.name: "Shells, " + root.shells.length
                Accessible.selected: selected
                onTriggered: root.pick(targetKey,false)
            }
        }
        PanelHint {
            objectName: "agentMenuEmpty"
            anchors.centerIn: list
            visible: root.open && !root.entries.length
            role: "caption"
            text: root.tab === "shells" ? "No running shells" : "No active agents"
        }
        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: 6
            anchors.topMargin: 10 + tabs.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.open ? root.entries : []
            delegate: Item {
                id: entry
                required property var modelData
                required property int index
                readonly property bool unfolded: !!modelData.shell && root.expanded === modelData.id
                readonly property real room: unfolded ? info.height + 8 : 0
                readonly property Flickable pane: scroller
                width: list.width
                height: 40 + room
                onRoomChanged: if (unfolded) root.extra = room
                Component.onCompleted: if (unfolded) root.extra = room
                PanelRow {
                    objectName: (entry.modelData.shell ? "shell-" : "agent-") + entry.modelData.id
                    width: parent.width
                    height: 40
                    layoutPreset: PanelTheme.Menu
                    intent: entry.modelData.shell ? "shellJob" : "openAgent"
                    icon: entry.modelData.shell ? "terminal" : ""
                    targetKey: entry.modelData.id
                    selected: box.current === entry.index
                    text: entry.modelData.title
                    note: entry.modelData.agent
                    noteLimit: entry.modelData.shell ? width * 0.4 : Number.POSITIVE_INFINITY
                    trailingIcon: !entry.modelData.shell ? "chevron_right" : entry.unfolded ? "expand_less" : "expand_more"
                    Accessible.name: text + " " + note + (!entry.modelData.shell ? "" : entry.unfolded ? ", expanded" : ", collapsed")
                    onTriggered: {
                        if (box.current >= 0) box.current = entry.index;
                        else root.touched = entry.modelData.id;
                        root.choose(entry.modelData.id);
                    }
                }
                Column {
                    id: info
                    objectName: "shellDetail-" + entry.modelData.id
                    visible: entry.unfolded
                    x: 12
                    y: 42
                    width: parent.width - 24
                    spacing: 2
                    PanelHint {
                        objectName: "shellStatus-" + entry.modelData.id
                        width: parent.width
                        role: "caption"
                        theme: PanelTheme.Default
                        text: {
                            const label = entry.unfolded ? P.elapsedLabel(root.now - root.detail?.time?.started) : "";
                            return label ? "Running · " + label : "Running";
                        }
                    }
                    Flickable {
                        id: scroller
                        width: parent.width
                        height: Math.min(contentHeight,command.roleMetrics.lineHeight * 5)
                        contentHeight: command.height
                        interactive: contentHeight > height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        PanelHint {
                            id: command
                            objectName: "shellCommand-" + entry.modelData.id
                            width: parent.width
                            role: "caption"
                            theme: PanelTheme.Default
                            wrapMode: Text.WrapAnywhere
                            elide: Text.ElideNone
                            maximumLineCount: 10000
                            verticalAlignment: Text.AlignTop
                            tooltipWhenTruncated: false
                            text: entry.unfolded ? root.detail?.command || entry.modelData.title : ""
                        }
                    }
                    PanelHint {
                        objectName: "shellOwner-" + entry.modelData.id
                        width: parent.width
                        role: "caption"
                        text: "Owner: " + entry.modelData.agent
                    }
                    PanelHint {
                        objectName: "shellID-" + entry.modelData.id
                        width: parent.width
                        role: "caption"
                        text: "ID: " + (entry.unfolded && root.detail?.shellID || entry.modelData.id)
                    }
                }
            }
        }
    }
}
