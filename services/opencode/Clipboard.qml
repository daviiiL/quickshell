pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    required property bool shown
    property string _payload: ""
    property var _done: null
    property var _queued: []
    property bool _pending: false
    property int _run: 0
    property bool _ok: false
    property var reader: null
    property bool _saving: false
    property bool _cancelled: false

    function discard(paths: var): void {
        if (paths.length)
            Quickshell.execDetached(["python3", "-I", Quickshell.shellPath("scripts/opencode-attachments.py"), "--discard"].concat(paths));
    }

    function readFiles(urls: var, done: var, save = false): bool {
        if (!shown || reader || _saving || paste.running) return false;
        reader = done;
        _saving = save;
        _cancelled = false;
        paste.command = ["timeout", "8", "python3", "-I", Quickshell.shellPath("scripts/opencode-attachments.py")].concat(save ? ["--save"] : [], urls);
        paste.running = true;
        return true;
    }

    Process {
        id: paste
        stdout: StdioCollector {
            onStreamFinished: {
                const done = root.reader, cancelled = root._cancelled;
                root.reader = null;
                root._cancelled = false;
                root._saving = false;
                let result;
                try { result = JSON.parse(text); }
                catch (e) { result = {error:"Could not read the attachment"}; }
                if (cancelled) {
                    const owned = Array.isArray(result?.files) ? result.files.filter(f => f?.owned && typeof f.uri === "string") : [];
                    root.discard(owned.map(f => decodeURIComponent(f.uri.replace(/^file:\/\//, ""))));
                } else if (done) done(result);
            }
        }
    }

    onShownChanged: {
        if (!shown) {
            if (reader) reader({});
            reader = null;
            if (_saving) _cancelled = true;
            else paste.running = false;
            _queued = [];
            _done = null;
        }
    }

    function copy(text: string, done: var): void {
        if (!shown)
            return;
        if (!text || _queued.length >= 8) {
            if (done)
                done(false);
            return;
        }
        if (_pending)
            _queued.push({ text: text, done: done });
        else
            _start(text, done);
    }

    function _start(text: string, done: var): void {
        _run++;
        _ok = false;
        _payload = text;
        _done = done;
        _pending = true;
        proc.stdinEnabled = true;
        proc.running = true;
    }

    function _finish(run: int): void {
        if (!_pending || run !== _run || proc.running)
            return;
        const done = _done;
        _done = null;
        _payload = "";
        try {
            if (done)
                done(_ok);
        } finally {
            _pending = false;
            const next = _queued.shift();
            if (next && shown)
                _start(next.text, next.done);
        }
    }

    Process {
        id: proc

        command: ["sh", "-c", "exec timeout -k 1 3 wl-copy"]
        onStarted: {
            proc.write(root._payload);
            proc.stdinEnabled = false;
        }
        onExited: exitCode => {
            root._ok = exitCode === 0;
            Qt.callLater(root._finish, root._run);
        }
        onRunningChanged: if (!running) Qt.callLater(root._finish, root._run)
    }
}
