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
    readonly property var agents: P.activeAgents(currentID,Opencode.parents,Opencode.runningIDs,jobs,Opencode.askers)
    property var jobs: []
    property var request: null
    signal picked(string sessionID)

    function update(info: var): void {
        if (!info?.id || !P.isSessionID(info.sessionID)) return;
        if (request) request.changed.add(info.id);
        const next = jobs.filter(j => j.id !== info.id);
        if (info.status === "running") {
            if (P.rootSession(info.sessionID,Opencode.parents) !== family) return;
            Opencode.noteJob(info);
            next.push(info);
        }
        if (next.length || jobs.length) jobs = next;
    }

    onFamilyChanged: {
        if (request?.cancel) request.cancel();
        jobs = [];
        request = null;
        if (!family) return;
        const read = request = {changed:new Set()};
        read.cancel = Opencode.listJobs(family, data => {
            if (request !== read) return;
            request = null;
            for (const job of data || []) {
                if (!job?.id || read.changed.has(job.id) || job.status !== "running") continue;
                Opencode.noteJob(job);
                jobs.push(job);
            }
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

    onAgentsChanged: if (!agents.length) open = false
    function show(fromHeader: bool): void {
        below = fromHeader;
        open = !!agents.length;
    }
    function choose(id: string): void {
        open = false;
        if (agents.some(a => a.id === id)) picked(id);
    }
    visible: open
    onOpenChanged: {
        if (open) box.takeFocus(root,true);
        else box.restoreFocus(true);
    }
    Keys.onPressed: event => box.navigate(event)
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: root.open = false
        onWheel: wheel => wheel.accepted = true
    }
    PanelMenu {
        id: box
        review: root.review
        entries: root.agents
        width: Math.min(410,root.header.width - 26)
        x: root.header.parent.x + (root.below ? root.header.width - width - 13 : 13)
        height: Math.min(410,Math.max(0,root.status.y-root.header.y-root.header.height),12+entries.length*40)
        y: root.header.parent.y + (root.below ? root.header.y + root.header.height - 5 : root.status.y - height)
        onDismissed: root.open = false
        onActivated: index => root.choose(entries[index].id)
        onCurrentChanged: if (current >= 0) list.positionViewAtIndex(current,ListView.Contain)
        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.open ? root.agents : []
            delegate: PanelRow {
                required property var modelData
                required property int index
                objectName: "agent-" + modelData.id
                width: list.width
                height: 40
                layoutPreset: PanelTheme.Menu
                intent: "openAgent"
                targetKey: modelData.id
                selected: box.current === index
                text: modelData.title
                note: modelData.agent
                trailingIcon: "chevron_right"
                Accessible.name: text + " " + note
                onTriggered: root.choose(modelData.id)
            }
        }
    }
}
