pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P

Item {
    id: root

    property string error: ""
    property var queue: []
    property var job: null
    property bool busy: false
    property bool hadConnection: false

    signal done()

    function open(): void {
        const s = Opencode.activeSession;
        root.cancel();
        root.hadConnection = Opencode.online;
        const preferred = P.normalizeDir(Preferences.opencodeDefaultDir, Opencode.home);
        const current = s && s.directory ? s.directory : Opencode.home;
        field.text = P.shortDir(preferred.ok ? preferred.path : current, Opencode.home);
        root.error = "";
        Opencode.refreshLists();
        typing.stop();
        root.look(field.text, false, true);
        field.focusField(true);
    }

    function cancel(): void {
        typing.stop();
        Opencode.clearDirectoryHistory();
        root.queue = [];
        root.abandon();
    }

    function cancelLookup(): void {
        root.queue = root.queue.filter(j => j.create);
        if (root.job && !root.job.create)
            root.abandon();
    }

    function abandon(): var {
        const job = root.job;
        root.job = null;
        timeout.stop();
        if (root.busy)
            check.signal(9);
        return job;
    }

    function look(input: string, create: bool, typed: bool): void {
        const dir = P.normalizeDir(input, Opencode.home);
        if (!dir.ok) {
            if (create)
                root.error = dir.error;
            return;
        }
        if (create && root.job && !root.job.create)
            root.abandon();
        root.queue = root.queue.filter(j => j.create).concat([{ path: dir.path, real: "", create: create, typed: typed }]);
        root.next();
    }

    function next(): void {
        if (root.busy || root.job || !root.queue.length)
            return;
        const rest = root.queue.slice();
        root.job = rest.shift();
        root.queue = rest;
        timeout.restart();
        root.run(["realpath", "-e", "--", root.job.path]);
    }

    function run(command: var): void {
        root.busy = true;
        check.command = command;
        check.running = true;
    }

    function stepped(ok: bool): void {
        const job = root.job;
        if (job && ok && !job.real) {
            job.real = found.text.replace(/\n$/, "");
            root.run(["test", "-d", job.real]);
            return;
        }
        if (job)
            root.checked(root.abandon(), ok);
        root.next();
    }

    function checked(job: var, exists: bool): void {
        const now = P.normalizeDir(field.text, Opencode.home);
        if (job.typed && !(now.ok && now.path === job.path))
            return;
        if (!job.create)
            Opencode.loadHistory(exists ? job.real : "");
        else if (!exists)
            root.error = "Not a directory";
        else {
            Opencode.newSession(job.real);
            root.done();
        }
    }

    function age(ms: real): string {
        const minutes = Math.floor((Date.now() - ms) / 60000);
        if (!ms || minutes < 1)
            return ms ? "just now" : "";
        if (minutes < 60)
            return minutes + " min ago";
        if (minutes < 1440)
            return Math.floor(minutes / 60) + " h ago";
        return Math.floor(minutes / 1440) + " d ago";
    }

    onVisibleChanged: if (!visible) cancel()

    Connections {
        target: Opencode
        enabled: root.visible

        function onConnectionChanged(): void {
            if (root.hadConnection && Opencode.connection === "connecting") {
                root.cancelLookup();
                return;
            }
            const online = Opencode.connection === "online";
            if (root.hadConnection && online && !typing.running && !root.job && !root.queue.length)
                root.look(field.text, false, true);
            root.hadConnection = online;
        }
    }

    Process {
        id: check

        stdout: StdioCollector {
            id: found
        }

        onExited: (exitCode, exitStatus) => {
            root.busy = false;
            root.stepped(exitCode === 0);
        }
    }

    Timer {
        id: timeout
        interval: 3000
        onTriggered: {
            const job = root.abandon();
            if (job)
                root.checked(job, false);
        }
    }

    Timer {
        id: typing
        interval: 300
        onTriggered: if (root.visible) root.look(field.text, false, true)
    }

    PickerField {
        id: field
        heading: "New session"
        theme: root.error ? PanelTheme.Alert : PanelTheme.Default
        onTextChanged: {
            root.error = "";
            if (root.visible) {
                Opencode.clearDirectoryHistory();
                root.cancelLookup();
                typing.restart();
            }
        }
        onAccepted: root.look(text, true, true)
    }

    PanelHint {
        id: errorLine
        anchors {
            top: field.bottom
            left: field.left
            right: field.right
            topMargin: 4
        }
        height: Math.max(16, implicitHeight)
        role: "caption"
        text: root.error
        theme: PanelTheme.Alert
    }

    Flickable {
        anchors {
            top: errorLine.bottom
            bottom: parent.bottom
            left: parent.left
            right: parent.right
        }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentHeight: lists.height + 16

        Column {
            id: lists
            x: 10
            width: parent.width - 20

            PickerSection {
                topPadding: 4
                text: "Recent"
            }

            Repeater {
                model: Opencode.recentDirs

                PanelRow {
                    intent: "directory"
                    targetKey: modelData.directory
                    required property var modelData
                    width: lists.width
                    icon: "folder"
                    text: P.shortDir(modelData.directory, Opencode.home)
                    note: modelData.vcs ? "git" : ""
                    onTriggered: root.look(modelData.directory, true, false)
                }
            }

            PanelHint {
                x: 8
                width: parent.width - 16
                height: Math.max(32, implicitHeight)
                visible: Opencode.recentDirs.length === 0
                text: "No recent directories"
            }

            PickerSection {
                text: "History in this directory"
            }

            Repeater {
                model: Opencode.history

                PanelRow {
                    intent: "session"
                    targetKey: modelData.sessionID
                    required property var modelData
                    width: lists.width
                    icon: "history"
                    text: P.sessionLabel(modelData)
                    note: modelData.open ? "open" : root.age(modelData.updated)
                    onTriggered: {
                        const id = modelData.sessionID;
                        if (!root.visible || !Opencode.online || !Opencode.history.some(h => h.sessionID === id))
                            return;
                        Opencode.openSession(id);
                        root.done();
                    }
                }
            }

            PanelHint {
                x: 8
                width: parent.width - 16
                height: Math.max(32, implicitHeight)
                visible: Opencode.history.length === 0
                text: "No earlier sessions here"
            }
        }
    }
}
