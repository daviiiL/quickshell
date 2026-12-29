pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "Api.js" as Api

Scope {
    id: root

    required property var link
    required property string directory
    readonly property bool running: _stage !== ""
    readonly property bool _wanted: link.wanted

    property string _stage: ""
    property string _sessionID: ""
    property string _path: ""
    property string _part: ""
    property int _number: 1
    readonly property string _out: _number === 1 ? _path : _path.replace(/\.json$/, "") + " (" + _number + ").json"
    property bool _cancelled: false
    property bool _deferred: false
    property string _reason: ""
    property string _saved: ""

    signal done(string path)
    signal failed(string reason)

    readonly property string _checkMove: 'if [ ! -e "$1" ] && [ ! -L "$1" ]; then\n'
        + '    [ "$3" = 0 ] && [ -f "$2" ] && [ ! -L "$2" ] && printf saved\n'
        + 'elif [ -e "$2" ] || [ -L "$2" ]; then printf occupied; fi'

    on_WantedChanged: {
        if (!_wanted) {
            cancel();
        } else if (_deferred) {
            _deferred = false;
            file.running = true;
        }
    }

    function start(sessionID: string, path: string): bool {
        if (!link.wanted || running || !sessionID || !path)
            return false;
        _sessionID = sessionID;
        _path = path;
        _number = 1;
        _cancelled = false;
        _run("mkdir", ["mkdir", "-p", "-m", "700", "--", directory]);
        return true;
    }

    function _download(part: string): void {
        _part = part;
        if (_cancelled || !link.wanted) {
            _cleanup("", "");
            return;
        }
        _stage = "download";
        curl.command = ["curl", "--config", "-", "-o", _part, "-w", "%{http_code}"];
        curl.stdinEnabled = true;
        curl.running = true;
    }

    function _run(stage: string, command: var): void {
        _stage = stage;
        file.command = command;
        if (link.wanted)
            file.running = true;
        else
            _deferred = true;
    }

    function _publish(): void {
        _run("publish", ["ln", "-T", "--", _part, _out]);
    }

    function _cleanup(reason: string, saved: string): void {
        _reason = reason;
        _saved = saved;
        _run("cleanup", ["rm", "-f", "--", _part]);
    }

    function _complete(reason: string, saved: string): void {
        _part = "";
        _stage = "";
        if (reason)
            failed(reason);
        else if (saved)
            done(saved);
    }

    function _why(exitCode: int, status: string): string {
        if (exitCode === 22 && /^[1-5][0-9][0-9]$/.test(status))
            return "the server answered " + status;
        if (exitCode === 23)
            return "could not write file";
        if (exitCode === 28)
            return "the server took too long";
        if (exitCode === 2 || exitCode === 7)
            return "the server is not running";
        return "the download failed";
    }

    function cancel(): void {
        if (_stage !== "mkdir" && _stage !== "prepare" && _stage !== "download")
            return;
        _cancelled = true;
        if (_stage === "download")
            curl.running = false;
    }

    Process {
        id: file

        stdout: StdioCollector {
            id: named
        }
        stderr: StdioCollector {}

        onExited: (exitCode, exitStatus) => {
            const stage = root._stage;
            const error = "could not write file";
            if (stage === "mkdir") {
                if (exitCode !== 0 || root._cancelled)
                    root._complete(root._cancelled ? "" : error, "");
                else
                    root._run("prepare", ["mktemp", "--", root.directory + "/.opencode-XXXXXXXXXX.part"]);
            } else if (stage === "prepare") {
                if (exitCode !== 0 || !named.text)
                    root._complete(root._cancelled ? "" : error, "");
                else
                    root._download(named.text.replace(/\n$/, ""));
            } else if (stage === "publish") {
                if (exitCode === 0)
                    root._cleanup("", root._out);
                else
                    root._run("move", ["mv", "-nT", "--", root._part, root._out]);
            } else if (stage === "move") {
                root._run("check", ["sh", "-c", root._checkMove, "sh", root._part, root._out, String(exitCode)]);
            } else if (stage === "check") {
                if (named.text === "saved") {
                    root._complete("", root._out);
                } else if (named.text === "occupied") {
                    root._number++;
                    root._publish();
                } else {
                    root._cleanup(error, "");
                }
            } else if (stage === "cleanup") {
                root._complete(root._reason, root._saved);
            }
        }
    }

    Process {
        id: curl
        stdinEnabled: true

        stdout: StdioCollector {
            id: answer
        }

        onStarted: {
            if (root._cancelled || !root.link.wanted) {
                curl.running = false;
                return;
            }
            curl.write(root.link.curlConfig(Api.exportPath(root._sessionID))
                + "noproxy = \"*\"\nconnect-timeout = 5\nmax-time = 120\nfail\nsilent\n");
            curl.stdinEnabled = false;
        }

        onExited: (exitCode, exitStatus) => {
            if (root._cancelled || !root.link.wanted)
                root._cleanup("", "");
            else if (exitCode === 0)
                root._publish();
            else
                root._cleanup(root._why(exitCode, answer.text.trim()), "");
        }
    }
}
