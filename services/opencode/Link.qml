pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../OpencodeProtocol.js" as P
import "Api.js" as Api

Scope {
    id: root

    required property bool wanted
    property string connection: "off"
    property string errorText: ""
    property string serverVersion: ""
    property int eventCount: 0
    readonly property string home: Quickshell.env("HOME") || ""

    signal event(var ev)
    signal reconnected()

    readonly property var _backoff: [1000, 2000, 4000]
    property string _url: ""
    property string _password: ""
    property int _failures: 0
    property int _attempt: 0
    property bool _allowStart: false
    property bool _killing: false
    property bool _stoppingStarter: false
    property bool _everConnected: false
    property var _reads: []
    property int generation: 0
    property int _streamGeneration: -1

    onWantedChanged: {
        if (!wanted)
            _stop();
        else
            _show();
    }

    function retry(): void {
        if (!wanted)
            return;
        _stop();
        _show();
    }

    function _show(): void {
        _allowStart = true;
        _begin();
    }

    function syncFailed(text: string): void {
        if (!wanted)
            return;
        _stop();
        errorText = text;
        connection = "error";
    }

    function readModels(done: var): var {
        if (wanted && (connection !== "online" || !_url))
            return null;
        try {
            if (!wanted && !_readService())
                return null;
            return _send("GET", Api.models, null, (status, data) => {
                done(status === 200 && Array.isArray(data) ? P.groupModels(data, []) : null);
            });
        } finally {
            if (!wanted) {
                _url = "";
                _password = "";
            }
        }
    }

    function request(method: string, path: string, body: var, cb: var): var {
        return _request(method, path, body, cb, null);
    }

    function getIf(path: string, canSend: var, cb: var): var {
        return _request("GET", path, null, cb, canSend);
    }

    function _request(method: string, path: string, body: var, cb: var, canSend: var): var {
        const gen = generation;
        if (!wanted || connection !== "online")
            return null;
        if ((!_url && !_readService()) || (canSend && !canSend())) {
            if (cb)
                Qt.callLater(() => {
                    if (method !== "GET" || (wanted && gen === generation))
                        cb(false, null, 0, null, false);
                });
            return null;
        }
        const finish = (status, data, cursor) => {
            if (cb)
                cb(status >= 200 && status < 300, data, status, cursor);
        };
        const url = _url, password = _password;
        let retryCancel;
        const cancel = _panelSend(method, path, body, (status, data, cursor) => {
            const refreshed = gen === generation && (status === 401 || status === 0) && _readService();
            if (refreshed && method === "GET" && (status === 401 || _url !== url || _password !== password)
                    && (!canSend || canSend()))
                retryCancel = _panelSend(method, path, body, finish);
            else
                finish(status, data, cursor);
        });
        return method === "GET" ? () => (retryCancel || cancel)() : null;
    }

    function curlConfig(path: string): string {
        if (!wanted || !_readService())
            return "";
        return "user = " + _quoted("opencode:" + _password) + "\n" + "url = " + _quoted(_url + path) + "\n";
    }

    function _panelSend(method: string, path: string, body: var, done: var): var {
        const gen = generation;
        if (method !== "GET") {
            _send(method, path, body, done);
            return null;
        }
        let cancel;
        const remove = () => {
            const at = _reads.indexOf(cancel);
            if (at < 0)
                return false;
            _reads.splice(at, 1);
            return true;
        };
        const abort = _send(method, path, body, (status, data, cursor) => {
            if (gen !== generation || !remove())
                return;
            done(status, data, cursor);
        });
        cancel = () => {
            if (remove())
                abort();
        };
        _reads.push(cancel);
        return cancel;
    }

    function _send(method: string, path: string, body: var, done: var): var {
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            xhr.onreadystatechange = null;
            let data = null;
            try {
                data = JSON.parse(xhr.responseText);
            } catch (e) {
                data = null;
            }
            const wrapped = data !== null && typeof data === "object" && !Array.isArray(data) && data.data !== undefined;
            done(xhr.status, wrapped ? data.data : data, wrapped && data.cursor !== undefined ? data.cursor : null);
        };
        xhr.open(method, _url + path);
        xhr.setRequestHeader("Authorization", "Basic " + _base64("opencode:" + _password));
        if (body === undefined || body === null) {
            xhr.send();
        } else {
            xhr.setRequestHeader("Content-Type", "application/json");
            xhr.send(JSON.stringify(body));
        }
        return () => {
            xhr.onreadystatechange = null;
            xhr.abort();
        };
    }

    function _cancelReads(): void {
        generation++;
        _reads.slice().forEach(cancel => cancel());
    }

    function _readService(): bool {
        _url = "";
        _password = "";
        serviceFile.reload();
        try {
            const info = JSON.parse(serviceFile.text());
            if (typeof info.url === "string" && typeof info.password === "string") {
                _url = info.url.replace(/\/+$/, "");
                _password = info.password;
            }
        } catch (e) {}
        return _url !== "";
    }

    function _begin(): void {
        if (!wanted || _killing || _stoppingStarter)
            return;
        retryTimer.stop();
        errorText = "";
        if (_readService())
            _probe();
        else if (_allowStart)
            _startService();
        else
            _fail("Cannot reach the OpenCode server");
    }

    function _startService(): void {
        _allowStart = false;
        _attempt++;
        connection = "starting";
        startTimeout.restart();
        if (!starter.running)
            starter.running = true;
    }

    function _probe(): void {
        const attempt = ++_attempt;
        connection = "connecting";
        watchdog.restart();
        _panelSend("GET", Api.info, null, (status, data) => {
            if (attempt !== _attempt || !wanted)
                return;
            if (status >= 200 && status < 300) {
                _allowStart = false;
                serverVersion = data && typeof data.version === "string" ? data.version : "";
                _openStream();
            } else if (status === 0 && _allowStart) {
                watchdog.stop();
                _startService();
            } else {
                _fail("Cannot reach the OpenCode server");
            }
        });
    }

    function _openStream(): void {
        if (stream.running) {
            _killing = true;
            stream.running = false;
            return;
        }
        _streamGeneration = generation;
        stream.stdinEnabled = true;
        stream.running = true;
    }

    function _base64(s: string): string {
        const table = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        const utf8 = unescape(encodeURIComponent(s));
        let out = "";
        for (let i = 0; i < utf8.length; i += 3) {
            const b1 = utf8.charCodeAt(i), b2 = utf8.charCodeAt(i + 1), b3 = utf8.charCodeAt(i + 2);
            out += table.charAt(b1 >> 2) + table.charAt(((b1 & 3) << 4) | (b2 >> 4))
                + (isNaN(b2) ? "=" : table.charAt(((b2 & 15) << 2) | (b3 >> 6)))
                + (isNaN(b3) ? "=" : table.charAt(b3 & 63));
        }
        return out;
    }

    function _quoted(s: string): string {
        return '"' + s.replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n").replace(/\r/g, "\\r").replace(/\t/g, "\\t") + '"';
    }

    function _onLine(line: string): void {
        if (!wanted || _killing || _streamGeneration !== generation)
            return;
        liveness.restart();
        const ev = P.parseSseLine(line.trim());
        if (!ev)
            return;
        eventCount++;
        if (ev.type === "server.connected") {
            watchdog.stop();
            _failures = 0;
            errorText = "";
            connection = "online";
            const again = _everConnected;
            _everConnected = true;
            event(ev);
            if (again)
                reconnected();
            return;
        }
        event(ev);
    }

    function _disconnect(reconnecting: bool): void {
        _attempt++;
        _allowStart = false;
        _cancelReads();
        connection = reconnecting && wanted ? "connecting" : "off";
        watchdog.stop();
        liveness.stop();
        startTimeout.stop();
    }

    function _fail(text: string): void {
        _disconnect(true);
        if (!wanted)
            return;
        if (_failures >= _backoff.length) {
            errorText = text;
            connection = "error";
            return;
        }
        retryTimer.interval = _backoff[_failures++];
        retryTimer.restart();
    }

    function _stop(): void {
        _disconnect(false);
        _url = "";
        _password = "";
        _failures = 0;
        retryTimer.stop();
        if (starter.running) {
            _stoppingStarter = true;
            starter.signal(9);
        }
        if (stream.running) {
            _killing = true;
            stream.running = false;
        }
        errorText = "";
    }

    FileView {
        id: serviceFile
        path: root.home + "/.local/state/opencode/service.json"
        blockAllReads: true
        preload: false
        watchChanges: false
        printErrors: false
    }

    Process {
        id: starter
        command: ["sh", "-c", "command -v opencode >/dev/null 2>&1 || exit 127; exec opencode service start >/dev/null 2>&1"]

        onExited: (exitCode, exitStatus) => {
            if (root._stoppingStarter) {
                root._stoppingStarter = false;
                if (root.wanted)
                    root._begin();
                return;
            }
            if (!root.wanted || root.connection !== "starting")
                return;
            startTimeout.stop();
            if (exitCode === 127) {
                root._attempt++;
                root.errorText = "OpenCode is not installed";
                root.connection = "error";
            } else if (exitCode === 0 && root._readService()) {
                root._probe();
            } else {
                root._fail("Could not start the OpenCode server");
            }
        }
    }

    Process {
        id: stream
        command: ["curl", "-sN", "--config", "-"]
        stdinEnabled: true

        stdout: SplitParser {
            onRead: line => root._onLine(line)
        }

        onStarted: {
            if (!root.wanted || root._killing) {
                stream.running = false;
                return;
            }
            stream.write("user = " + root._quoted("opencode:" + root._password) + "\n"
                + "url = " + root._quoted(root._url + Api.events(P.EVENT_TYPES)) + "\n"
                + "noproxy = \"*\"\n"
                + "connect-timeout = 5\n");
            stream.stdinEnabled = false;
        }

        onExited: (exitCode, exitStatus) => {
            if (root._killing) {
                root._killing = false;
                if (root.wanted && root.connection !== "error")
                    root._begin();
                return;
            }
            root._fail("Lost the connection to the OpenCode server");
        }
    }

    Timer {
        id: retryTimer
        onTriggered: root._begin()
    }

    Timer {
        id: watchdog
        interval: 10000
        onTriggered: {
            if (stream.running)
                stream.running = false;
            else
                root._fail("The OpenCode server did not answer");
        }
    }

    Timer {
        id: startTimeout
        interval: 20000
        onTriggered: {
            starter.running = false;
            root._fail("Could not start the OpenCode server");
        }
    }

    Timer {
        id: liveness
        interval: 40000
        onTriggered: {
            if (root.connection === "online" && stream.running)
                stream.running = false;
        }
    }
}
