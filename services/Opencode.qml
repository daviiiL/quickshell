pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services.opencode
import "OpencodeProtocol.js" as P
import "opencode/Api.js" as Api
import "../common/Markdown.js" as Markdown

Singleton {
    id: root

    readonly property string connection: link.connection
    readonly property string errorText: link.errorText
    readonly property string serverVersion: link.serverVersion
    readonly property string home: Quickshell.env("HOME") || ""

    property bool panelVisible: false
    readonly property bool wanted: panelVisible
    readonly property bool online: panelVisible && connection === "online"

    property var sessions: []
    readonly property var _selectedDirs: Object.keys(_cwds).sort((a,b) => _cwds[b] - _cwds[a])
    readonly property var railSessions: {
        const waiting = new Map();
        for (const s of sessions) {
            if (!s.permission && !s.form)
                continue;
            const id = _rootID(s);
            if (id && (id === s.sessionID || !waiting.has(id)))
                waiting.set(id,s.key);
        }
        return _railRoots.map(s => waiting.has(s.sessionID)
            ? Object.assign({},s,{ attentionKey: waiting.get(s.sessionID) }) : s);
    }
    readonly property var _railRoots: {
        if (!sharedTabs.snapshot || _migrating)
            return sessions.filter(s => !s.restoring && !s.parentID && !parents[s.sessionID]);
        const list = [];
        const loaded = new Map(sessions.filter(s => s.sessionID).map(s => [s.sessionID,s]));
        for (const bucket of _selectedDirs) {
            for (const entry of _bucketTabs(bucket)) {
                const s = loaded.get(entry.sessionID);
                if (s && !s.restoring && !s.parentID && !parents[s.sessionID]) {
                    list.push(Object.assign({}, s, { bucket, title: s.title || entry.title || "" }));
                    loaded.delete(entry.sessionID);
                }
            }
            for (const s of sessions)
                if (!s.sessionID && s.directory === bucket)
                    list.push(Object.assign({}, s, { bucket }));
        }
        return list;
    }
    readonly property int activeIndex: P.indexOfKey(sessions, _activeKey)
    readonly property var activeSession: sessions[activeIndex] ?? null
    readonly property var viewTarget: online && !_syncing && !_recovery && !loadingHistory && activeSession?.confirmed
        && !activeSession.refreshFailed && activeSession.sessionID && !activeSession.parentID && !parents[activeSession.sessionID]
        ? activeSession : null
    property var _viewRequests: ({})
    readonly property bool loadingHistory: {
        const load = _messageLoads[activeSession?.sessionID];
        return online && !!load?.open && !load.earlier;
    }
    readonly property bool anyBusy: sessions.some(s => P.isBusy(s.status))
    readonly property bool attention: sessions.some(s => !!(s.permission || s.form))
    readonly property bool detached: Preferences.opencodeDetached
    readonly property bool dockPinned: Preferences.opencodeReservation && Preferences.opencodeDockPinned
    property var models: []
    property var recentDirs: []
    property var history: []

    signal event(var ev)
    signal reconnected()
    signal toast(string text)
    signal composeText(string text, string sessionID)
    signal editsReleased()
    signal replyFailed(string requestID)
    signal formReplyFailed(string id)

    readonly property var acting: actions.acting
    readonly property bool canCompact: _canCompact(activeSession)
    readonly property var answered: pending.answers(_activeKey)
    readonly property var askers: pending.askers
    readonly property var parents: pending._parents
    readonly property var runningIDs: pending.runningIDs

    readonly property string _statePath: home + "/.local/state/quickshell/opencode-panel.json"
    property int _activeKey: 0
    property var _apiModels: []
    property var _modelLoad: null
    property var _serverDefault: null
    property var _historyRaw: []
    property string _historyDirectory: ""
    property var _openingSessions: Object.create(null)
    property var _historyOpen: null
    property var _missingTabs: new Set()
    property var _doneUnseen: ({})
    property var _touched: ({})
    property var _statusAccepted: ({})
    property var _usageReads: ({})
    property var _idle: ({})
    property var _displayRead: null
    property var _displayDeliveries: null
    property var _syncActivity: null
    property var _observations: ({})
    property var _metadata: ({})
    property bool _syncing: false
    property var _messageLoads: ({})
    property var _earlierDemand: null
    property var _reload: ({})
    property var _sending: ({})
    property var _checkedSend: null
    readonly property bool canCheckSend: _canCheckSend(activeSession)
    readonly property bool canClearSend: canCheckSend && !!_checkedSend && _checkedSend === _sending[activeSession.sessionID]
    property var _recovery: null
    property var _deferred: []
    property string _livePart: ""
    property string _reasoningPart: ""
    readonly property var _reasoningStreams: new Map()
    function _closeReasoning(id: string): void {
        const stream = _reasoningStreams.get(id);
        if (stream) {
            stream.part = "";
            stream.text = "";
        }
        if (id === activeSession?.sessionID) _reasoningPart = "";
        if (_recovery?.id === id) _recovery.reasoningClosed = true;
    }
    function _reasoningEvent(ev: var): void {
        const data = ev.data;
        const id = data?.sessionID;
        if (!online || !id) return;
        const stream = _reasoningStreams.get(id);
        const part = P.textPartID(data);
        if (!part || !P.isServerID(data.assistantMessageID)) return;
        if (ev.type === "session.reasoning.ended" && _recovery?.id === id)
            _recovery.reasoningEnds.set(part, { text:typeof data.text === "string" ? data.text : undefined, created:ev.created ?? Date.now() });
        if (stream?.part !== part) return;
        if (ev.type === "session.reasoning.ended") {
            const text = typeof data.text === "string" ? data.text : stream.text;
            _closeReasoning(id);
            const s = _tab(id);
            if (!s || actions.wasRemoved(id, stream.assistant)) return;
            const row = P.thought(stream.assistant, data.ordinal, text, stream.created, ev.created ?? Date.now(),
                s.messages[P.beforeShells(s.messages, true) - 1]);
            const thoughts = s.thoughts || [];
            if (row && !thoughts.some(t => t.id === row.id)) {
                row.live = true;
                _patch(id, { thoughts:thoughts.concat(row), thoughtFinished:true });
            } else _patch(id, { thoughtFinished:true });
            return;
        }
        if (id !== activeSession?.sessionID || activeSession.status !== "thinking"
                || typeof data.delta !== "string" || !data.delta || actions.wasRemoved(id, data.assistantMessageID)) return;
        _reasoningPart = part;
        stream.text = (stream.text + data.delta).slice(-8192).replace(/^[\uDC00-\uDFFF]/, "");
        reasoningFlush.append(data.delta);
    }
    function _snapshotReasoning(id: string, data: var): var {
        const message = data.find(m => m?.type !== "shell");
        if (message?.type !== "assistant" || !P.isServerID(message.id) || !Array.isArray(message.content)
                || message.time?.completed !== undefined || actions.wasRemoved(id, message.id)) return null;
        const parts = message.content.filter(p => p?.type === "reasoning");
        if (!parts.length) return null;
        const last = parts[parts.length - 1];
        const open = last === message.content[message.content.length - 1] && Number.isFinite(message.time?.created)
            && Number.isFinite(last.time?.created) && last.time.completed === undefined;
        return { assistant:message.id, count:parts.length, part:open ? message.id + ":" + (parts.length - 1) : "",
            created:last.time?.created, text:open && typeof last.text === "string" ? last.text : "" };
    }
    readonly property string reasoningText: reasoning ? reasoningFlush.display : ""
    on_ReasoningPartChanged: {
        reasoningFlush.stop();
        reasoningFlush.buffer = "";
        reasoningFlush.partial = "";
        reasoningFlush.display = "";
    }
    Timer {
        id: reasoningFlush
        property string buffer: ""
        property string partial: ""
        property string display: ""
        interval: 64
        onTriggered: display = buffer.trim()
        function append(delta: string): void {
            const marker = "[REDACTED]";
            const chunk = partial + delta;
            const start = chunk.lastIndexOf("[");
            partial = start >= 0 && chunk.length - start < marker.length && marker.startsWith(chunk.slice(start))
                ? chunk.slice(start) : "";
            const clean = chunk.slice(0, chunk.length - partial.length).replace(/\[REDACTED\]/g, "");
            if (!clean) return;
            buffer = (buffer + clean).slice(-8192).replace(/^[\uDC00-\uDFFF]/, "");
            if (!running) reasoningFlush.start();
        }
    }
    readonly property bool reasoning: online && !!_reasoningPart && P.isBusy(activeSession?.status)
        && !activeSession.permission && !activeSession.form
    property string _compactAsked: ""
    property int _compactRequest: 0
    readonly property bool compacting: online && !!activeSession && !activeSession.permission && !activeSession.form
        && (activeSession.status === "compacting" || ((activeSession.status === "idle" || activeSession.status === "thinking")
            && !!_compactAsked && _compactAsked === activeSession.sessionID))
    property var _deleteRequest: null
    readonly property string deletionFormID: _deleteRequest?.form || ""
    onOnlineChanged: if (!online) {
        _reasoningPart = "";
        _compactAsked = "";
        _deleteRequest = null;
    }
    on_ActiveKeyChanged: {
        _invalidateSendCheck();
        _deleteRequest = null;
        _reasoningPart = "";
        _compactAsked = "";
    }
    readonly property int waitingCount: _deferred.length
    readonly property var queuedMessages: activeSession?.messages.filter(row => row.inbox) || []
    readonly property int queuedCount: queuedMessages.length
    property var _resend: null
    readonly property bool resending: !!_resend && _resend.id === activeSession?.sessionID
    readonly property bool canResendQueued: online && !_recovery && P.canResendQueued(activeSession)
    onCanResendQueuedChanged: if (!canResendQueued) _resend = null
    readonly property var waitingMessages: _deferred.filter(item => item.key === _activeKey)
        .map(item => ({ localID: item.localID, text: item.text, fileTags: P.fileTags(item.files) }))
    readonly property bool recoveryFailed: !!_recovery?.failed
    readonly property bool canRetryHistory: recoveryFailed || (!_recovery && !!activeSession?.refreshFailed && !!_idle[activeSession.sessionID])
    property var _promptTurns: ({})
    property var _submitted: []
    property var _starting: ({})
    property var _creating: ({})
    property var _deleting: ({})
    property var _edits: ({})
    property int _keySeq: 0
    property int _viewSeq: 0
    property int _promptSeq: 0
    property int _historyGen: 0
    property var _historyCancel: null
    property bool _stateLoaded: false
    property var _cwds: ({})
    property int _initialDraftKey: 0
    property var _pendingTabs: ({})
    property bool _migrating: false
    readonly property bool _panelConfirmed: Preferences.opencodePanelConfirmed
    readonly property bool _preferencesReady: Preferences.isLoaded
    on_PreferencesReadyChanged: Qt.callLater(root._migratePreferences)
    on_PanelConfirmedChanged: {
        if (_panelConfirmed && _legacyState && !_migrating)
            _finishMigration();
    }
    property var _legacyState: null
    property var _migrationHidden: new Set()
    property double _migrationStarted: 0
    property var _migrationInfo: ({})
    property string _desiredState: ""
    property string _writingState: ""
    property string _savedState: ""

    Component.onCompleted: _loadState()
    onEvent: ev => _onEvent(ev)
    onPanelVisibleChanged: {
        if (panelVisible) {
            _persist();
        } else {
            exporter.cancel();
            _invalidateSendCheck();
            _compactAsked = "";
        }
    }

    function init(): void {}

    function retry(): void {
        link.retry();
    }

    function fetchSettingsModels(done: var): var {
        return link.readModels(done);
    }

    function openLink(url: string): void {
        const safe = Markdown.safeUrl(url);
        if (safe)
            Qt.openUrlExternally(safe);
        else
            toast("Blocked link: " + Markdown.blockReason(url));
    }

    function request(method: string, path: string, body: var, cb: var): void {
        if (!online)
            return;
        if (method === "GET" || !cb) {
            link.request(method, path, body, cb);
            return;
        }
        const gen = link.generation;
        link.request(method, path, body, (ok, data, status, cursor, dispatched) => {
            const delayed = !online;
            _whenOnline(() => cb(ok, data, status, gen, dispatched, delayed));
        });
    }

    function _whenOnline(finish: var): void {
        if (online)
            finish();
        else
            _submitted.push(finish);
    }

    Link {
        id: link
        wanted: root.wanted
        onGenerationChanged: {
            root._pendingAsides.clear();
            root._asides = root._asides.map(item => item.pending
                ? Object.assign({}, item, {pending:false, error:"Side question interrupted"}) : item);
            root._reasoningStreams.clear();
            root._reasoningPart = "";
            root._abandonRecovery();
            actions.invalidate();
            root._openingSessions = Object.create(null);
            root.clearDirectoryHistory();
            root._resetHistory();
            root._idle = {};
            root._syncActivity = null;
            root._metadata = {};
            root._viewRequests = {};
            root._syncing = false;
            metadataWait.stop();
            metadataRetry.stop();
            startingWatch.stop();
            promptWatch.stop();
            createWatch.stop();
            root._starting = {};
            pending.cancel();
        }
        onEvent: ev => {
            if (ev.type === "session.reasoning.delta" || ev.type === "session.reasoning.ended") {
                root._reasoningEvent(ev);
                return;
            }
            root.event(ev);
        }
        onReconnected: root.reconnected()
    }

    Export {
        id: exporter
        link: link
        directory: root.home + "/Downloads"
        onDone: path => root._whenOnline(() => root.toast("Saved " + P.shortDir(path, root.home)))
        onFailed: reason => root._whenOnline(() => root.toast("Could not export the session: " + reason))
    }

    Clipboard {
        id: clipboard
        shown: root.panelVisible
    }

    MessageActions {
        id: actions
        link: link
        prompts: root._sending
        activityObserver: id => root._activityObserver(id)
        sessionFor: id => root._session(id)
        reading: id => root._messageLoads[id]
        active: root.online
        activeID: root.activeSession ? root.activeSession.sessionID : ""
        onTold: text => root._whenOnline(() => root.toast(text))
        onStale: sessionID => root._loadMessages(sessionID, true)
        onMissingAnswer: (sessionID, messageID) => root._patch(sessionID, P.unbindAnswer(root._session(sessionID), messageID))
        onStaged: (sessionID, revert) => root._patch(sessionID, { revert: revert })
        onReverted: (sessionID, messageID, repair) => {
            const i = root._indexOf(sessionID);
            if (i >= 0) {
                const load = root._messageLoads[sessionID];
                const retained = !!load?.proof;
                if (retained && repair) {
                    load.proof = null;
                    load.repair = repair;
                }
                root._showActionHistory(sessionID, null, messageID, retained);
                if (retained && repair && root._messageLoads[sessionID] === load
                        && root.sessions[root._indexOf(sessionID)]?.earlier !== "")
                    root._loadMessages(sessionID, true);
            }
            root._loadUsage(sessionID);
        }
        onCheckedHistory: (sessionID, messages) => root._showActionHistory(sessionID, messages)
        onCompose: (sessionID, text, context, refresh) => root._actionResult(sessionID, text, context, false, refresh)
        onResend: (sessionID, text, context) => root._actionResult(sessionID, text, context, true, true)
        forkBucket: id => root._bucket(root._rootID(root._tab(id)))
        onForked: (info, background, sourceID, bucket) => root._landFork(info, background, bucket)
    }

    Pending {
        id: pending
        link: link
        sessions: root.sessions
        touched: root._touched
        shown: root.online
        onTold: text => root.toast(text)
        onReplyFailed: requestID => root.replyFailed(requestID)
        onActiveObserved: running => root._invalidateCreations(id => id in running)
        onActive: (running, marks, stamp) => root._reconcile(running, marks, null, stamp)
        onListed: updates => {
            root.sessions = root.sessions.map((s, i) => {
                const next = updates.find(tab => tab.key === s.key);
                return next ? P.markUnseen(s, next, i === root.activeIndex) : s;
            });
            root._shown();
        }
    }

    function _indexOf(sessionID: string): int {
        for (let i = 0; sessionID && i < sessions.length; ++i)
            if (sessions[i].sessionID === sessionID)
                return i;
        return -1;
    }

    function _tab(id: string): var {
        return sessions[_indexOf(id)];
    }

    function _owns(id: string, key: int): bool {
        return _tab(id)?.key === key;
    }

    function _put(index: int, next: var): void {
        if (acting[next.sessionID] && next.messages !== sessions[index]?.messages)
            actions.observeSelection(next);
        const list = sessions.slice();
        list[index] = next;
        sessions = list;
    }

    function _patch(sessionID: string, fields: var): bool {
        const i = _indexOf(sessionID);
        if (i >= 0)
            _put(i, Object.assign({}, sessions[i], fields));
        return i >= 0;
    }

    function _invalidateSendCheck(id = ""): void {
        if (_recovery?.checkSend && (!id || _recovery.id === id))
            _recovery.checkSend = null;
        if (_checkedSend && (!id || _checkedSend === _sending[id]))
            _checkedSend = null;
    }

    function _touch(sessionID: string): void {
        _invalidateSendCheck(sessionID);
        _touched[sessionID] = (_touched[sessionID] || 0) + 1;
        _retireResult(sessionID);
    }

    function _defaultDir(): string {
        const dir = P.normalizeDir(Preferences.opencodeDefaultDir || home, home);
        return dir.ok ? dir.path : home;
    }

    function _bucketTabs(path: string): var {
        return sharedTabs.snapshot?.cwd?.[path]?.tabs || [];
    }

    function _bucket(id: string): string {
        if (!id || !sharedTabs.snapshot || _migrating)
            return "";
        return _selectedDirs.find(path => _bucketTabs(path).some(entry => entry.sessionID === id)) || "";
    }

    function _rootID(s: var): string {
        return s?.sessionID ? P.rootSession(parents[s.sessionID] || s.parentID || s.sessionID, parents) : "";
    }

    function _selectDirectory(path: string): void {
        const added = !(path in _cwds);
        _visit(path);
        if (added)
            _reconcileTabs();
    }

    function _registerTab(s: var, path: string, focus: bool, created = false): void {
        if (!s?.sessionID || s.parentID || parents[s.sessionID])
            return;
        const cwd = _bucket(s.sessionID) || path || s.bucket || s.directory;
        if (s.restoring) {
            _pendingTabs[s.sessionID] = { key:s.key, cwd, focus, created };
            return;
        }
        delete _pendingTabs[s.sessionID];
        if (!cwd || (!focus && !created && !(cwd in _cwds)))
            return;
        if (focus || !(cwd in _cwds))
            _selectDirectory(cwd);
        if (!sharedTabs.snapshot || _migrating) {
            _pendingTabs[s.sessionID] = { key:s.key, cwd, focus:false, created:false };
            return;
        }
        if (!_bucket(s.sessionID)) {
            const change = { op: "open", cwd, sessionID: s.sessionID };
            if (s.title)
                change.title = s.title;
            sharedTabs.mutate(change);
        }
    }

    function _changeTab(id: string, op: string, title = ""): void {
        if (op === "close")
            delete _pendingTabs[id];
        const cwd = _bucket(id);
        if (!cwd || parents[id] || _tab(id)?.parentID)
            return;
        if (op === "close") {
            const buckets = _selectedDirs.filter(path => _bucketTabs(path).some(t => t.sessionID === id));
            for (const path of buckets)
                sharedTabs.mutate({ op, cwd: path, sessionID: id });
            return;
        }
        const change = { op, cwd, sessionID: id };
        if (op === "rename") {
            if (!title || _bucketTabs(cwd).some(t => t.sessionID === id && t.title === title))
                return;
            change.title = title;
        }
        sharedTabs.mutate(change);
    }

    function hideDirectory(path: string): void {
        for (const id in _pendingTabs)
            if (_pendingTabs[id].cwd === path)
                delete _pendingTabs[id];
        if (_legacyState)
            _migrationHidden.add(path);
        for (const key in _creating)
            if (_creating[key].directory === path)
                _creating[key].hidden = true;
        for (const id in _openingSessions) {
            const opening = _openingSessions[id];
            if (opening.bucket === path || opening.history === path)
                delete _openingSessions[id];
        }
        const next = Object.assign({}, _cwds);
        delete next[path];
        _cwds = next;
        _persist();
        _reconcileTabs();
    }

    function _reconcileTabs(): void {
        if (!_stateLoaded || _migrating || !sharedTabs.snapshot)
            return;
        for (const id in _pendingTabs) {
            const intent = _pendingTabs[id];
            const tab = _tab(id);
            if (tab?.key === intent.key && tab.restoring)
                continue;
            delete _pendingTabs[id];
            if (tab?.key === intent.key)
                _registerTab(tab, intent.cwd, intent.focus, intent.created);
        }
        for (const s of sessions) {
            if (s.bucket && s.restoring && s.key !== _activeKey && !_bucket(s.sessionID)
                    && !s.executing && !P.isBusy(s.status) && !s.permission && !s.form && !_sending[s.sessionID] && !acting[s.sessionID])
                _removeAt(_indexOf(s.sessionID), false);
        }
        const loaded = new Set(sessions.map(s => s.sessionID));
        const added = [];
        for (const bucket of _selectedDirs) {
            for (const entry of _bucketTabs(bucket)) {
                const id = entry.sessionID;
                if (!P.isSessionID(id) || loaded.has(id) || parents[id] || _missingTabs.has(id))
                    continue;
                loaded.add(id);
                added.push(Object.assign(_live(id,null), { bucket, title: entry.title || "" }));
            }
        }
        if (added.length) {
            pending.resetStrangers();
            sessions = sessions.concat(added);
        }
        _selectStartupRoot();
        if (!activeSession) {
            const first = railSessions[0];
            if (!first)
                sessions = sessions.concat([_draft(_selectedDirs[0] || _defaultDir(), "")]);
            _activeKey = (first || sessions[sessions.length - 1]).key;
            _activated(online, true);
        } else
            _refreshHistory();
        if (!online || !added.length)
            return;
        added.forEach(tab => _restoreTab(tab));
        if (!_syncing)
            pending.refresh(true);
    }

    function _selectStartupRoot(): void {
        if (!_initialDraftKey || !sharedTabs.snapshot)
            return;
        const initial = activeSession;
        if (initial?.key === _initialDraftKey && initial.status === "draft" && !initial.messages.length
                && !initial.draftFailures && !_edits["draft:" + initial.key]) {
            for (const path of _selectedDirs) {
                for (const entry of _bucketTabs(path)) {
                    const tab = _tab(entry.sessionID);
                    if (!tab || tab.parentID || parents[tab.sessionID])
                        continue;
                    if (tab.restoring) {
                        if (tab.restoreFailed)
                            continue;
                        return;
                    }
                    _initialDraftKey = 0;
                    _activeKey = tab.key;
                    sessions = sessions.filter(s => s.key !== initial.key);
                    _activated(online,true);
                    return;
                }
            }
        }
        _initialDraftKey = 0;
    }

    function _restoreTab(tab: var): void {
        const id = tab.sessionID;
        actions.check(id, (ok, data, status) => {
            if (!_owns(id,tab.key))
                return;
            if (status === 404 || status === 400) {
                _missingTabs.add(id);
                _removeAt(_indexOf(id),true);
                _selectStartupRoot();
                return;
            }
            if (ok) {
                const current = _tab(id);
                const fields = _infoFields(data,current);
                if (current.title !== tab.title)
                    delete fields.title;
                _patch(id,Object.assign(fields,{ restoring: false }));
                _refreshHistory();
                if (_pendingTabs[id])
                    _reconcileTabs();
            } else
                _patch(id,{ restoreFailed:true });
            _selectStartupRoot();
        });
    }

    function _resolveModel(ref: string): string {
        return P.resolveModel(ref, _apiModels, null) || P.resolveModel(Preferences.opencodeDefaultModel, _apiModels, _serverDefault);
    }

    function _draft(directory: string, model: string): var {
        const ref = online && !_modelLoad && _apiModels.length ? _resolveModel(model) : model;
        return Object.assign(P.newSession(directory, ref), { key: ++_keySeq });
    }

    function _live(sessionID: string, info: var): var {
        const s = Object.assign(P.newSession(_directoryOf(info), ""), { key: ++_keySeq, sessionID: sessionID, status: "idle", restoring: !info });
        return info ? P.observeActivity(Object.assign(P.observeRead(s, info.time), _infoFields(info, s), { revert: P.revertOf(info) }), info.time) : s;
    }

    function _directoryOf(info: var): string {
        const dir = info?.location?.directory;
        return typeof dir === "string" && dir.startsWith("/") ? dir : "";
    }

    function _updateDirectory(id: string, directory: string, moved: bool): void {
        const tab = _session(id);
        if (!directory || (!moved && (!tab || tab.directory === directory)))
            return;
        if (moved && _openingSessions[id])
            _openingSessions[id].directory = directory;
        if (tab)
            _patch(id, moved ? { directory, moveStamp: {} } : { directory });
        if (!_historyDirectory || (!moved && !tab?.directory))
            return;
        if (_historyDirectory === directory || _historyDirectory === tab?.directory
                || (!tab?.directory && _historyCancel) || _historyRaw.some(item => item.sessionID === id))
            loadHistory(_historyDirectory);
    }

    function _infoFields(info: var, session: var): var {
        const parent = P.isSessionID(info.parentID) && info.parentID !== info.id ? info.parentID : "";
        if (parent) {
            pending.noteParent(info.id, parent, info);
            pending.resolveOwner(parent, null);
        }
        return {
            parentID: parent || session.parentID || "",
            title: typeof info.title === "string" ? info.title : session.title,
            model: P.formatModelRef(info.model) || session.model,
            cost: typeof info.cost === "number" ? info.cost : session.cost
        };
    }

    function _loadState(): void {
        _reasoningStreams.clear();
        _pendingTabs = {};
        _missingTabs.clear();
        _migrationHidden.clear();
        _asides = [];
        _stateLoaded = false;
        _savedState = stateFile.text();
        const state = P.parseState(_savedState, true);
        _legacyState = state?.tabs ? state : null;
        _migrating = !!_legacyState;
        _migrationStarted = _migrating ? Date.now() : 0;
        _migrationInfo = {};
        _cwds = state?.cwd || {};
        _desiredState = P.serializeState(_cwds);
        const list = (state?.tabs || []).map(tab => tab.sessionID ? _live(tab.sessionID, null) : _draft(tab.draft.directory, tab.draft.model));
        if (!list.length)
            list.push(_draft(_selectedDirs[0] || _defaultDir(), ""));
        _migratePreferences();
        const first = list[state?.active || 0];
        _initialDraftKey = state?.version === 2 ? first.key : 0;
        first.lastViewed = ++_viewSeq;
        sessions = list;
        _activeKey = first.key;
        _stateLoaded = !!state || !_savedState;
        if (_migrating && !state.tabs.some(tab => tab.sessionID))
            _finishMigration();
        else if (!_migrating)
            _reconcileTabs();
    }

    function _migratePreferences(): void {
        if (!_preferencesReady || !_legacyState || Preferences.opencodePanelMigrated)
            return;
        Preferences.opencodePanelMigrated = true;
        Preferences.opencodeDetached = _legacyState.detached;
        Preferences.opencodeDockPinned = _legacyState.pinned;
    }

    function _recordMigration(id: string, data: var, status: int): void {
        if (!_legacyState || !_legacyState.tabs.some(tab => tab.sessionID === id))
            return;
        if (status === 400 || status === 404)
            _migrationInfo[id] = null;
        else if (P.validActivity(data, id)) {
            if (parents[id] || _session(id)?.parentID || P.isSessionID(data.parentID))
                _migrationInfo[id] = null;
            else if (data.parentID == null && P.validCwd(data.location?.directory))
                _migrationInfo[id] = data;
        }
    }

    function _finishMigration(): void {
        if (!_legacyState)
            return;
        const migrated = P.migrateCwds(_legacyState, _migrationInfo, _migrationStarted);
        for (const path of _migrationHidden)
            delete migrated[path];
        _cwds = Object.assign(migrated, _cwds);
        _migrating = false;
        if (_panelConfirmed && !_legacyState.tabs.some(tab => tab.sessionID && _migrationInfo[tab.sessionID] === undefined)) {
            _legacyState = null;
            _migrationInfo = {};
            _persist();
        }
        _reconcileTabs();
    }

    function _visit(directory: string): void {
        if (!P.validCwd(directory))
            return;
        const next = Object.assign({}, _cwds);
        const now = Math.max(Date.now(), _migrationStarted + 1);
        const latest = _selectedDirs[0];
        if (next[latest] === Number.MAX_SAFE_INTEGER)
            _selectedDirs.forEach((path, index) => next[path] = Math.min(next[path], now - index - 1));
        next[directory] = Math.max(now, (next[latest] || 0) + 1);
        _cwds = next;
        _persist();
    }

    function _persist(): void {
        if (!_stateLoaded || _legacyState)
            return;
        _desiredState = P.serializeState(_cwds);
        _writeState();
    }

    function _writeState(): void {
        if (!_stateLoaded || _legacyState || _writingState || _desiredState === _savedState)
            return;
        _writingState = _desiredState;
        stateWriter.command = P.stateCommand(_statePath, _writingState, _savedState);
        stateWriter.running = true;
    }

    function _refreshHistory(): void {
        const open = new Set(railSessions.map(s => s.sessionID));
        history = _historyRaw.map(h => Object.assign({}, h, { open: open.has(h.sessionID) }));
    }

    function _listChanged(): void {
        _refreshHistory();
        _persist();
    }

    function _removeAt(index: int, load: bool, replacement = null): void {
        const held = _deferred[0]?.key === (replacement ? _activeKey : sessions[index].key) ? _deferred : null;
        if (held)
            _deferred = [];
        const keep = tab => tab.sessionID && (_edits[tab.sessionID]?.length || _sending[tab.sessionID]
            || (_recovery?.key === tab.key && _recovery.unconfirmed?.length));
        const retain = replacement && keep(sessions[index]);
        const r = retain ? { sessions: sessions.slice(), gone: sessions[index] } : P.removeEntry(sessions, index, _activeKey);
        const removed = retain ? [] : [r.gone];
        if (replacement) {
            r.sessions.splice(index, 0, replacement);
            if (r.gone.sessionID) {
                const branch = new Set(pending._branch(r.gone.sessionID));
                for (const id of branch)
                    delete _openingSessions[id];
                r.sessions = r.sessions.filter(tab => {
                    if (!branch.has(tab.sessionID) || keep(tab))
                        return true;
                    P.retireTextGenerations(tab);
                    removed.push(tab);
                    return false;
                });
            }
            r.activeKey = replacement.key;
            _livePart = "";
        } else if (!held && r.wasActive && sharedTabs.snapshot && !_migrating) {
            const next = railSessions.find(s => s.key !== r.gone.key);
            r.activeKey = next?.key || 0;
        }
        if (!replacement && (held || !r.sessions.length || !r.activeKey)) {
            const draft = _draft(held ? r.gone.directory : _selectedDirs[0] || _defaultDir(), "");
            r.sessions.push(draft);
            r.activeKey = draft.key;
        }
        for (const tab of removed) {
            const id = tab.sessionID;
            _reasoningStreams.delete(id);
            _asides = _asides.filter(item => item.key !== tab.key);
            actions.forget(id);
            _cancelMessages(id);
            P.invalidateTextGenerations(tab);
            delete _edits[id];
            delete _edits["draft:" + tab.key];
            [_doneUnseen, _touched, _statusAccepted, _usageReads, _idle, _reload, _starting, _observations, _promptTurns].forEach(map => delete map[id]);
            if (_sending[id])
                _sending[id].items.forEach(item => { item.owner = null; item.text = ""; });
            _retireCreation(tab.key);
        }
        _activeKey = r.activeKey;
        sessions = r.sessions;
        if (held)
            _restoreFiles("draft:" + _activeKey, held);
        if (r.wasActive || replacement)
            _activated(load, false);
        else
            _listChanged();
        for (const tab of removed)
            if (_metadata[tab.sessionID]?.tab.key === tab.key)
                _metadata[tab.sessionID].finish();
    }

    function _removeByID(sessionID: string, load: bool): void {
        delete _openingSessions[sessionID];
        _changeTab(sessionID, "close");
        const i = _indexOf(sessionID);
        if (i >= 0)
            _removeAt(i, load);
    }

    function _trim(): void {
        const kept = P.evictTranscripts(sessions, _activeKey, _sending);
        if (kept === sessions)
            return;
        kept.forEach((s, i) => {
            if (s !== sessions[i]) {
                if (acting[s.sessionID])
                    actions.observeSelection(sessions[i], s.messages);
                P.invalidateTextGenerations(sessions[i]);
            }
        });
        sessions = kept;
    }

    function _cancelMessages(id: string, keepDemand = false): void {
        if (!keepDemand && _earlierDemand?.id === id)
            _earlierDemand = null;
        const load = _messageLoads[id];
        delete _messageLoads[id];
        if (load?.open)
            _messageLoadsChanged();
        if (load?.cancel)
            load.cancel();
        if (load?.earlier)
            _patch(id, { loadingEarlier: false });
    }

    function _resetHistory(keepDemand = false): void {
        provisionalWait.cancel();
        _displayDeliveries = null;
        _usageReads = {};
        _displayRead = null;
        if (!keepDemand)
            _earlierDemand = null;
        Object.keys(_messageLoads).forEach(id => _cancelMessages(id, keepDemand));
        _reload = {};
        const clean = sessions.map(s => {
            if (s.terminalRow)
                s = P.retireTerminal(s, true);
            if (online && s.key === _activeKey)
                return P.resumeTranscript(P.pauseTranscript(s, false), true);
            P.invalidateTextGenerations(s);
            const displaced = s.textCursor?.state === "live" && (s.key !== _activeKey || s.inheritedText?.has(s.textCursor.id));
            if (!displaced && !s.pausedText && !s.inheritedText && !s.pendingTurn?.continuing)
                return s;
            const next = Object.assign({}, s, { pausedText: null, inheritedText: null });
            P.endContinuation(next);
            if (displaced) {
                delete next.textCursor;
                delete next.skippedText;
            }
            return next;
        });
        if (clean.some((s, i) => s !== sessions[i]))
            sessions = clean;
    }

    function _activated(load: bool, checked: bool, switched = false): void {
        _historyOpen = null;
        if ((_recovery && _recovery.key !== _activeKey) || (_deferred.length && _deferred[0].key !== _activeKey))
            _abandonRecovery();
        _displayDeliveries = null;
        _displayRead = null;
        if (_earlierDemand?.key !== _activeKey)
            _earlierDemand = null;
        Object.keys(_messageLoads).forEach(id => {
            if (!_messageLoads[id].action)
                _cancelMessages(id, true);
        });
        _reload = {};
        const s = activeSession;
        if ((load || _syncing) && online && s?.sessionID && !_recovery
                && (_syncing || s.recoveredGeneration !== link.generation || s.unseen || !s.confirmed || s.skippedText
                    || (switched && s.executing && (s.textCursor?.state === "live" || s.pendingTurn?.continuing))
                    || _messageLoads[s.sessionID]?.proof))
            _beginRecovery(s);
        if (s)
            _put(activeIndex, Object.assign({}, P.resumeTranscript(s, !!_recovery), { unseen: false, lastViewed: ++_viewSeq }));
        _trim();
        _shown();
        if (load && online) {
            if (!checked && s?.sessionID && !_metadata[s.sessionID])
                _checkSession(s.sessionID);
            if (!_syncing)
                _loadActive();
        }
        _listChanged();
    }

    function _shown(): void {
        const s = activeSession;
        if (!online || _syncing || !s || !_doneUnseen[s.sessionID] || s.status !== "idle" || s.permission || s.form)
            return;
        delete _doneUnseen[s.sessionID];
        _put(activeIndex, Object.assign({}, s, { doneAt: Date.now() }));
    }

    function _sync(): void {
        const retryMissing = _missingTabs.size > 0;
        _missingTabs.clear();
        _syncing = true;
        for (const id in _observations)
            _settleTurn(id);
        const submitted = _submitted;
        _submitted = [];
        submitted.forEach(finish => finish());
        _checkPrompts();
        for (const key in _creating)
            _verifyCreation(_creating[key]);
        if (Object.keys(_creating).length)
            createWatch.start();
        const activity = {};
        refreshLists();
        const tabs = sessions.filter(s => s.sessionID);
        const batch = _metadata = {};
        const legacy = _legacyState;
        const missing = legacy?.tabs.filter(tab => tab.sessionID && _migrationInfo[tab.sessionID] === undefined && _indexOf(tab.sessionID) < 0) || [];
        _syncActivity = null;
        metadataRetry.stop();
        metadataWait.restart();
        const after = () => {
            metadataWait.stop();
            metadataRetry.stop();
            _syncActivity = activity;
            if (_legacyState)
                _finishMigration();
            else if (retryMissing || _initialDraftKey || Object.keys(_pendingTabs).length)
                _reconcileTabs();
            pending.refresh(true);
            for (const tab of missing) {
                const id = tab.sessionID;
                Api.read(link, Api.sessionPath(id), (ok, data, status) => {
                    if (!online || _metadata !== batch || _legacyState !== legacy)
                        return;
                    _recordMigration(id, ok ? data : null, status);
                    if (_migrationInfo[id] !== undefined)
                        _finishMigration();
                });
            }
        };
        tabs.forEach(tab => {
            const id = tab.sessionID;
            const entry = batch[id] = { tab, activity, mark: _touched[id], failures: 0 };
            entry.finish = () => {
                if (_metadata[id] !== entry)
                    return;
                delete batch[id];
                if (!Object.keys(batch).length)
                    after();
                if (entry.resume)
                    entry.resume();
            };
        });
        if (!tabs.length)
            after();
        tabs.forEach(tab => _checkMetadata(tab.sessionID));
    }

    function _checkMetadata(id: string): void {
        const entry = _metadata[id];
        if (!entry || !online)
            return;
        entry.retry = false;
        actions.check(id, (ok, data, status) => {
            if (!online || _metadata[id] !== entry)
                return;
            const i = _indexOf(id);
            const tab = entry.tab;
            if (i < 0 || sessions[i].key !== tab.key) {
                entry.finish();
                return;
            }
            if (status === 404 || status === 400) {
                _missingTabs.add(id);
                _recordMigration(id, null, status);
                if (status === 404 && activeSession?.key === tab.key)
                    toast("Sorry, this session has been deleted.");
                _removeAt(i, false);
                return;
            }
            if (!ok || !P.validActivity(data, id)) {
                if (status && ++entry.failures >= 3) {
                    link.syncFailed("Could not check the open sessions");
                    return;
                }
                entry.retry = true;
                metadataRetry.start();
                return;
            }
            const current = sessions[i];
            _recordMigration(id, data, status);
            const fields = _infoFields(data, current);
            for (const name in fields)
                if (current[name] !== tab[name])
                    delete fields[name];
            if (entry.mark === _touched[id])
                entry.activity[id] = true;
            _put(i, Object.assign({}, current, fields, { restoring: false }));
            if (current.restoring)
                _refreshHistory();
            entry.finish();
        });
    }

    function _restoreFiles(id: string, items: var): void {
        const files = [];
        const texts = items.map(item => {
            if (!item.files?.length) return item.text;
            files.push(...item.files);
            return item.text.slice(0, item.files[0].mention.start).trim();
        });
        _keepEdit(id, texts.filter(Boolean).join("\n\n"), items[0].owner || null, files);
    }

    function _restoreDeferred(): void {
        const held = _deferred;
        _deferred = [];
        if (held.length && P.indexOfKey(sessions, held[0].key) >= 0)
            _restoreFiles(held[0].id, held);
    }

    function _restoreUnconfirmed(attempt: var): void {
        for (const item of attempt?.unconfirmed || []) {
            if (item.state !== "accepted" && _owns(attempt.id, attempt.key))
                _restoreFiles(attempt.id, [item]);
            item.text = "";
            item.owner = null;
        }
    }

    function _abandonRecovery(): void {
        _checkedSend = null;
        const attempt = _recovery;
        _recovery = null;
        _restoreUnconfirmed(attempt);
        _livePart = "";
        if (attempt?.cancel)
            attempt.cancel();
        _restoreDeferred();
    }

    function _beginRecovery(tab: var, checkSend = null): void {
        _abandonRecovery();
        if (!tab?.sessionID)
            return;
        const attempt = { key: tab.key, id: tab.sessionID, generation: link.generation, checkSend,
            reasoningEnds: new Map(), inbox: new Map(), cancelled: new Set(), changes: new Map(), reports: new Map(), seen: new Map(tab.reports), inert: new Set() };
        _recovery = attempt;
        attempt.cancel = Api.read(link, Api.inbox(attempt.id), (ok, rows) => {
            if (_recovery !== attempt || !online || attempt.generation !== link.generation)
                return;
            attempt.inboxReady = true;
            const users = ok ? P.pendingUsers(rows, attempt.id, attempt.cancelled) : null;
            attempt.inboxFailed = !users;
            if (users) {
                attempt.inbox = users;
                P.pendingReports(rows, attempt);
            } else if (ok)
                attempt.incompatible = true;
            if (attempt.publish)
                attempt.publish();
        });
    }

    function retryHistory(): void {
        if (!online || !canRetryHistory || !activeSession?.sessionID)
            return;
        _beginRecovery(activeSession);
        _loadMessages(activeSession.sessionID);
    }

    function _canCheckSend(s: var): bool {
        const group = _sending[s?.sessionID];
        return !!group?.uncertain && !group.waiting && group.key === s.key && _owns(s.sessionID, s.key)
            && group.items.some(item => item.state === "lost" || item.state === "uncertain")
            && !group.items.some(item => item.state === "pending")
            && panelVisible && online && !_syncing && !_recovery && !_deferred.length && !resending
            && !acting[s.sessionID] && !_deleting[s.key] && !_messageLoads[s.sessionID];
    }

    function checkSendBlock(): void {
        const s = activeSession;
        if (!_canCheckSend(s))
            return;
        _beginRecovery(s, _sending[s.sessionID]);
        _loadMessages(s.sessionID);
    }

    function clearSendBlock(): void {
        const s = activeSession;
        if (!_canCheckSend(s) || _checkedSend !== _sending[s.sessionID])
            return;
        const id = s.sessionID;
        if (_checkedSend.items.some(item => item.turn === _promptTurns[id])) {
            delete _promptTurns[id];
            _promptTurnsChanged();
        }
        _checkedSend = null;
        delete _sending[id];
        _sendingChanged();
    }

    function _releaseRecovery(attempt: var, ok: bool): void {
        if (_recovery !== attempt)
            return;
        _restoreUnconfirmed(attempt);
        if (!ok) {
            _recovery = { key: attempt.key, id: attempt.id, failed: true };
            _restoreDeferred();
            return;
        }
        _recovery = null;
        if (attempt.checkSend && attempt.generation === link.generation && attempt.checkSend === _sending[attempt.id]
                && activeSession?.key === attempt.key && _canCheckSend(activeSession))
            _checkedSend = attempt.checkSend;
        _drainDeferred();
    }

    function _drainDeferred(): void {
        const item = _deferred[0];
        if (!item || _recovery || _waitingForPrompt(item.id))
            return;
        if (activeSession?.key !== item.key || !online) {
            _restoreDeferred();
            return;
        }
        _deferred = _deferred.slice(1);
        if (!_submit(item.text, true, item.skills, item.files, item.localID)) {
            _deferred = [item].concat(_deferred);
            _restoreDeferred();
        }
    }

    function _loadActive(idleRepair = null, reads = { history: true, usage: true }): void {
        const s = activeSession;
        if (!panelVisible || !s || !s.sessionID)
            return;
        if (reads.history)
            _loadMessages(s.sessionID, false, "", idleRepair);
        if (reads.usage && activeSession?.key === s.key && (!idleRepair || _idle[s.sessionID] === idleRepair))
            _loadUsage(s.sessionID, idleRepair);
        if (!reads.history)
            _resumeEarlier();
    }

    function _beginDisplayRead(tab: var, field: string, repair: var, afterEvent = false): var {
        if (_displayRead?.key !== tab.key || _displayRead.local)
            _displayRead = { key: tab.key };
        const prior = _displayRead[field], idle = _idle[tab.sessionID];
        const retry = !!repair && prior?.state === "invalidated" && !prior.preStatus;
        const read = { state: "pending", idle, repair, retry, preStatus: !idle && !afterEvent };
        _displayRead[field] = read;
        return read;
    }

    function _claimIdleReads(id: string): var {
        const idle = _idle[id];
        const history = _displayRead?.history, usage = _displayRead?.usage;
        const claim = (read, required) => {
            if (!read || read.preStatus)
                return !idle || required;
            if (read.retry && read.idle === idle)
                return false;
            if (read.state === "pending")
                read.claimed = true;
            return read.state === "invalidated" && (required || !!read.claimed);
        };
        const needHistory = claim(history, !idle);
        const needUsage = claim(usage, needHistory);
        return needHistory || needUsage ? { history: needHistory, usage: needUsage } : null;
    }

    function loadEarlier(key: int, demand = {}): void {
        const s = activeSession;
        if (!online || !s || s.key !== key || !s.sessionID || !s.earlier || demand.cancelled)
            return;
        _earlierDemand = { key, id: s.sessionID, demand };
        _resumeEarlier();
    }

    function _resumeEarlier(): void {
        const waiting = _earlierDemand, s = activeSession;
        if (!waiting)
            return;
        if (!online || waiting.demand.cancelled || s?.key !== waiting.key || s.sessionID !== waiting.id || !s.earlier) {
            _earlierDemand = null;
            return;
        }
        if (_syncing || _waitingForPrompt(waiting.id) || _messageLoads[waiting.id] || (_reload[waiting.id] === "deferred" && !s.refreshFailed))
            return;
        _loadMessages(waiting.id, false, s.refreshFailed ? "" : s.earlier);
    }

    function _expectsTurn(s: var): bool {
        return s.executing || s.provisional || (P.isBusy(s.status) && s.status !== "compacting");
    }

    function _loadMessages(sessionID: string, action = false, earlier = "", idleRepair = null): void {
        const tab = _tab(sessionID);
        const previous = _messageLoads[sessionID];
        const background = tab && tab.key !== _activeKey;
        if (recoveryFailed && _recovery.id === sessionID && !action && !previous?.action)
            return;
        if (!online || !tab || (earlier && earlier !== tab.earlier) || (background && !action && !previous?.action))
            return;
        if (_checkedSend && _checkedSend === _sending[sessionID])
            _checkedSend = null;
        _cancelMessages(sessionID, true);
        const gen = link.generation;
        const proof = actions.beginHistory(sessionID);
        const raw = !!proof || (tab.earlier === "" && (action || !!previous?.action));
        if (!online || gen !== link.generation || !_owns(sessionID, tab.key) || _messageLoads[sessionID]
                || (!raw && tab.key !== _activeKey))
            return;
        const load = _messageLoads[sessionID] = {
            earlier,
            idleRepair: !raw && (!previous || previous.earlier) ? idleRepair : null,
            action: raw,
            proof, repair: proof ? null : previous?.repair, live: !proof && previous?.live,
            beforeCut: !proof && previous?.beforeCut
        };
        const waiting = () => load.proof ? _sending[sessionID] : _waitingForPrompt(sessionID);
        if (waiting()) {
            _cancelMessages(sessionID, true);
            _reload[sessionID] = "deferred";
            if (proof)
                proof(null);
            return;
        }
        const newest = !earlier && tab.key === _activeKey;
        const eligible = !load.live && !_expectsTurn(tab);
        const idle = eligible && _idle[sessionID];
        const display = newest && !raw && eligible ? _beginDisplayRead(tab, "history", idleRepair) : null;
        if (newest && !display)
            _displayRead = null;
        const dispatched = tab.messages;
        const before = load.beforeCut || dispatched;
        const parts = actions.textParts(sessionID);
        if (newest && !raw && !load.beforeCut)
            P.resumeReceipts(tab, parts);
        const receipts = P.textReceipts(parts, earlier && !tab.pendingTurn?.prompt && !tab.sentPrompt);
        const current = () => {
            const owner = _tab(sessionID);
            return online && gen === link.generation && load === _messageLoads[sessionID]
                && owner?.key === tab.key && (load.action || tab.key === _activeKey)
                && (!earlier || (owner.earlier === earlier && owner.walk === tab.walk))
                && !waiting();
        };
        load.open = true;
        _messageLoadsChanged();
        if (!load.action && !earlier)
            load.before = tab.messages;
        if (newest && !raw && _recovery?.key === tab.key)
            _recovery.settle = false;
        const publish = (page, gap = false) => {
            if (!current())
                return;
            const attempt = !earlier && !raw && _recovery?.key === tab.key && !_recovery.failed ? _recovery : null;
            if (attempt && !attempt.inboxReady) {
                attempt.publish = () => publish(page, gap);
                return;
            }
            if (attempt) {
                delete attempt.publish;
                if (attempt.inboxFailed)
                    page = null;
                if (page && attempt.settle) {
                    _loadMessages(sessionID);
                    return;
                }
                if (page && !attempt.resolved) {
                    attempt.resolved = true;
                    const missing = P.unresolvedDeliveries(tab, page, attempt);
                    let left = missing.length;
                    if (left)
                        attempt.checkSend = null;
                    for (const inboxID of missing) {
                        Api.read(link, Api.sessionPath(sessionID, "/message/" + inboxID), (ok, data) => {
                            if (_recovery !== attempt || attempt.generation !== link.generation)
                                return;
                            if (ok)
                                P.resolveDelivery(attempt, inboxID, data);
                            if (!--left && attempt.publish)
                                attempt.publish();
                        });
                    }
                    if (left) {
                        attempt.publish = () => publish(page, gap);
                        return;
                    }
                }
            }
            if (page?.unfinished && !earlier && !raw && !attempt && idle && idle === _idle[sessionID]) {
                const last = page.messages[P.beforeShells(page.messages) - 1];
                const final = before.find(row => row.completedStep && row.id === last.id && row.role === "assistant");
                if (final && final.text.startsWith(last.text) && last.answer?.starter?.id
                        && (final.turnUser || final.answer?.starter?.id) === last.answer.starter.id)
                    last.text = final.text;
            }
            actions.historyChanged(sessionID, true);
            if (!current())
                return;
            const i = _indexOf(sessionID);
            const currentTab = sessions[i];
            const fallback = earlier && gap && !currentTab.messages.length && currentTab.walk?.fallback;
            const accepted = actions.acceptPage(sessionID, fallback ? Object.assign({}, currentTab, { messages: fallback }) : currentTab, page, gap, !!earlier);
            const s = P.resolveShellCut(accepted, page);
            if (page?.cutRange && page.walk && !page.messages.length && !attempt && !_expectsTurn(s))
                page.walk.fallback = s.confirmed?.rows?.length ? s.confirmed.rows : s.walk?.fallback;
            delete _messageLoads[sessionID];
            _messageLoadsChanged();
            if ((earlier || !page) && _earlierDemand?.id === sessionID)
                _earlierDemand = null;
            if (!earlier) {
                if (display)
                    display.state = page ? "confirmed" : "invalidated";
                if (_expectsTurn(s))
                    _reload[sessionID] = page ? "settle" : "deferred";
                else
                    delete _reload[sessionID];
            }
            if (s.key !== _activeKey && (s.earlier !== "" || !page || page.messages.length > Api.HISTORY_PAGE_SIZE)) {
                _put(i, P.forgetTranscript(P.invalidateTextGenerations(s)));
            } else if (!page) {
                const error = attempt?.incompatible ? "Incompatible OpenCode inbox response. Check the server version."
                    : earlier ? "Could not load earlier messages" : "Could not load the conversation";
                const failed = attempt && s.confirmed && !gap ? s
                                       : earlier ? Object.assign({}, s, { loadingEarlier: false })
                                       : P.loadFailed(P.invalidateTextGenerations(s), error, Date.now());
                if (gap)
                    actions.rejectPage(sessionID, failed, before);
                _put(i, failed);
                toast(error);
            } else if (earlier) {
                const joined = P.prependPage(s, page, before, page.evidence ? page.tailStarter : null,
                    actions.textParts(sessionID), receipts);
                joined.thoughts = P.thoughtHistory(joined, page, true, tab.thoughts);
                _put(i, joined);
            } else if (attempt) {
                const recovered = P.recoverTranscript(s, page, attempt);
                recovered.unseen = false;
                recovered.recoveredGeneration = attempt.generation;
                const part = attempt.started;
                if (part && recovered.messages.some(row =>
                        row.id === part.id && row.streaming && row.text === part.text))
                    _livePart = part.id;
                const stream = load.reasoning;
                const completion = stream && attempt.reasoningEnds.get(stream.part);
                if (completion) {
                    const row = P.thought(stream.assistant, stream.count - 1, completion.text ?? stream.text,
                        stream.created, completion.created, page.messages[P.beforeShells(page.messages) - 1]);
                    if (row) page.thoughts = (page.thoughts || []).concat(row);
                    stream.part = "";
                    stream.text = "";
                    recovered.thoughtFinished = true;
                }
                if (stream && !attempt.reasoningClosed && !_reasoningStreams.has(sessionID)
                        && P.isBusy(recovered.status) && recovered.status !== "compacting") {
                    if (stream.part) {
                        recovered.status = "thinking";
                        delete recovered.thoughtFinished;
                    }
                    _reasoningStreams.set(sessionID, stream);
                }
                recovered.thoughts = P.thoughtHistory(recovered, page, false, tab.thoughts);
                _put(i, recovered);
                const group = _sending[sessionID];
                if (group?.key === tab.key && group.uncertain) {
                    for (const item of group.items)
                        if (attempt.inbox.has(item.id) || page.messages.some(row => row.role === "user" && row.id === item.id))
                            _promptResult(sessionID, group, item, "accepted", item.id, false);
                }
            } else {
                if (load.preDelivery) {
                    delete page.actionTurn;
                    if (page.tailRun)
                        page.tailRun.closed = true;
                }
                const confirmedIdle = !!idle && (display ? display === _displayRead?.history : idle === _idle[sessionID]);
                let placed = !!load.repair?.placed;
                if (load.beforeCut && !confirmedIdle && !placed) {
                    const prior = new Set(before);
                    placed = s.messages.some(m => m.role === "assistant" && !prior.has(m));
                }
                const refreshed = P.refreshHistory(s, page, confirmedIdle && idle.inferredEnd ? dispatched : before, confirmedIdle, {
                    live: load.live, replacement: !!load.beforeCut, parts: actions.textParts(sessionID), placed, receipts,
                    terminalRow: display && s.terminalRow, deliveries: idle?.deliveries
                });
                refreshed.thoughts = P.thoughtHistory(refreshed, page, false, tab.thoughts);
                _put(i, refreshed);
                _resumeEarlier();
            }
            if (page?.evidence?.ambiguous)
                toast("Load earlier messages to verify the conversation after the edit.");
            if (attempt) {
                _releaseRecovery(attempt, !!page);
                if (page)
                    _resumeEarlier();
            }
        };
        if (raw) {
            actions.history(sessionID, current, all => {
                if (!current())
                    return;
                if (load.proof) {
                    _cancelMessages(sessionID);
                    delete _reload[sessionID];
                    load.proof(all);
                } else {
                    publish(actions.afterCut(sessionID, all, load.repair));
                }
                if (!_syncing && _recovery?.key === tab.key && !recoveryFailed && !_messageLoads[sessionID])
                    _loadMessages(sessionID);
            }, load);
            return;
        }
        if (earlier)
            _patch(sessionID, { loadingEarlier: true });
        if (!current())
            return;
        const walk = earlier ? tab.walk : null;
        load.cursor = earlier;
        load.cancel = Api.read(link, Api.historyPagePath(sessionID, earlier), (ok, data, status, cursors) => {
            if (!current())
                return;
            if (!ok || !Array.isArray(data))
                return publish(null);
            const page = actions.displayPage(sessionID, data, cursors, walk, load.repair);
            const repeated = page?.earlier && (page.earlier === earlier || walk?.cursors?.includes(page.earlier));
            if (!page || (repeated && page.cutRange))
                return publish(null, true);
            if (repeated) {
                page.earlier = "";
                page.evidence = null;
            }
            if (!earlier && _recovery?.key === tab.key && !page.cutRange)
                load.reasoning = _snapshotReasoning(sessionID, data);
            publish(page);
        });
    }

    function _validWindow(w: var): bool {
        const tokens = n => Number.isSafeInteger(n) && n >= 0;
        return P.isObject(w) && tokens(w.measured) && (w.limit === undefined || tokens(w.limit))
            && (w.compactionTrigger === undefined || tokens(w.compactionTrigger));
    }

    function _loadUsage(sessionID: string, idleRepair = null, afterEvent = false): void {
        const tab = _tab(sessionID);
        if (!online || !tab)
            return;
        const reads = _usageReads[sessionID] || (_usageReads[sessionID] = { issued: 0, accepted: 0 });
        const order = ++reads.issued;
        const display = tab.key === _activeKey && !_expectsTurn(tab) ? _beginDisplayRead(tab, "usage", idleRepair, afterEvent) : null;
        Api.read(link, Api.usage(sessionID), (ok, data) => {
            if (reads !== _usageReads[sessionID] || order <= reads.accepted
                    || (idleRepair && _idle[sessionID] !== idleRepair) || !_owns(sessionID, tab.key))
                return;
            const w = ok && data?.window;
            const valid = _validWindow(w);
            if (display)
                display.state = valid ? "confirmed" : "invalidated";
            if (!valid)
                return;
            reads.accepted = order;
            _patch(sessionID, { usage: { measured: w.measured, limit: w.limit ?? 0, trigger: w.compactionTrigger ?? 0 } });
        });
    }

    function refreshLists(): void {
        if (!online)
            return;
        const load = _modelLoad = { failed: false };
        const paths = { models: Api.models, providers: Api.providers, fallback: Api.defaultModel };
        Api.readGroup(link, paths, result => {
            if (_modelLoad !== load)
                return;
            if (!Array.isArray(result.models)) {
                load.failed = true;
                return;
            }
            _modelLoad = null;
            _apiModels = result.models;
            _serverDefault = result.fallback || null;
            models = P.groupModels(result.models, result.providers);
            let changed = false;
            const list = sessions.map(s => {
                const model = s.status === "draft" ? _resolveModel(s.model) : s.model;
                if (model === s.model)
                    return s;
                changed = true;
                return Object.assign({}, s, { model: model });
            });
            if (changed) {
                sessions = list;
                _listChanged();
            }
        });
        Api.read(link, Api.projects, (ok, data) => {
            if (ok)
                recentDirs = P.recentDirs(data, 8);
        });
    }

    function clearDirectoryHistory(): int {
        const gen = ++_historyGen;
        const cancel = _historyCancel;
        _historyDirectory = "";
        _historyCancel = null;
        _historyRaw = [];
        history = [];
        if (cancel)
            cancel();
        return gen;
    }

    function loadHistory(directory: string): void {
        const gen = clearDirectoryHistory();
        const dir = P.normalizeDir(directory, home);
        const current = () => gen === _historyGen;
        if (!online || !dir.ok || !current())
            return;
        _historyDirectory = dir.path;
        const path = Api.directory(dir.path);
        let finished = false;
        const cancel = Api.read(link, path, (ok, data) => {
            finished = true;
            if (!current())
                return;
            _historyCancel = null;
            if (!ok || !Array.isArray(data))
                return;
            _historyRaw = data.filter(s => s?.id && !s.parentID && (!s.location?.directory || s.location.directory === dir.path))
                .map(s => ({ sessionID: s.id, title: s.title || "", updated: s.time?.updated || 0 }));
            _listChanged();
        }, current);
        if (finished)
            return;
        if (current())
            _historyCancel = cancel;
        else if (cancel)
            cancel();
    }

    function _activityObserver(id: string): var {
        const { key, moveStamp } = _tab(id) || {};
        const mark = _touched[id];
        const turn = _observations[id]?.turn;
        const overlap = P.readsPending(turn, link.generation) && (!turn.retiring || turn.metadataRead === link.generation);
        const matching = overlap && !turn.retiring;
        if (overlap)
            turn.metadataRead = link.generation;
        return data => {
            const tab = _tab(id);
            if (!online || !tab || (key && tab.key !== key))
                return;
            const valid = P.validActivity(data, id);
            if (valid && tab.moveStamp === moveStamp)
                _updateDirectory(id, _directoryOf(data), false);
            if (mark !== _touched[id])
                return;
            if (valid)
                _recordActivity(id, data, "metadata", matching && turn.retiring);
            if (overlap && _observations[id]?.turn === turn) {
                delete turn.metadataRead;
                _settleTurn(id);
            }
        };
    }

    function _evidence(id: string): var {
        return _observations[id] || (_observations[id] = { busyAt: 0, idleAt: 0, claimed: 0 });
    }

    function _observeRead(id: string, time: var): void {
        const i = _indexOf(id);
        if (i < 0) return;
        const next = P.observeRead(sessions[i], time);
        if (next !== sessions[i]) _put(i, next);
    }

    function acknowledgeView(retry: var): void {
        const s = viewTarget;
        if (!s || s.parentID || s.restoring || !(s.readIdle > (s.viewedAt || 0))) return;
        const id = s.sessionID, idle = s.readIdle;
        const prior = _viewRequests[id];
        if (prior?.key === s.key && prior.idle === idle) return;
        const request = _viewRequests[id] = {key:s.key, idle};
        Api.view(link, id, idle, ok => {
            if (_viewRequests[id] !== request) return;
            delete _viewRequests[id];
            if (!_owns(id, s.key)) return;
            if (ok) _observeRead(id, {viewed:idle});
            else if (viewTarget?.key === s.key) retry();
        });
    }

    function _recordActivity(id: string, data: var, source = "metadata", matchOnly = false): void {
        if (!matchOnly) _observeRead(id, data.time);
        const info = { time: data.time, outcome: data.outcome, waiting: _promptTurns[id]?.waiting };
        P.recordActivity(_evidence(id), info, source, matchOnly);
    }

    function _retireResult(id: string): void {
        const owner = _observations[id];
        if (!owner)
            return;
        owner.result = null;
        if (owner.turn) {
            owner.turn.deferred = null;
            delete owner.turn.metadataRead;
        }
    }

    function _consumePrevious(tab: var): var {
        const owner = _observations[tab.sessionID];
        return P.transitionEvidence(tab, owner, "dispatch", owner?.result).session;
    }

    function _clearIdle(id: string, cause: string): void {
        const idle = _idle[id];
        delete _idle[id];
        const display = _displayRead;
        if (id !== activeSession?.sessionID || (display && display.key !== _activeKey))
            return;
        const history = display?.history, usage = display?.usage;
        if (cause === "manual") {
            if (usage?.repair && usage.state === "pending") {
                usage.state = "invalidated";
                usage.claimed = true;
            }
            return;
        }
        const confirmed = !history || (history.idle && !history.repair && history.state === "confirmed");
        if (cause === "stream") {
            if (display?.local)
                return;
            const origin = history?.idle ?? idle;
            if (confirmed && !origin?.inferredEnd) {
                _displayRead = { key: _activeKey, local: true };
                return;
            }
        }
        _displayRead = null;
        const missed = !activeSession.executing && (cause === "running" || (cause === "end" && !_syncing));
        if ((!history && !missed) || (cause === "end" && display?.local))
            return;
        const cancel = !!history?.idle && _messageLoads[id]?.idleRepair === history.idle;
        if (cancel) {
            _cancelMessages(id, true);
            if (_earlierDemand?.id === id)
                Qt.callLater(root._resumeEarlier);
        }
        if (!_reload[id] && (cause !== "start" || cancel || (history?.repair && idle === history.idle))) {
            const inferred = cause === "running" && missed && confirmed && !cancel && !activeSession.refreshFailed && !_messageLoads[id];
            _reload[id] = inferred ? "inferred" : "settle";
        }
    }

    function _trackDelivery(id: string, ev: var, s: var, next: var): void {
        const reload = _reload[id];
        if (ev.type === "session.execution.started" && (reload === "inferred" || reload === "delivered"))
            _reload[id] = "started";
        else if (ev.type === "session.execution.succeeded" && reload === "delivered")
            delete _reload[id];
        else if ((reload === "started" || reload === "delivered") && ev.type.startsWith("session.text.")) {
            const finalID = ev.type === "session.text.ended" && P.textPartID(ev.data);
            const complete = finalID && (typeof ev.data.text === "string" ? ev.data.text.length > 0
                : s.textCursor?.state === "live" && s.textCursor.id === finalID
                    && next.messages.some(m => m.role === "assistant" && !m.archiveKey && m.id === finalID && m.text));
            _reload[id] = complete ? "delivered" : "started";
        }
    }

    function _reconcile(active: var, marks: var, recheck = null, stamp = null): void {
        const opening = !!_syncActivity;
        if (!online || (_syncing && (!opening || recheck)))
            return;
        const requestStamp = stamp || pending.statusStamp();
        if (recheck) {
            _publishStatus(active, marks, false, {}, _sending, {}, recheck, requestStamp);
            return;
        }
        const activity = {};
        for (const id in _observations) {
            const result = _observations[id].result;
            if (result && !P.readsPending(_observations[id].turn, link.generation))
                activity[id] = result;
        }
        _syncing = false;
        const waiting = {}, uncertain = {};
        for (const id in _promptTurns) {
            const turn = _promptTurns[id];
            if (!_owns(id, turn.key))
                continue;
            if (turn.waiting) {
                waiting[id] = true;
                _sending[id].reconcile = true;
            } else if (turn.started && turn.uncertain && !turn.accepted) {
                uncertain[id] = turn;
            } else {
                const check = turn.check;
                if (check && check.mark === _touched[id]) {
                    const current = check.generation === link.generation ? check.validated : _syncActivity?.[id];
                    const info = activity[id];
                    if (!current || (!active[id] && (!info?.outcome || (info.waiting && info.outcome === "succeeded")))) {
                        check.refresh = true;
                        uncertain[id] = turn;
                        delete activity[id];
                        continue;
                    }
                }
                if (turn.mark !== _touched[id])
                    continue;
                if (turn.rejected)
                    activity[id] = Object.assign({}, activity[id], { rejected: true });
                else if (turn.accepted && turn.withheldAt && activity[id])
                    activity[id] = Object.assign({}, activity[id], { resume: turn.withheldAt });
            }
        }
        _syncActivity = null;
        _publishStatus(active, marks, opening, activity, waiting, uncertain, null, requestStamp);
    }

    function _publishStatus(active: var, marks: var, opening: bool, activity: var, waiting: var, uncertain: var, recheck: var, stamp: var): void {
        const observations = recheck ? null : _observations;
        const r = P.reconcile(sessions, active, {
            activity: activity,
            observations,
            recheck,
            stamp,
            accepted: _statusAccepted,
            touched: _touched,
            marks: marks,
            starting: _starting,
            sending: waiting,
            uncertain: uncertain,
            generation: link.generation,
            now: Date.now(),
            shownIndex: panelVisible ? activeIndex : -1
        });
        r.running.concat(r.idle).forEach(id => _statusAccepted[id] = stamp.order);
        const id = activeSession?.sessionID;
        const hadPromptCheck = !!_promptTurns[id]?.check;
        const display = _displayRead;
        const deferred = !recheck && _reload[id] === "deferred" && !_waitingForPrompt(id) && !_messageLoads[id]?.open;
        const reads = !opening && !deferred && r.idle.includes(id) ? _claimIdleReads(id) : null;
        r.running.forEach(id => {
            delete _starting[id];
            _clearIdle(id, "running");
            delete _doneUnseen[id];
            const turn = _promptTurns[id];
            if (turn?.uncertain || (turn?.check && !activity[id])) {
                turn.withheldAt = null;
                turn.rejected = false;
                if (activity[id])
                    turn.check = null;
            } else
                delete _promptTurns[id];
        });
        const newIdle = new Set(r.idle.filter(id => !_idle[id]));
        if (newIdle.size) {
            for (const prior of sessions) {
                const owner = prior.sessionID;
                if (newIdle.has(owner))
                    _idle[owner] = { inferredEnd: _expectsTurn(prior) };
            }
        }
        r.idle.forEach(id => {
            actions.finishParts(id);
            const turn = _promptTurns[id];
            if (turn) {
                if (r.withheld.includes(id) && turn.mark === _touched[id])
                    turn.withheldAt = activity[id].time.idle;
                else if (r.superseded.includes(id))
                    turn.withheldAt = null;
                if (turn.withheldAt && turn.check)
                    turn.check.refresh = true;
                else if (activity[id])
                    turn.check = null;
                if (turn.uncertain || turn.withheldAt || turn.check)
                    return;
                delete _promptTurns[id];
                if (!turn.accepted || turn.rejected)
                    return;
            }
            const owner = observations?.[id];
            if (P.confirmedIdle(owner?.result) && P.readsPending(owner.turn, link.generation))
                owner.turn.deferred = { key: stamp.keys[id], order: stamp.order, mark: marks[id], generation: link.generation,
                    idle: owner.result.time.idle, outcome: owner.result.outcome };
        });
        const settlement = reads ? _idle[id] : null;
        r.superseded.forEach(id => delete _doneUnseen[id]);
        r.doneUnseen.forEach(id => _doneUnseen[id] = true);
        if (r.sessions !== sessions)
            sessions = r.sessions;
        if (hadPromptCheck && !_promptTurns[id]?.check)
            _promptTurnsChanged();
        _trim();
        _shown();
        if (opening || deferred)
            _loadActive();
        else if (settlement && _idle[id] === settlement && activeSession?.sessionID === id && display === _displayRead)
            _loadActive(settlement, reads);
        else
            _resumeEarlier();
        if (sessions.some(s => s.provisional && _canRecheck(s) && (opening || !P.isBusy(s.status))
                && (_touched[s.sessionID] || 0) !== (marks[s.sessionID] || 0)))
            Qt.callLater(root._checkProvisional);
    }

    Timer {
        id: provisionalWait
        interval: 3000
        property var read: null

        function cancel(): void {
            stop();
            const job = read;
            read = null;
            if (job?.cancel)
                job.cancel();
        }

        onTriggered: {
            cancel();
            if (root._needsProvisionalCheck())
                pending.refresh(true);
        }
    }

    function _canRecheck(s: var): bool {
        const turn = _promptTurns[s.sessionID];
        return !_sending[s.sessionID] && !(turn?.check && turn.key === s.key);
    }

    function _needsProvisionalCheck(): bool {
        return online && !_syncing && sessions.some(s => s.provisional && _canRecheck(s));
    }

    function _checkProvisional(): void {
        if (provisionalWait.read || !_needsProvisionalCheck())
            return;
        const keys = {};
        for (const s of sessions)
            if ((s.provisional || s.executing) && _canRecheck(s))
                keys[s.sessionID] = { key: s.key, executing: s.executing, accepted: _statusAccepted[s.sessionID] || 0 };
        const marks = Object.assign({}, _touched);
        const stamp = pending.statusStamp();
        const job = provisionalWait.read = {};
        provisionalWait.start();
        job.cancel = Api.read(link, Api.active, (ok, active) => {
            if (job !== provisionalWait.read)
                return;
            provisionalWait.stop();
            provisionalWait.read = null;
            if (ok)
                pending.activeObserved(active);
            if (!online || _syncing)
                return;
            if (ok)
                _reconcile(active, marks, keys, stamp);
            else if (_needsProvisionalCheck())
                pending.refresh(true);
        });
    }

    function _settleTurn(id: string): void {
        const owner = _observations[id], turn = owner.turn;
        if (!turn?.outcome || P.readsPending(turn, link.generation))
            return;
        const index = _indexOf(id);
        const tab = sessions[index];
        const deferred = turn.deferred;
        turn.deferred = null;
        let next = P.transitionEvidence(tab, owner, "settled").session;
        if (deferred && deferred.idle === P.confirmedIdle(owner.result) && deferred.outcome === owner.result.outcome
                && deferred.key === tab.key && deferred.order === _statusAccepted[id]
                && deferred.generation === link.generation && deferred.mark === _touched[id] && !_syncing && !_promptTurns[id]) {
            const r = P.reconcile([next], {}, {
                activity: { [id]: owner.result }, observations: _observations, generation: link.generation,
                touched: _touched, marks: { [id]: deferred.mark }, starting: _starting,
                now: Date.now(), shownIndex: panelVisible && index === activeIndex ? 0 : -1
            });
            if (r.superseded.length) delete _doneUnseen[id];
            if (r.doneUnseen.length) _doneUnseen[id] = true;
            next = r.sessions[0];
        }
        if (next !== tab)
            _put(index, next);
    }

    function _observeTurn(tab: var, ended: bool): void {
        const id = tab.sessionID;
        const execution = _observations[id].turn;
        if (ended)
            execution.reportMark = _touched[id];
        Api.read(link, Api.sessionPath(id), (ok, data) => {
            const i = _indexOf(id);
            if (i < 0 || sessions[i].key !== tab.key || _observations[id]?.turn !== execution)
                return;
            const matchOnly = execution.retiring || (execution.outcome && execution.reportMark !== _touched[id]);
            if (ok && P.validActivity(data, id))
                _recordActivity(id, data, ended ? "end" : "start", matchOnly);
            if (ended)
                delete execution.endRead;
            else {
                delete execution.startRead;
                if (execution.start && !matchOnly)
                    _put(i, P.observeActivity(sessions[i], { busy: execution.start }));
            }
            _settleTurn(id);
        });
    }

    function _observeInboxDelivery(id: string, inboxID: var): void {
        if (!P.isRawID(inboxID))
            return;
        actions.observeDelivery(id, inboxID);
        const tab = activeSession;
        if (tab?.sessionID !== id)
            return;
        if (!_displayDeliveries)
            _displayDeliveries = new Set();
        _displayDeliveries.add(inboxID);
        const load = _messageLoads[id];
        if (load?.open && !load.earlier && !load.action && !load.repair && _recovery?.id !== id) {
            if (!tab.confirmed?.length || tab.messages.some(row => row.role === "user" && row.inbox && row.id === inboxID))
                load.preDelivery = inboxID;
            else {
                _cancelMessages(id, true);
                _reload[id] = "settle";
            }
        }
        if (tab.actionTurn && tab.actionTurn.id !== inboxID) {
            _patch(id, { actionTurn: null });
            if (!P.isRawID(tab.actionTurn.id) && !_reload[id])
                _reload[id] = "settle";
        }
    }

    function _missingDeliveries(tab: var): var {
        const ids = _displayDeliveries;
        _displayDeliveries = null;
        for (const row of tab.messages)
            if (row.role === "user")
                ids.delete(tab.acknowledged?.get(row.id) || row.id);
        return ids.size ? ids : null;
    }

    function _onEvent(ev: var): void {
        if (!online)
            return;
        if (ev.type === "server.connected") {
            _syncing = true;
            _beginRecovery(activeSession);
            actions.invalidate();
            _resetHistory(true);
            actions.resume();
            _sync();
            return;
        }
        if (!P.EVENT_TYPES.includes(ev.type))
            return;
        const id = P.eventSessionID(ev);
        if (!id)
            return;
        _trackDeletion(id, ev);
        if (ev.type === "session.viewed") {
            _observeRead(id, {idle:ev.data.idle, viewed:ev.data.idle});
            return;
        }
        if (P.isServerID(ev.data.assistantMessageID) && /^session\.(text|tool|reasoning|step)\./.test(ev.type)
                && actions.wasRemoved(id, ev.data.assistantMessageID))
            return;
        if (ev.type !== "session.created" || ev.data.parentID)
            _invalidateCreations(createdID => createdID === id);
        if (ev.type === "session.moved") {
            _updateDirectory(id, _directoryOf(ev.data), true);
            return;
        }
        if (ev.type.startsWith("session.inbox."))
            _invalidateSendCheck(id);
        if (ev.type === "session.inbox.delivered" || ev.type === "session.inbox.cancelled"
                || (ev.type === "session.inbox.enqueued" && ev.data.item?.type === "user" && ev.data.sessionID === id)) {
            const group = _sending[id];
            const item = group?.items.find(p => p.id === ev.data.inboxID && ["pending","lost","uncertain"].includes(p.state));
            if (item)
                _promptResult(id, group, item, "accepted", item.id, false);
        }
        if (ev.type === "session.inbox.delivered")
            _observeInboxDelivery(id, ev.data.inboxID);
        if (ev.type === "session.created" && typeof ev.data.parentID === "string" && ev.data.parentID)
            pending.noteParent(id, ev.data.parentID, ev.data);
        if (ev.type === "session.execution.started" || P.isTurnEnd(ev.type))
            pending.activity(id,ev.type === "session.execution.started");
        if (ev.type === "session.renamed" && pending._parents[id])
            pending._about(id,Object.assign({},pending.askers[id],{title:ev.data.title}));
        if (ev.type === "session.renamed" && typeof ev.data.title === "string")
            _changeTab(id, "rename", ev.data.title);
        if (ev.type === "session.deleted")
            delete _openingSessions[id];
        const relayed = P.isRelayed(ev.type);
        const i = pending.ownerIndex(id);
        if (i >= 0) {
            _apply(i, id, ev, relayed);
        } else if (relayed && !pending.isStranger(id)) {
            pending.resolveOwner(id, j => _apply(j, id, ev, true));
        }
        if (ev.type === "session.deleted")
            pending.forget(id);
    }

    function _apply(index: int, origin: string, ev: var, relayed: bool): void {
        const s = sessions[index];
        const id = s.sessionID;
        const ended = P.isTurnEnd(ev.type);
        const fallback = relayed ? pending.prepareRelay(s, origin, ev) : null;
        if (ev.type === "permission.asked" && !P.validPermission(ev.data, origin)) {
            pending.unverify(origin);
            return;
        }
        if (id !== origin) {
            if (!relayed) {
                if (ended && ev.type !== "session.deleted"
                        && (P.asksOf(s).some(r => r.sessionID === origin) || s.form?.sessionID === origin))
                    pending.refresh(false);
                return;
            }
            ev = P.readdress(ev, id);
        } else if (ev.type === "session.deleted") {
            if (s.key === _activeKey)
                toast("Sorry, this session has been deleted.");
            _removeByID(id, true);
            return;
        } else if (ev.type === "session.revert.committed" && actions.duplicateCommit(id, ev.data.to)) {
            if (s.revert?.messageID === ev.data.to)
                actions.recheckStage(id);
            return;
        }
        if (P.repeatedCompletion(s, ev))
            return;
        const oldStage = ev.type === "session.revert.staged" && actions.confirmedRemoval(id, ev.data.revert?.messageID);
        const now = Date.now();
        const viewed = panelVisible && index === activeIndex;
        if (_compactAsked === id && (ended || ev.type.startsWith("session.compaction.")))
            _compactAsked = "";
        if (viewed && ev.type === "session.compaction.failed" && ev.data.reason === "manual"
                && !["aborted", "compaction.interrupted"].includes(ev.data.error?.type))
            toast("Failed to compact");
        if (ev.type === "session.reasoning.started") {
            const key = P.textPartID(ev.data);
            if (key && P.isServerID(ev.data.assistantMessageID)) {
                const stream = _reasoningStreams.get(id);
                const assistant = ev.data.assistantMessageID;
                const count = stream?.assistant === assistant ? stream.count : 0;
                if (ev.data.ordinal !== count) return;
                _reasoningStreams.set(id, { assistant, count:count + 1, part:key, created:ev.created ?? now, text:"" });
                if (viewed) _reasoningPart = key;
            }
        } else if (ended || ev.type === "session.execution.started"
                || ev.type.startsWith("session.text.") || ev.type.startsWith("session.tool.")
                || ev.type.startsWith("session.compaction.") || ev.type === "session.step.failed") {
            _closeReasoning(id);
        }
        const missing = viewed && ended && _displayDeliveries ? _missingDeliveries(s) : null;
        const fullAction = _messageLoads[id]?.action && s.earlier === "";
        const review = ev.type === "permission.asked" || ev.type === "permission.replied";
        const markAfter = !viewed && (review || (fullAction && _messageLoads[id].beforeCut));
        const text = ev.type.startsWith("session.text.");
        const recovering = viewed && _recovery?.key === s.key;
        const part = viewed && text ? P.textPartID(ev.data) : "";
        if (viewed && text && (!part || (ev.type === "session.text.delta" && typeof ev.data.delta !== "string"))) {
            _livePart = "";
            if (recovering)
                _recovery.started = null;
            _reload[id] = "settle";
            return;
        }
        if (part && !recovering && !s.pendingTurn && ev.type === "session.text.ended" && part !== _livePart
                && s.messages.some(row => row.id === part && row.role === "assistant" && !row.archiveKey
                    && !row.streaming && row.text === ev.data.text && (row.completedStep || row.answer?.persisted)))
            return;
        if (part && ev.type === "session.text.started") {
            const pending = s.pendingTurn;
            const delivered = pending?.prompt && !pending.observed && !pending.continuing
                && (pending.delivered === pending.prompt || _sending[id]?.delivery?.parts.size === 0);
            if (recovering ? _recovery.started?.id === part || _recovery.changes?.has(part) : !delivered && _livePart === part)
                return;
            if (!recovering && !delivered && s.messages.some(row => row.id === part && !row.archiveKey
                    && (row.streaming || (s.executing && row.completedStep && !s.staleRows?.has(row)))))
                return;
        }
        if (recovering && !recoveryFailed)
            P.recordRecovery(_recovery, s.messages, ev, part, ended);
        let snapshotOnly = recovering && !ended;
        if (viewed && text && !recovering) {
            if (ev.type === "session.text.delta" && _livePart !== part) {
                if (s.textCursor?.id === part && s.textCursor.state === "closed")
                    return;
                if (_livePart.startsWith(ev.data.assistantMessageID + ":")
                        && ev.data.ordinal < Number(_livePart.slice(ev.data.assistantMessageID.length + 1)))
                    return;
                _reload[id] = "settle";
                snapshotOnly = true;
            }
            if (ev.type === "session.text.started")
                _livePart = part;
            else if (ev.type === "session.text.ended" && part === _livePart)
                _livePart = "";
        }
        if (viewed && ended)
            _livePart = "";
        const snapshot = viewed && text ? _messageLoads[id]?.before : null;
        const metadataOnly = snapshotOnly || (!viewed && !markAfter);
        let inboxPart;
        if ((ev.type === "session.inbox.cancelled" || ev.type === "session.inbox.delivered")
                && P.isServerID(ev.data.inboxID) && _waitingForPrompt(id)) {
            const group = _sending[id];
            if (!group.inbox)
                group.inbox = new Map();
            if (ev.type === "session.inbox.cancelled")
                group.inbox.set(ev.data.inboxID, null);
            else if (!group.inbox.has(ev.data.inboxID)) {
                group.delivery = { user: ev.data.inboxID, order: group.inbox.size, parts: new Set() };
                group.inbox.set(ev.data.inboxID, group.delivery);
            }
        } else if (ended || ev.type === "session.reasoning.started" || ev.type === "session.text.started" || ev.type === "session.tool.input.started") {
            const group = _sending[id];
            if (group?.delivery && group.key === s.key) {
                if (ended)
                    delete group.delivery;
                else if (group.waiting && P.isServerID(ev.data.assistantMessageID)) {
                    P.observeInboxPart(group.delivery, ev);
                    if (ev.type === "session.text.started")
                        inboxPart = group.delivery;
                }
            }
        }
        let next = oldStage && s.revert ? s : P.reduceEvent(s, ev, now, metadataOnly, snapshot, text ? actions.textParts(id) : null, inboxPart);
        if (next === null) {
            const gap = P.rejectedText(s, metadataOnly);
            if (gap !== s)
                _put(index, gap);
            return;
        }
        if (text && !metadataOnly && next === s)
            return;
        if (P.isServerID(ev.data.assistantMessageID) && /^session\.(text|tool|reasoning|step)\./.test(ev.type))
            actions.observePart(id, ev.data.assistantMessageID);
        if (fallback && !next.form)
            next = Object.assign({}, next, { form: fallback });
        if (review)
            next = pending.prepareReview(next, origin, ev.type === "permission.asked" ? [ev.data.id] : []);
        if (markAfter) {
            P.retireTextGenerations(next);
            next = P.markUnseen(s, next, false);
        }
        const started = ev.type === "session.execution.started";
        if (started || ev.type === "session.reasoning.started") delete next.thoughtFinished;
        if (!viewed && next.unseen && next !== s && (!s.unseen || started || ended || text)
                && next.unseenAfter !== (s.readIdle || 0))
            next = Object.assign({}, next, {unseenAfter:s.readIdle || 0});
        const owner = _observations[id];
        const tracked = viewed || s.lastViewed || s.provisional || (ended && !owner?.turn);
        const observe = tracked || acting[id] || _sending[id] || _promptTurns[id] || owner?.result || owner?.turn?.reportMark;
        if (ended || next.status !== s.status || started || ev.type === "session.step.failed"
                || ev.type.startsWith("session.compaction.")
                || ev.type.startsWith("session.text.") || ev.type.startsWith("session.tool.") || ev.type === "session.reasoning.started") {
            next = P.turnEvent(next, _evidence(id), started, ended ? ev.type.split(".").pop() : "", observe ? link.generation : null);
            _touch(id);
            delete _starting[id];
            if (viewed && _reload[id])
                _trackDelivery(id, ev, s, next);
            if (ended) {
                actions.finishParts(id);
                delete _promptTurns[id];
                if (viewed) {
                    _clearIdle(id, "end");
                    if (!_messageLoads[id]?.action && ev.type !== "session.execution.succeeded")
                        P.retainTerminal(next, s, missing, ev);
                }
                _idle[id] = missing && next.terminalRow ? { deliveries: missing } : {};
            } else {
                if (_idle[id] || (viewed && (_displayRead || (text && next.provisional)))) {
                    if (!next.executing && !next.provisional)
                        _clearIdle(id, "manual");
                    else if (started)
                        _clearIdle(id, "start");
                    else if (viewed && next.provisional && text) {
                        const finalID = ev.type === "session.text.ended" && P.textPartID(ev.data);
                        const local = !finalID || (typeof ev.data.text === "string" ? ev.data.text.length > 0
                            : _displayRead?.local && next.messages.some(m => m.role === "assistant" && m.id === finalID && m.text));
                        _clearIdle(id, local ? "stream" : "provisional");
                    } else
                        _clearIdle(id, "provisional");
                }
                if (_promptTurns[id]) {
                    _promptTurns[id].check = null;
                    _promptTurns[id].withheldAt = null;
                }
            }
        }
        if (ended || P.isBusy(next.status) || next.status === "error")
            delete _doneUnseen[id];
        if (ev.type === "session.execution.succeeded" && (index !== activeIndex || next.permission || next.form)) {
            _doneUnseen[id] = true;
            next.doneAt = 0;
        }
        if (recovering && ended)
            next.messages = s.messages;
        if (ev.type === "session.revert.committed" && (viewed || fullAction))
            _put(index, P.invalidateTextGenerations(next));
        else if (next !== s)
            _put(index, next);
        const load = _messageLoads[id];
        const guarded = load?.proof || load?.live || (load?.repair && !load.beforeCut);
        if ((acting[id] || guarded) && /^session\.(execution|reasoning|text|tool|step|compaction)\./.test(ev.type)) {
            const cut = actions.historyChanged(id, false);
            if (guarded && _messageLoads[id] === load) {
                _messageLoads[id] = { action: load.action, repair: load.repair || cut, live: true };
                if (load.open)
                    _messageLoadsChanged();
                if (load.cancel)
                    load.cancel();
            }
        }
        if (ev.type === "permission.asked")
            pending.reportFailures(s.key, origin);
        if (ended || (P.isBusy(s.status) && !P.isBusy(next.status)))
            _trim();
        if (next.provisional && !P.isBusy(next.status) && (!s.provisional || s.status !== next.status))
            Qt.callLater(root._checkProvisional);
        if ((ended || started) && observe)
            _observeTurn(s, ended);
        if (relayed)
            _shown();
        if (tracked && (ev.type === "session.execution.succeeded" || ev.type === "session.compaction.ended"))
            _loadUsage(id, null, true);
        if (ev.type.startsWith("session.revert.")) {
            const gen = link.generation;
            const change = actions.revertEvent(id, ev);
            if (change && online && link.generation === gen && _owns(id, s.key))
                _repairCommit(id, ev.data.to, change, load);
        }
        if (ended && (next.permission || next.form))
            pending.refresh(false);
        const current = _messageLoads[id];
        if (((viewed && !recovering || current?.action) && ended)
                || (current?.live && /^session\.compaction\.(ended|failed)$/.test(ev.type)))
            _loadMessages(id);
    }

    function _repairCommit(id: string, boundary: string, change: var, load: var): void {
        const action = change.action || !!load?.action;
        const key = _tab(id)?.key, gen = link.generation;
        _cancelMessages(id, true);
        const s = _tab(id);
        if (!online || link.generation !== gen || !s || s.key !== key || _messageLoads[id])
            return;
        const viewed = s.key === _activeKey;
        const cut = P.isRawID(boundary) ? actions.applyCut(id, boundary, s, change.cut || load?.repair) : null;
        const shells = P.shellCut(s, cut, _recovery);
        if (s.thoughts?.length)
            shells.thoughts = cut ? s.thoughts.filter(t => !actions.wasRemoved(id, t.messageID)) : [];
        if (!viewed && (!action || s.earlier !== "")) {
            const pending = !s.rewound && s.earlier === "" && _waitingForPrompt(id) && cut?.messages.length === s.messages.length;
            _patch(id, Object.assign(shells, { rewound: pending ? boundary : true, earlier: undefined, confirmed: [], cutRange: null, walk: null }));
            if (!action)
                return;
        } else {
            const messages = cut ? cut.messages : [];
            const confirmed = P.truncateRange(s.confirmed, messages, boundary);
            _patch(id, Object.assign(shells, { messages, confirmed, earlier: s.earlier === "" ? "" : undefined, cutRange: null, walk: null }));
        }
        if (!online || link.generation !== gen || !_owns(id, key) || _messageLoads[id])
            return;
        if (cut)
            _messageLoads[id] = { action, repair: cut.repair, beforeCut: s.messages };
        _loadMessages(id, action);
    }

    function setDetached(on: bool): void {
        Preferences.opencodeDetached = on;
    }

    function setDockPinned(on: bool): void {
        if (!Preferences.opencodeReservation)
            return;
        Preferences.opencodeDockPinned = on;
    }

    function clearSession(): bool {
        const s = activeSession;
        if (!panelVisible || !s)
            return false;
        if (_creating[s.key]) {
            toast("Wait for the new session to finish saving before clearing it.");
            return false;
        }
        const id = _rootID(s);
        const owner = _tab(id) || s;
        const path = _bucket(id) || owner.bucket || owner.directory || s.directory || _defaultDir();
        _changeTab(id, "close");
        _selectDirectory(path);
        _removeAt(P.indexOfKey(sessions,owner.key), true, _draft(path, s.model));
        return true;
    }

    function newSession(directory: string): void {
        if (!panelVisible)
            return;
        const dir = P.normalizeDir(directory || _defaultDir(), home);
        if (!dir.ok) {
            toast(dir.error);
            return;
        }
        if (!_apiModels.length)
            refreshLists();
        sessions = sessions.concat([_draft(dir.path, "")]);
        activate(sessions.length - 1);
    }

    function listJobs(id: string, done: var): var {
        return Api.read(link, Api.runningJobs(id), (ok, data) => done(ok && Array.isArray(data) ? data : null));
    }

    function refreshActive(): void {
        if (online && !_syncing)
            pending.observe();
    }

    function placed(sessionID: string): bool {
        return pending.ownerIndex(sessionID) >= 0 || pending.isStranger(sessionID);
    }

    function noteJob(job: var): void {
        if (job.kind === "subagent" && P.isSessionID(job.childSessionID) && P.isSessionID(job.sessionID)
                && !pending._parents[job.childSessionID])
            pending.noteParent(job.childSessionID,job.sessionID,{title:job.description || job.title,agent:job.agent});
        if (P.isSessionID(job.sessionID) && pending.ownerIndex(job.sessionID) < 0)
            pending.resolveOwner(job.sessionID,null);
    }

    Connections {
        target: sharedTabs
        function onSnapshotChanged(): void {
            const opening = root._historyOpen;
            if (!opening || !sharedTabs.snapshot)
                return;
            const bucket = root._bucket(opening.id);
            if (bucket)
                opening.bucket = bucket;
            else if (opening.bucket)
                root._historyOpen = null;
        }
    }

    function openSession(sessionID: string, fromKey = 0): void {
        if (!online)
            return;
        _historyOpen = null;
        const listed = _indexOf(sessionID);
        const back = fromKey && activeSession?.parentID && P.rootSession(activeSession.parentID, parents) === sessionID;
        const resume = () => {
            if (fromKey === _activeKey && activeSession?.parentID)
                openSession(P.rootSession(activeSession.parentID, parents), fromKey);
        };
        if (back && listed >= 0 && _metadata[sessionID]) {
            _metadata[sessionID].resume = resume;
            return;
        }
        if (listed >= 0) {
            if (sessions[listed].restoring && !_metadata[sessionID])
                _restoreTab(sessions[listed]);
            if (!fromKey)
                _registerTab(sessions[listed],_historyDirectory,true);
            activate(listed, !!fromKey);
            return;
        }
        if (back && pending.waitForParent(sessionID, resume))
            return;
        const opening = _openingSessions[sessionID] = { id: sessionID, bucket: _bucket(sessionID), history: _historyDirectory };
        if (!fromKey)
            _historyOpen = opening;
        Api.read(link, Api.sessionPath(sessionID), (ok, data) => {
            if (_openingSessions[sessionID] !== opening)
                return;
            delete _openingSessions[sessionID];
            if ((fromKey ? fromKey !== _activeKey : _historyOpen !== opening) || (opening.bucket && !_bucket(sessionID)))
                return;
            if (!ok || !sessionID || data?.id !== sessionID) {
                toast("Could not open the session");
                return;
            }
            if (opening.directory)
                data = Object.assign({}, data, { location: { directory: opening.directory } });
            _addSession(data, false, !fromKey, opening.history);
        });
    }

    function _landFork(info: var, background: bool, bucket: string): void {
        const known = entry => entry.sessionID === info.id;
        const snapshot = sharedTabs.snapshot;
        if (parents[info.id] || _historyRaw.some(known) || snapshot?.global?.tabs?.some(known)
                || Object.keys(snapshot?.cwd || {}).some(path => _bucketTabs(path).some(known))) {
            toast("Could not verify the new fork. Check History before trying again.");
            return;
        }
        if (bucket && !(bucket in _cwds)) {
            toast("Fork ready. Open History in " + (_directoryOf(info) || bucket) + " to find it.");
            return;
        }
        _addSession(info, background, true, bucket);
        if (background)
            toast("The fork is ready: it was added to the rail");
    }

    function _addSession(data: var, background: bool, register = true, path = ""): void {
        _missingTabs.delete(data.id);
        const added = _indexOf(data.id) < 0;
        if (added) {
            _invalidateCreations(id => id === data.id);
            pending.resetStrangers();
            actions.check(data.id, null);
            sessions = sessions.concat([_live(data.id, data)]);
            if (!_syncing)
                pending.refresh(true);
        }
        if (register && !data.parentID)
            _registerTab(_tab(data.id),path,!background);
        if (background)
            _listChanged();
        else if (added) {
            _activeKey = _tab(data.id).key;
            _activated(true, true);
        } else
            activate(_indexOf(data.id), !register);
    }

    function activate(index: int, visit = true): void {
        if (!panelVisible || index < 0 || index >= sessions.length)
            return;
        const current = activeSession;
        if (index !== activeIndex)
            _livePart = "";
        if (current) {
            const paused = P.pauseTranscript(current, online);
            if (paused !== current)
                _put(activeIndex, paused);
        }
        const tab = sessions[index];
        const bucket = tab.sessionID ? _bucket(_rootID(tab)) : tab.directory;
        if (visit && bucket)
            _selectDirectory(bucket);
        if (online && tab.sessionID && !tab.restoring && !_metadata[tab.sessionID])
            _checkSession(tab.sessionID);
        _activeKey = tab.key;
        _activated(true, true, current?.key !== tab.key);
    }

    function _confirmsDeletion(request: var, fields: var): bool {
        const q = Array.isArray(fields) && fields.length === 1 ? fields[0] : null;
        return q?.key === "q0" && q.type === "string" && q.default === undefined && q.when === undefined
            && q.title === request.header && q.description === request.question && q.options?.length === 2
            && ["Cancel","Delete"].every((label, i) => q.options[i]?.label === label && q.options[i].value === label);
    }

    function _choseDelete(answer: var): bool {
        return !!answer && Object.keys(answer).length === 1 && answer.q0 === "Delete";
    }

    function _trackDeletion(id: string, ev: var): void {
        const request = _deleteRequest;
        if (request?.id !== id)
            return;
        if (request.submitted) {
            if (ev.type === "form.replied" && !request.replied && ev.data.id === request.form && _choseDelete(ev.data.answer))
                request.replied = true;
            else if (ev.type === "form.created" || ev.type === "form.replied" || ev.type === "form.cancelled"
                    || (P.isTurnEnd(ev.type) && !(request.replied && ev.type === "session.execution.succeeded")))
                _deleteRequest = null;
            return;
        }
        if (ev.type === "form.created") {
            const f = ev.data.form;
            const asked = !request.form && typeof f?.id === "string" && f.id && f.sessionID === id
                && f.metadata?.kind === "question" && _confirmsDeletion(request, f.fields);
            if (asked) {
                _deleteRequest = Object.assign({}, request, { form: f.id });
                return;
            }
            toast("Delete confirmation was not recognized. Nothing will be deleted.");
        } else if (P.isTurnEnd(ev.type)) {
            if (!request.form)
                toast("The agent did not ask to confirm. Nothing was deleted.");
        } else if (ev.type !== "form.cancelled" && ev.type !== "form.replied") {
            return;
        }
        _deleteRequest = null;
    }

    function requestDeletion(): bool {
        const s = activeSession;
        if (!online || !s?.sessionID || _syncing || _recovery || s.executing || P.isBusy(s.status)
                || s.form || s.permission || _deleting[s.key] || _sending[s.sessionID] || _deferred.length) {
            toast("Deletion requires an idle saved session.");
            return false;
        }
        const header = "Delete " + Math.random().toString(36).slice(2,10);
        const question = "Permanently delete this session and its history?";
        const prompt = `Use the question tool once with exactly this header: "${header}", question: "${question}", and two options labeled "Cancel" and "Delete" in that order. Do not recommend an option. Do not delete anything or use any other tools. Quickshell handles the answer.`;
        if (!send(prompt))
            return false;
        _deleteRequest = { id: s.sessionID, header, question, form: "", submitted: false };
        return true;
    }

    function deleteSession(index: int): void {
        const s = sessions[index];
        if (!panelVisible || !s || (s.sessionID && !online) || _deleting[s.key])
            return;
        const id = s.sessionID;
        const key = s.key;
        const label = P.sessionLabel(s);
        if (!id) {
            _removeAt(index, true);
            toast("Cleared “" + label + "”");
            return;
        }
        _deleting[key] = true;
        _deletingChanged();
        Api.remove(root, id, (ok, data, status) => {
            delete _deleting[key];
            _deletingChanged();
            if (!_owns(id, key))
                return;
            if (ok || status === 404) {
                _removeByID(id, true);
                toast("Cleared and deleted “" + label + "”");
            } else {
                toast("Could not delete “" + label + "”" + (status ? " (HTTP " + status + ")" : ""));
            }
        });
    }

    function loadSkills(directory: string, done: var): var {
        return Api.read(link, Api.skills(directory), (ok, data) => {
            const list = ok && Array.isArray(data) ? data : [];
            done(list.filter(s => typeof s?.id === "string" && s.id && !/\s/.test(s.id))
                .map(s => ({ id: s.id, name: typeof s.name === "string" ? s.name : s.id })));
        });
    }

    function readFiles(urls: var, done: var, save = false): bool {
        return clipboard.readFiles(urls, done, save);
    }

    function discardFiles(paths: var): void {
        clipboard.discard(paths);
    }

    property var _asides: []
    readonly property var _pendingAsides: new Map()
    property int _asideSerial: 0
    readonly property var asides: _asides.filter(item => item.key === activeSession?.key && item.id === activeSession?.sessionID)

    function closeAside(item: var): void {
        _asides = _asides.filter(entry => entry !== item);
    }

    function askAside(question: string, previous = null): bool {
        const s = activeSession;
        if (!online || !s?.sessionID || _deleting[s.key] || !question.trim()) {
            toast("Enter a side question in an open session");
            return false;
        }
        if (previous && (!asides.includes(previous) || !previous.error || previous.question !== question))
            return false;
        const pendingKey = JSON.stringify([s.sessionID, question]);
        if (_pendingAsides.has(pendingKey)) {
            toast("That side question is already pending");
            return false;
        }
        const attempt = {key:s.key, id:s.sessionID, question, pending:true, serial:++_asideSerial};
        _pendingAsides.set(pendingKey, attempt.serial);
        _asides = _asides.filter(item => item !== previous).concat(attempt);
        const generation = link.generation;
        Api.aside(link, attempt.id, question, (ok, data, status) => {
            if (_pendingAsides.get(pendingKey) !== attempt.serial)
                return;
            _pendingAsides.delete(pendingKey);
            if (generation !== link.generation || !_asides.includes(attempt) || !_owns(attempt.id, attempt.key))
                return;
            const answer = ok && typeof data?.text === "string" ? data.text.trim() : "";
            const error = answer ? "" : ok ? "No answer returned" : "Side question failed: " + P.statusReason(status);
            _asides = _asides.map(item => item === attempt ? Object.assign({}, item, {pending:false, answer, error}) : item);
        });
        return true;
    }

    function branchSession(): bool {
        const s = activeSession;
        if (!online || !s?.sessionID || _deleting[s.key] || _syncing || _recovery?.key === s.key) {
            toast("Branch requires a loaded, saved session");
            return false;
        }
        return actions.branch(s);
    }

    function send(text: string, skills = [], files = []): bool {
        const invalid = /^\/(branch|delete)\s/i.exec(text.trim());
        if (invalid) {
            toast("/" + invalid[1].toLowerCase() + " does not accept arguments");
            return false;
        }
        if (/^\/btw(?:\s|$)/i.test(text.trim())) {
            if (skills.length || files.length) {
                toast("Remove attachments before using /btw");
                return false;
            }
            return askAside(text.trim().slice(4).trim());
        }
        return _submit(text, false, skills, files);
    }

    function sendShell(key: int, id: string, command: string): bool {
        if (activeSession?.key !== key || activeSession.sessionID !== id || !command.trim())
            return false;
        return _submit(command, false, [], [], "", true);
    }

    function _runShell(id: string, command: string): void {
        Api.shell(root, id, command, (ok, data, status, generation, dispatched) => {
            if (!ok)
                toast(status || dispatched === false ? "Could not run the shell command" + (status ? " (HTTP " + status + ")" : "")
                    : "Shell command not confirmed. Check the conversation before running it again.");
        });
    }

    function _submit(text: string, deferred: bool, skills = [], files = [], localID = "", shell = false): bool {
        if (!online)
            return false;
        const body = shell ? text : text.trim();
        const s = activeSession;
        const refusal = !body ? "Enter a message" : !s ? "No session to send to" : !s.sessionID && s.status !== "draft" ? "The session is still being created"
            : actions.sendRefusal(s, true, _recovery?.key === s.key && !!_metadata[s.sessionID] && !_promptTurns[s.sessionID]?.check);
        if (refusal) {
            toast(refusal);
            return false;
        }
        if (_recovery?.key === s.key || (!deferred && _deferred.length)) {
            if (shell) {
                toast("Wait for the conversation to finish loading before running a command.");
                return false;
            }
            if (recoveryFailed) {
                toast("Retry loading the conversation before sending.");
                return false;
            }
            _deferred = _deferred.concat({ key: s.key, id: s.sessionID, localID: "local:" + (++_promptSeq), text: body, skills, files });
            return true;
        }
        if (!s.sessionID && !s.model && Preferences.opencodeDefaultModel && _modelLoad) {
            toast(_modelLoad.failed ? "Could not check the default model. Reopen the panel or choose a model."
                : "Waiting for the default model. Send again when it loads.");
            return false;
        }
        const key = s.key;
        if (shell && s.sessionID) {
            _runShell(s.sessionID, body);
            return true;
        }
        const queued = shell ? { local: "", started: false } : _queue(activeIndex, body, files, localID);
        const local = queued.local, started = queued.started;
        if (s.sessionID) {
            _touch(s.sessionID);
            _prompt(key, body, local, started, null, skills, files);
            return true;
        }
        const creation = _creating[key] = {
            key, body, local, started, skills, files, shell, origin: link.generation, directory: s.directory, deadline: Date.now() + 30000
        };
        if (shell)
            _put(activeIndex, Object.assign({}, s, { status: "thinking" }));
        createWatch.start();
        Api.create(root, P.NEW_SESSION_AGENT, s.directory, P.parseModelRef(s.model), (ok, data) => {
            if (_creating[key] !== creation)
                return;
            creation.created = ok ? data : null;
            if (!P.validCreation(creation.created, creation.directory)) {
                _finishCreation(creation, null);
                return;
            }
            _verifyCreation(creation);
        });
        return true;
    }

    function _invalidateCreations(conflicts: var): void {
        for (const key in _creating) {
            const creation = _creating[key];
            if (creation.created && conflicts(creation.created.id))
                _finishCreation(creation, null);
        }
    }

    function _retireCreation(key: int): void {
        const creation = _creating[key];
        if (!creation)
            return;
        delete _creating[key];
        if (creation.cancel)
            creation.cancel();
        if (!Object.keys(_creating).length)
            createWatch.stop();
    }

    function _creationIndex(creation: var): int {
        const i = P.indexOfKey(sessions, creation.key);
        const tab = sessions[i];
        return tab && !tab.sessionID && (creation.shell || tab.messages.some(m => m.id === creation.local)) ? i : -1;
    }

    function _finishCreation(creation: var, info: var): void {
        const { key, started, body, local } = creation;
        if (_creating[key] !== creation)
            return;
        _retireCreation(key);
        const i = _creationIndex(creation);
        if (i < 0)
            return;
        const expired = Date.now() >= creation.deadline;
        if (!info || expired || info.id !== creation.created?.id || _indexOf(info.id) >= 0 || info.revert) {
            _sendFailed(key, started, creation.created ? "Could not verify the new session. Check History before sending again."
                : expired ? "Could not create the session: the server did not answer" : "Could not create the session", local);
            if (creation.files.length)
                _restoreFiles("draft:" + key, [{text:body,files:creation.files}]);
            return;
        }
        pending.resetStrangers();
        _touch(info.id);
        const next = Object.assign({}, sessions[i], { sessionID: info.id }, _infoFields(info, sessions[i]));
        if (creation.shell)
            next.status = "idle";
        delete next.draftFailures;
        _put(i, P.observeActivity(next, info.time));
        if (!creation.hidden)
            _registerTab(next,next.directory,false,true);
        _listChanged();
        if (creation.shell) {
            if (online && creation.origin === link.generation && _owns(info.id, key) && !actions.sendRefusal(next))
                _runShell(info.id, body);
            else
                toast("The session changed. Shell command was not sent.");
        } else
            _prompt(key, body, local, started, null, creation.skills, creation.files);
    }

    function _canVerifyCreation(creation: var): bool {
        return _creationIndex(creation) >= 0 && (!creation.created || _indexOf(creation.created.id) < 0)
            && Date.now() < creation.deadline;
    }

    function _verifyCreation(creation: var): void {
        const { key, created, directory } = creation;
        if (!online || _creating[key] !== creation)
            return;
        if (!_canVerifyCreation(creation)) {
            _finishCreation(creation, null);
            return;
        }
        if (!created || creation.generation === link.generation)
            return;
        const generation = creation.generation = link.generation;
        const current = () => online && generation === link.generation && _creating[key] === creation;
        const canSend = () => current() && _canVerifyCreation(creation);
        const paths = { messages: Api.latest(created.id), active: Api.active, info: Api.sessionPath(created.id) };
        const accept = (name, data) => {
            if (!current())
                return false;
            if (name === "active")
                _invalidateCreations(id => id in data);
            if (name === "messages")
                return Array.isArray(data) && !data.length && canSend();
            return canSend() && (name !== "info" || P.unchangedCreation(created, data, directory));
        };
        creation.cancel = Api.readGroup(link, paths, result => {
            if (!current())
                return;
            const fresh = result && P.freshCreation(created, result.info, directory, result.active, result.messages);
            _finishCreation(creation, fresh ? result.info : null);
        }, canSend, accept);
    }

    function _queue(index: int, body: string, files = [], localID = ""): var {
        const viewed = panelVisible && index === activeIndex;
        const s = viewed ? P.invalidateTextGenerations(sessions[index]) : sessions[index];
        const local = localID || "local:" + (++_promptSeq);
        const started = !P.isBusy(s.status);
        const base = started ? _consumePrevious(s) : s;
        const next = P.beginPrompt(base, local, viewed, started ? body : undefined);
        const row = { id: local, localID: local, role: "user", text: body, streaming: false, inbox: true };
        if (files.length) {
            row.attachments = files.length;
            row.fileTags = P.fileTags(files);
            if (next.actionTurn?.id === local) next.actionTurn.attachments = files.length;
        }
        _put(index, Object.assign(next, {
            status: started ? "thinking" : s.status,
            doneAt: started ? 0 : s.doneAt,
            messages: viewed ? next.messages.concat(row) : s.messages
        }));
        return { local: local, started: started };
    }

    function _actionResult(sessionID: string, text: string, context: var, resend: bool, refresh: bool): void {
        const i = _indexOf(sessionID);
        if (i < 0 || !context || context.key !== sessions[i].key || context.used)
            return;
        context.used = true;
        const owner = context.owner;
        if (!resend || !online || context.generation !== link.generation || _recovery?.id === sessionID) {
            _offerEdit(sessionID, text, owner, refresh);
            return;
        }
        const refusal = actions.sendRefusal(sessions[i]);
        if (refusal) {
            _offerEdit(sessionID, text, owner, refresh);
            toast(refusal);
            return;
        }
        const queued = _queue(i, text);
        _touch(sessionID);
        _prompt(sessions[i].key, text, queued.local, queued.started, owner);
    }

    function _waitingForPrompt(id: string): bool {
        const group = _sending[id];
        return !!group && group.waiting && _owns(id, group.key);
    }

    function _checkPrompts(): void {
        if (!online)
            return;
        const now = Date.now();
        let watching = false;
        Object.keys(_sending).forEach(id => {
            const group = _sending[id];
            if (!_waitingForPrompt(id))
                return;
            group.items.forEach(item => {
                if (item.state !== "pending")
                    return;
                if (item.deadline > now)
                    watching = true;
                else
                    _promptResult(id, group, item, "uncertain", null, false);
            });
        });
        if (watching)
            promptWatch.start();
        else
            promptWatch.stop();
    }

    function _prompt(key: int, text: string, local: string, started: bool, owner = null, skills = [], files = []): void {
        const tab = sessions[P.indexOfKey(sessions, key)];
        const id = tab.sessionID;
        delete _idle[id];
        if (key === _activeKey)
            _displayRead = null;
        delete _doneUnseen[id];
        if (started && panelVisible) {
            _starting[id] = Date.now();
            startingWatch.restart();
        }
        if (_messageLoads[id]?.open)
            _reload[id] = "deferred";
        _cancelMessages(id);
        const group = _sending[id] || { key, generation: link.generation, items: [] };
        if (started || !_sending[id] || !_promptTurns[id])
            _promptTurns[id] = { key, started, initialIdle: tab.idleAt || 0 };
        const turn = _promptTurns[id];
        turn.mark = _touched[id];
        turn.waiting = true;
        const item = { text, files, owner, local, turn, deadline: Date.now() + 30000, state: "pending" };
        group.items.push(item);
        group.waiting = true;
        _sending[id] = group;
        promptWatch.start();
        item.id = "msg_qs" + Date.now().toString(36) + Math.random().toString(36).slice(2) + local.slice(6);
        Api.prompt(root, id, item.id, text, (ok, data, status, gen, dispatched, delayed) => {
            if (item.state === "lost")
                return;
            const lost = dispatched !== false && (!status || status >= 500);
            _promptResult(id, group, item, ok ? "accepted" : lost ? "lost" : "rejected", data?.id, dispatched === false, delayed);
        }, skills, files);
    }

    function _checkSession(id: string): void {
        const turn = _promptTurns[id];
        if (!turn?.check || turn.check.mark !== _touched[id]) {
            actions.check(id, null);
            return;
        }
        const check = turn.check = { generation: link.generation, mark: _touched[id], refresh: turn.check.refresh };
        actions.check(id, null, data => {
            if (!P.validActivity(data, id) || _promptTurns[id] !== turn || check.mark !== _touched[id]
                    || turn.check !== check || check.generation !== link.generation)
                return;
            check.validated = true;
            if (check.refresh)
                pending.refresh(true);
        });
    }

    function _promptResult(id: string, group: var, item: var, state: string, serverID: var, unsent: bool, delayed = false): void {
        const late = item.state === "uncertain" || (item.state === "lost" && state === "accepted");
        if (_sending[id] !== group || (!late && item.state !== "pending"))
            return;
        const attempt = _recovery?.key === group.key && !recoveryFailed ? _recovery : null;
        _invalidateSendCheck(id);
        if (attempt?.inbox.has(item.id) && (state === "lost" || state === "uncertain")) {
            state = "accepted";
            serverID = item.id;
        }
        if (attempt && !delayed && state === "accepted" && serverID === item.id && !attempt.cancelled.has(item.id))
            attempt.inbox.set(item.id, { id: item.id, payload: { text: item.text, files: item.files } });
        item.state = state;
        group.waiting = group.items.some(p => p.state === "pending");
        group.uncertain = group.items.some(p => p.state === "uncertain" || p.state === "lost");
        const turn = item.turn;
        turn.waiting = group.items.some(p => p.turn === turn && p.state === "pending");
        turn.uncertain = group.items.some(p => p.turn === turn && (p.state === "uncertain" || p.state === "lost"));
        if (state === "accepted")
            turn.accepted = true;
        const i = _indexOf(id);
        const current = i >= 0 && sessions[i].key === group.key;
        const settled = !group.waiting && !group.uncertain;
        if (settled)
            delete _sending[id];
        const reconnect = group.generation !== link.generation;
        const turnSettled = turn === _promptTurns[id] && !turn.waiting && !turn.uncertain;
        const held = _observations[id]?.result;
        const observed = !!held && (reconnect || _syncing || !!turn.check);
        const validate = late || (settled && reconnect) || (turnSettled && (reconnect || !!turn.check || observed));
        if (current && turnSettled && !validate && turn.started && held?.waiting && held.outcome === "succeeded") {
            if (!turn.accepted)
                _put(i, _consumePrevious(sessions[i]));
            _retireResult(id);
        }
        if (validate && turn === _promptTurns[id] && (turn.accepted || !turn.uncertain))
            turn.check = { mark: _touched[id] };
        if (i >= 0 && (validate || unsent || !current)) {
            if (_metadata[id])
                _checkMetadata(id);
            else if (!_syncing || _syncActivity || Object.keys(_metadata).length)
                _checkSession(id);
        }
        if (settled || group.uncertain)
            _sendingChanged();
        if (!current || sessions[i]?.key !== group.key)
            return;

        if (state === "accepted" && P.isServerID(serverID))
            actions.observePrompt(id, serverID, item.local);
        const failedStart = turn === _promptTurns[id] && turn.started && !turn.waiting && !turn.accepted && turn.mark === _touched[id];
        if (failedStart) {
            delete _starting[id];
            if (!turn.uncertain) {
                turn.rejected = _syncing || observed || validate;
                turn.withheldAt = null;
            }
        }
        if (late && state === "accepted" && !sessions[i].messages.some(m => m.role === "user" && m.id === serverID)) {
            _cancelMessages(id);
            _reload[id] = "deferred";
        }
        if (!late || sessions[i].terminalPrompt === item.local)
            _publishPrompt(i, item, serverID, failedStart, late, group.inbox);
        if (state === "accepted" && !_idle[id] && !sessions[i].executing)
            _patch(id, { provisional: true });
        if (settled)
            _trim();
        if (_deferred[0]?.key === group.key && !_recovery) {
            if (state === "accepted")
                _drainDeferred();
            else
                _restoreDeferred();
        }
        if (_promptTurns[id]?.waiting)
            return;
        if (validate || observed || ((reconnect || group.reconcile) && !group.uncertain) || (group.uncertain && P.isBusy(sessions[i].status))) {
            if (!_syncing || _syncActivity)
                pending.refresh(true);
        } else if (_reload[id] === "deferred" && !_syncing) {
            _loadMessages(id);
        } else if (_earlierDemand?.id === id)
            _resumeEarlier();
    }

    function _publishPrompt(i: int, item: var, serverID: var, failedStart: bool, late: bool, inbox: var): void {
        const s = sessions[i];
        const deleted = item.state === "accepted" && P.isServerID(serverID) && actions.wasRemoved(s.sessionID, serverID);
        const confirmed = item.state === "accepted" && typeof serverID === "string" && !!serverID && !deleted;
        const viewed = panelVisible && i === activeIndex;
        let next = Object.assign({}, s);
        if (late) {
            _put(i, P.resolveTerminal(next, confirmed && serverID, false, viewed));
            return;
        }
        const at = deleted || viewed ? s.messages.findIndex(m => m.role === "user" && m.id === item.local) : -1;
        if (deleted && s.rewound === serverID)
            delete next.rewound;
        if (s.actionTurn?.id === item.local && (!confirmed || at < 0 || !P.isServerID(serverID)))
            delete next.actionTurn;
        const accepted = confirmed && P.isServerID(serverID) ? serverID : "";
        P.settlePrompt(next, item.local, accepted, item.state === "rejected");
        if (accepted) {
            if (at < 0 || s.pausedText || s.inheritedText || s.compaction) {
                next.acknowledged = new Map(s.acknowledged);
                next.acknowledged.set(item.local, serverID);
            }
        } else {
            const retiredPrompt = s.pendingTurn?.prompt === item.local;
            if (at < 0 && s.messages.some(m => m.role === "user" && m.id === item.local)) {
                next.acknowledged = new Map(s.acknowledged);
                next.acknowledged.set(item.local, null);
            }
            if (s.pausedText?.user === item.local)
                next.pausedText = null;
            if (s.inheritedText)
                next.inheritedText = P.filterInherited(s.inheritedText, part => part.user === item.local);
            if (s.compaction) {
                const events = P.filterCompactions(s.compaction, entry => entry.user === item.local, retiredPrompt);
                if (events)
                    next.compaction = events;
                else
                    delete next.compaction;
            }
        }
        if (at >= 0) {
            next.messages = P.publishPrompts(P.invalidateTextGenerations(s).messages, new Map([[item.local, confirmed ? serverID : null]]));
            if (accepted && !s.messages.some(m => P.transcriptKey(m) === serverID))
                P.acknowledgeAnswers(next, next.messages, item.local, serverID);
        }
        if (accepted && inbox?.has(accepted))
            next = P.resolveInbox(next, accepted, !inbox.get(accepted), !viewed, inbox);
        if (s.terminalPrompt === item.local)
            _put(i, P.resolveTerminal(next, confirmed && serverID, item.state === "uncertain", viewed));
        else if (at >= 0 || next.actionTurn !== s.actionTurn || next.rewound !== s.rewound || next.pausedText !== s.pausedText || next.inheritedText !== s.inheritedText
                || next.acknowledged !== s.acknowledged || next.compaction !== s.compaction || next.pendingTurn !== s.pendingTurn
                || next.textCursor !== s.textCursor || next.sentPrompt !== s.sentPrompt || next.skippedText !== s.skippedText)
            _put(i, next);
        if (!confirmed || at < 0)
            _reload[s.sessionID] = "deferred";
        if ((item.state === "lost" || item.state === "uncertain") && _recovery?.key === s.key && !_recovery.inboxReady && !recoveryFailed) {
            _recovery.unconfirmed = (_recovery.unconfirmed || []).concat(item);
            return;
        }
        if (item.state !== "accepted") {
            _sendFailed(s.key, failedStart, item.state === "rejected" ? "Could not send the message"
                : "Could not confirm the message. Check the conversation before sending again.", item.local);
            _restoreFiles(s.sessionID, [item]);
        }
        item.text = "";
        item.owner = null;
    }

    function _sendFailed(key: int, started: bool, text: string, local = ""): void {
        const i = P.indexOfKey(sessions, key);
        const s = sessions[i];
        const viewed = !s.sessionID || (panelVisible && i === activeIndex);
        _put(i, P.sendFailed(viewed ? P.invalidateTextGenerations(s) : s, started, text, Date.now(), !viewed, local));
        _trim();
        toast(text);
    }

    function stop(): void {
        const s = activeSession;
        if (!online || !s || !s.sessionID)
            return;
        const id = s.sessionID;
        const targets = P.stopTargets(s).filter(target => sessions[pending.ownerIndex(target)]?.key === s.key);
        if (_deleteRequest?.id === id)
            _deleteRequest = null;
        _restoreDeferred();
        targets.forEach(target => Api.interrupt(root, target, (ok, data, status, gen) => {
            if (gen !== link.generation || !_owns(id, s.key))
                return;
            if (!ok) {
                toast("Could not stop the session");
            } else if (target === id && data && data.interrupted === false) {
                delete _starting[id];
                pending.refresh(true);
            }
        }));
    }

    function resendQueued(): void {
        const s = activeSession;
        if (!canResendQueued || resending)
            return;
        const refusal = actions.sendRefusal(s);
        if (refusal) {
            toast(refusal);
            return;
        }
        const id = s.sessionID, attempt = { id };
        const expected = new Set(queuedMessages.map(row => row.id));
        _resend = attempt;
        resendWatch.restart();
        const current = () => _resend === attempt && resending && canResendQueued;
        const settle = (ok, data, status) => {
            if (ok || status === 409 || _resend !== attempt)
                return;
            _resend = null;
            toast("Could not resend the queued messages");
        };
        Api.read(link, Api.inbox(id), (ok, rows) => {
            if (!current())
                return;
            const users = ok && P.pendingUsers(rows, id, new Set());
            if (!users) {
                settle(false, null, 0);
                return;
            }
            if (users.size !== expected.size || queuedCount !== expected.size
                    || queuedMessages.some(row => !expected.has(row.id) || !users.has(row.id))) {
                _beginRecovery(activeSession);
                _loadMessages(id);
                return;
            }
            const held = Array.from(users.values()).filter(row => row.delivery === "queue");
            if (held.length)
                held.forEach(row => Api.steer(root, id, row.id, settle));
            else
                Api.resumeInbox(root, id, settle);
        });
    }

    Timer {
        id: resendWatch
        interval: 10000
        onTriggered: root._resend = null
    }

    function renameSession(title: string): bool {
        const s = activeSession;
        if (!online || !s?.sessionID || _deleting[s.key] || !title.trim()) {
            toast("Rename requires a saved session and a title");
            return false;
        }
        Api.rename(root, s.sessionID, title.trim(), ok => {
            if (!ok && _owns(s.sessionID, s.key))
                toast("Could not rename the session");
        });
        return true;
    }

    function setModel(ref: string): void {
        const s = activeSession;
        const model = P.parseModelRef(ref);
        if (!online || !s || !model)
            return;
        const text = P.formatModelRef(model);
        const id = s.sessionID;
        if (!id) {
            if (s.status !== "draft")
                return;
            _put(activeIndex, Object.assign({}, s, { model: text }));
            _listChanged();
            return;
        }
        Api.selectModel(root, id, model, ok => {
            if (!ok && _owns(id, s.key))
                toast("Could not change the model");
        });
    }

    function setEffort(variant: string): void {
        const ref = activeSession ? P.parseModelRef(activeSession.model) : null;
        if (!ref)
            return;
        if (!variant || variant === "default")
            delete ref.variant;
        else if (P.hasVariant(models, ref, variant))
            ref.variant = variant;
        else
            return;
        setModel(P.formatModelRef(ref));
    }

    function _canCompact(s: var): bool {
        const id = s?.sessionID;
        return online && !_syncing && !!id && _recovery?.id !== id && s.status === "idle" && !s.executing && !s.provisional
            && !s.permission && !s.form && !s.refreshFailed && !_deleting[s.key] && !_edits[id]
            && !_sending[id] && !_promptTurns[id]?.check && !acting[id] && !actions.sendRefusal(s, false);
    }

    function compact(): void {
        const s = activeSession;
        if (!_canCompact(s))
            return;
        const id = s.sessionID, view = _viewSeq, mark = _touched[id], generation = link.generation;
        const request = ++_compactRequest;
        _compactAsked = id;
        compactWait.restart();
        actions.compact(id, () => generation === link.generation && view === _viewSeq && mark === _touched[id]
            && activeSession?.key === s.key && activeSession.sessionID === id && _canCompact(activeSession), () => {
            if (_compactRequest === request && _compactAsked === id)
                _compactAsked = "";
        });
    }

    function exportSession(): void {
        if (!Preferences.opencodeExport)
            return;
        const s = activeSession;
        if (online && s && s.sessionID && !exporter.start(s.sessionID, home + "/Downloads/" + P.exportFileName(s.title, new Date())))
            toast(exporter.running ? "An export is already running" : "Could not export the session");
    }

    property var sendingForms: ({})

    property var _formFiles: Object.create(null)

    function releaseFormFiles(paths: var): void {
        discardFiles(paths.filter(path => !_formFiles[path]));
        for (const path of paths)
            if (_formFiles[path] === "sent") _formFiles[path] = "left";
    }

    function answerForm(form: var, answer: var, owned = []): void {
        const s = activeSession;
        const deletion = _deleteRequest;
        if (deletion?.submitted && deletion.form === form?.id && !_choseDelete(answer))
            _deleteRequest = null;
        if (!online || !form?.id || !form.sessionID || s?.permission || s?.form?.id !== form.id
                || s.form.sessionID !== form.sessionID || sendingForms[form.id])
            return;
        if (deletion && (deletion.id === s.sessionID || deletion.id === form.sessionID)) {
            const exact = deletion.form === form.id && deletion.id === s.sessionID && deletion.id === form.sessionID
                && _confirmsDeletion(deletion, s.form.fields) && _confirmsDeletion(deletion, form.fields);
            if (exact && _choseDelete(answer)) {
                deletion.submitted = true;
                deletion.replied = false;
            } else {
                _deleteRequest = null;
                if (!exact && answer?.q0 === "Delete")
                    toast("Delete confirmation was not recognized. Nothing will be deleted.");
            }
        }
        sendingForms = Object.assign({}, sendingForms, { [form.id]: true });
        const sent = owned.filter(path => !_formFiles[path]);
        for (const path of sent) _formFiles[path] = "sent";
        Api.answerForm(root, form, answer, (ok, data, status) => {
            if (!ok && status >= 400) {
                discardFiles(sent.filter(path => _formFiles[path] === "left"));
                for (const path of sent) delete _formFiles[path];
            } else for (const path of sent) _formFiles[path] = "kept";
            const left = Object.assign({}, sendingForms);
            delete left[form.id];
            sendingForms = left;
            const current = sessions[P.indexOfKey(sessions, s.key)]?.form;
            if (deletion?.submitted) {
                const live = deletion === _deleteRequest;
                if (!ok && live && current?.id === form.id) {
                    deletion.submitted = false;
                } else {
                    if (live)
                        _deleteRequest = null;
                    if (ok && live && online && panelVisible && activeSession?.key === s.key && activeSession.sessionID === deletion.id) {
                        deleteSession(activeIndex);
                        return;
                    }
                    toast("Delete confirmation expired. The session was not deleted. Run /delete again.");
                }
            }
            if (current?.id !== form.id || current.sessionID !== form.sessionID) return;
            if (!ok) {
                toast("Could not submit the question response. Check your answers and retry.");
                formReplyFailed(form.id);
            } else pending.refresh(true);
        });
    }

    function replyPermission(requestID: string, decision: string): void {
        pending.reply(activeSession, requestID, decision);
    }

    function clearRevert(sessionID: string): void {
        if (!online) return;
        const s = _session(sessionID);
        if (s && s.revert?.reviewFiles)
            toast(P.sendBlock(s, false));
        else if (s && s.revert)
            actions.clear(sessionID, s.revert.messageID);
    }

    function copy(text: string, done: var): void {
        clipboard.copy(text, done);
    }

    function copyText(text: string): void {
        clipboard.copy(text, ok => toast(ok ? "Copied to clipboard" : "Could not copy"));
    }

    function _session(sessionID: string): var {
        return sessionID ? _tab(sessionID) ?? null : activeSession;
    }

    function _showActionHistory(sessionID: string, messages: var, boundary = "", retained = false): void {
        if (!retained) {
            _cancelMessages(sessionID);
            delete _reload[sessionID];
            if (sessionID === activeSession?.sessionID)
                _displayRead = null;
        }
        const i = _indexOf(sessionID);
        if (i < 0)
            return;
        const s = sessions[i];
        let clean = P.invalidateTextGenerations(s);
        if (boundary) {
            const cut = actions.applyCut(sessionID, boundary, clean);
            clean = Object.assign({}, clean, P.shellCut(clean, cut, _recovery));
            messages = cut.messages;
        }
        const inactive = s.key !== _activeKey;
        if (!online || (inactive && (s.earlier !== "" || messages.length > Api.HISTORY_PAGE_SIZE
                || messages.length > clean.messages.length
                || !messages.every((m, j) => P.transcriptKey(m) === P.transcriptKey(clean.messages[j]))))) {
            if (s.messages.length || s.pausedText || s.inheritedText || s.textCursor || s.compaction || s.acknowledged || s.pendingTurn || s.actionTurn || s.sentPrompt)
                _put(i, P.forgetTranscript(clean));
            return;
        }
        let earlier = "";
        let confirmed;
        if (boundary) {
            const lostPage = s.earlier !== "";
            if (lostPage && s.key === _activeKey)
                _reload[sessionID] = "deferred";
            earlier = lostPage ? undefined : s.earlier;
            confirmed = P.truncateRange(clean.confirmed, messages, boundary);
        } else {
            confirmed = P.confirmedRange(messages);
            if (inactive)
                messages = clean.messages.slice(0, messages.length);
        }
        _put(i, Object.assign({}, P.forgetTranscript(clean), { messages, earlier, confirmed }));
        _trim();
    }

    function _offerEdit(sessionID: string, text: string, owner: var, refresh: bool): void {
        if (!_syncing && refresh)
            _loadMessages(sessionID, true);
        _keepEdit(sessionID, text, owner);
    }

    function _keepEdit(sessionID: string, text: string, owner: var, files = []): void {
        const pending = _edits[sessionID] || [];
        pending.unshift({ owner, text, files });
        _edits[sessionID] = pending;
        _editsChanged();
        if (online)
            composeText(text, sessionID);
    }

    function takeEdit(sessionID: string, owner: var, files = []): string {
        const pending = _edits[sessionID];
        if (!pending)
            return "";
        const mine = edit => !edit.owner || edit.owner === owner || edit.owner.retired;
        const text = pending.filter(mine).map(edit => {
            if (edit.files) files.push(...edit.files);
            return edit.text;
        }).join("\n\n");
        const left = pending.filter(edit => !mine(edit));
        if (left.length)
            _edits[sessionID] = left;
        else
            delete _edits[sessionID];
        _editsChanged();
        return text;
    }

    function editAndResend(messageID: string, sessionID: string, owner: var): void {
        const s = _session(sessionID);
        if (online && s && _recovery?.id !== sessionID)
            actions.edit(s, messageID, { key: s.key, generation: link.generation, owner: owner });
    }

    function retryMessage(messageID: string, sessionID: string, owner: var): void {
        const s = _session(sessionID);
        if (online && s && _recovery?.id !== sessionID)
            actions.retry(s, messageID, { key: s.key, generation: link.generation, owner: owner });
    }

    function forkAt(messageID: string, sessionID: string): void {
        if (online)
            actions.fork(_session(sessionID), messageID);
    }

    FileView {
        id: stateFile
        path: root._statePath
        blockLoading: true
        watchChanges: false
        printErrors: false
    }

    Tabs {
        id: sharedTabs
        home: root.home
        onSnapshotChanged: Qt.callLater(root._reconcileTabs)
        onProblem: message => root.toast(message)
    }

    Process {
        id: stateWriter

        onExited: (exitCode, exitStatus) => {
            const written = root._writingState;
            root._writingState = "";
            if (exitCode === 0)
                root._savedState = written;
            else
                console.warn("Opencode: could not write", root._statePath);
            if (written !== root._desiredState)
                root._writeState();
        }
    }

    Timer {
        id: metadataWait
        interval: 10000
        onTriggered: link.syncFailed("Could not check the open sessions")
    }

    Timer {
        id: metadataRetry
        interval: 500
        onTriggered: Object.keys(root._metadata).forEach(id => {
            if (root._metadata[id]?.retry)
                root._checkMetadata(id);
        })
    }

    Timer {
        id: startingWatch
        interval: P.STARTING_MS + 200
        onTriggered: {
            const expired = P.expiredStarting(root._starting, Date.now());
            expired.forEach(id => delete root._starting[id]);
            if (Object.keys(root._starting).length)
                startingWatch.restart();
            if (expired.length)
                pending.refresh(true);
        }
    }

    Timer {
        id: promptWatch
        interval: 1000
        repeat: true
        onTriggered: root._checkPrompts()
    }

    Timer {
        id: createWatch
        interval: 1000
        repeat: true
        onTriggered: {
            const now = Date.now();
            for (const key in root._creating) {
                const creation = root._creating[key];
                if (creation.deadline <= now)
                    root._finishCreation(creation, null);
            }
        }
    }

    Timer {
        id: compactWait
        interval: P.ACTION_MS
        running: !!root._compactAsked
        onTriggered: root._compactAsked = ""
    }

    IpcHandler {
        target: "opencode"

        function status(): string {
            return root.connection + " " + root.serverVersion;
        }

        function eventCount(): string {
            return String(link.eventCount);
        }

        function sessions(): string {
            return JSON.stringify(root.railSessions.map(s => ({
                sessionID: s.sessionID,
                directory: s.directory,
                model: s.model,
                status: s.status,
                messages: s.messages.length,
                title: s.title,
                active: s.sessionID ? s.sessionID === root._rootID(root.activeSession) : s.key === root._activeKey,
                unseen: P.isUnread(s),
                permission: s.permission ? s.permission.id : "",
                form: s.form ? s.form.id : ""
            })));
        }

        function session(index: int): string {
            return JSON.stringify(P.ipcSession(root.railSessions[index] ?? null, P.IPC_REPLY_MAX));
        }

        function messages(index: int, first: int, count: int): string {
            return JSON.stringify(P.ipcMessages(root.railSessions[index] ?? null, first, count, P.IPC_REPLY_MAX));
        }

        function messageText(index: int, at: int, offset: int): string {
            return JSON.stringify(P.ipcMessageText(root.railSessions[index] ?? null, at, offset, P.IPC_REPLY_MAX));
        }

        function send(text: string): void {
            root.send(text);
        }

        function newSession(dir: string): void {
            root.newSession(dir);
        }

        function openSession(sessionID: string): void {
            root.openSession(sessionID);
        }

        function deleteSession(i: int): void {
            root.deleteSession(P.indexOfKey(root.sessions, root.railSessions[i]?.key));
        }

        function activate(i: int): void {
            root.activate(P.indexOfKey(root.sessions, root.railSessions[i]?.key));
        }

        function stop(): void {
            root.stop();
        }

        function setModel(ref: string): void {
            root.setModel(ref);
        }

        function replyPermission(requestID: string, decision: string): void {
            root.replyPermission(requestID, decision);
        }

        function setEffort(variant: string): void {
            root.setEffort(variant);
        }

        function compact(): void {
            root.compact();
        }

        function exportSession(): void {
            root.exportSession();
        }
    }
}
