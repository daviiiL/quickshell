pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property string home
    readonly property alias snapshot: root._snapshot
    signal problem(string message)

    readonly property string _path: home.startsWith("/") ? home + "/.local/state/opencode/latest/tui/tabs.json" : ""
    property var _snapshot: null
    property var _base: null
    property var _pending: []
    property int _writing: 0
    property bool _settling: false
    property string _payload
    property bool _missing: false
    property bool _reading: true
    property bool _dirty: false

    on_PathChanged: {
        _base = null;
        _snapshot = null;
        _pending = [];
        _writing = 0;
        _settling = false;
        _missing = false;
        _reading = !!_path;
        _dirty = false;
        debounce.stop();
    }

    function _publish(): void {
        if (!_base)
            return;
        const state = JSON.parse(JSON.stringify(_base));
        for (const change of _pending) {
            let bucket = state.cwd[change.cwd];
            if (!bucket) {
                if (change.op !== "open")
                    continue;
                bucket = state.cwd[change.cwd] = {tabs: []};
            }
            const tab = bucket.tabs.find(t => t.sessionID === change.sessionID);
            if (change.op === "close")
                bucket.tabs = bucket.tabs.filter(t => t.sessionID !== change.sessionID);
            else if (change.op === "rename" && tab)
                tab.title = change.title;
            else if (change.op === "open" && !tab)
                bucket.tabs.push({sessionID: change.sessionID, title: change.title});
        }
        if (JSON.stringify(state) !== JSON.stringify(_snapshot))
            _snapshot = state;
    }

    function mutate(change): void {
        if (!_path || !change || typeof change.cwd !== "string" || !change.cwd.startsWith("/")
                || typeof change.sessionID !== "string" || !change.sessionID.trim()
                || !["open", "close", "rename"].includes(change.op)
                || (change.title != null && typeof change.title !== "string")
                || (change.op === "rename" && !change.title?.trim())) {
            problem("Invalid OpenCode tab mutation");
            return;
        }
        _pending = _pending.concat([JSON.parse(JSON.stringify(change))]);
        _publish();
        Qt.callLater(_flush);
    }

    function _flush(): void {
        if (_writing || writer.running || !_pending.length)
            return;
        _writing = _pending.length;
        _payload = JSON.stringify(_pending);
        writer.command = ["python3", "-I", Quickshell.shellPath("scripts/opencode-tabs.py"), _path];
        writer.stdinEnabled = true;
        writer.running = true;
    }

    function _reconcile(): void {
        if (_settling) {
            _pending = _pending.slice(_writing);
            _writing = 0;
            _settling = false;
            Qt.callLater(_flush);
        }
        _publish();
    }

    function _invalidate(): void {
        _dirty = true;
        debounce.restart();
    }

    function _reload(): void {
        if (!_path || _reading || !_dirty)
            return;
        _dirty = false;
        _reading = true;
        file.reload();
    }

    function _completed(error): void {
        _reading = false;
        if (!_path)
            return;
        if (_dirty) {
            if (!debounce.running)
                Qt.callLater(_reload);
            return;
        }
        if (error !== undefined) {
            if (error === FileViewError.FileNotFound) {
                _missing = true;
                _base = {global: {tabs: []}, cwd: {}};
            } else {
                problem("Cannot load OpenCode tabs");
            }
            _reconcile();
            return;
        }
        try {
            const state = JSON.parse(file.text());
            if (!state?.cwd || typeof state.cwd !== "object" || Array.isArray(state.cwd)
                    || ![state.global === undefined ? {tabs: []} : state.global, ...Object.values(state.cwd)].every(bucket =>
                        Array.isArray(bucket?.tabs)
                        && bucket.tabs.every(t => typeof t?.sessionID === "string" && t.sessionID.trim()
                            && (t.title == null || typeof t.title === "string"))))
                throw Error("Invalid tabs");
            _base = state;
            _missing = false;
        } catch (e) {
            problem("Cannot read OpenCode tabs");
        }
        _reconcile();
    }

    FileView {
        id: file
        path: root._path
        watchChanges: true
        printErrors: false
        onFileChanged: root._invalidate()
        onLoaded: root._completed(undefined)
        onLoadFailed: error => root._completed(error)
    }

    Timer {
        id: debounce
        interval: 50
        onTriggered: root._reload()
    }

    Timer {
        interval: 1500
        running: root._missing
        repeat: true
        onTriggered: if (!root._reading) root._invalidate()
    }

    function _finished(ok): void {
        if (_writing && !_settling) {
            _settling = true;
            _invalidate();
            if (!ok) {
                _reconcile();
                problem("Could not save OpenCode tabs");
            }
        }
        Qt.callLater(_flush);
    }

    Process {
        id: writer
        onStarted: {
            write(root._payload);
            stdinEnabled = false;
        }
        onExited: code => root._finished(code === 0)
        onRunningChanged: if (!running && !root._settling) root._finished(false)
    }
}
