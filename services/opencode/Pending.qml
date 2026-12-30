pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../OpencodeProtocol.js" as P
import "Api.js" as Api

Scope {
    id: root

    required property var link
    required property var sessions
    required property var touched
    required property bool shown

    signal activeObserved(var running)
    signal active(var running, var marks, var stamp)
    signal listed(var updates)
    signal told(string text)
    signal replyFailed(string requestID)

    property var askers: ({})
    property var _verified: []
    property var _decisions: []
    property var _publishedDecisions: []
    property bool _publishingDecisions: false
    property var _forms: []

    property var _parents: ({})
    property var runningIDs: []

    function activity(id: string, running: bool): void {
        if (_status) _status.changes.set(id,running);
        if (_peek) _peek.set(id,running);
        if (running !== runningIDs.includes(id))
            runningIDs = running ? runningIDs.concat([id]) : runningIDs.filter(key => key !== id);
    }
    property var _tabs: []
    property var _strangers: ({})
    property var _unresolved: new Set()
    property int _gen: 0
    property double _statusOrder: 0
    property bool _reconcileDue: false
    property var _status: null
    property var _peek: null
    property var _reads: []
    property var _collisions: []
    property int _reviewSeq: 0
    property var _dirty: Object.create(null)
    property int _failures: 0

    function ownerIndex(sessionID: string): int {
        return P.ownerOf(sessionID, sessions, _parents);
    }

    function noteParent(child: string, parent: string, info = null): void {
        _retire(read => read.lookup === child);
        const previous = sessions[ownerIndex(child)]?.key;
        const known = _parents[child];
        const changed = known && known !== parent;
        if (known !== parent) _setParent(child, parent);
        if (info) _about(child,info);
        delete _strangers[child];
        const current = sessions[ownerIndex(child)];
        const moved = changed && previous !== current?.key;
        if (moved)
            _prune(false);
        const waiting = _waitingIn(child);
        if (moved || waiting.length) {
            if (current)
                _listBranch(child);
            else if (moved)
                _discover(child, []);
            else
                waiting.forEach(id => _discover(id, []));
        }
    }

    function _setParent(child: string, parent: string): void {
        const next = Object.assign({}, _parents);
        next[child] = parent;
        _parents = next;
    }

    function forget(sessionID: string): void {
        const gone = _branch(sessionID);
        _retire(read => gone.includes(read.lookup));
        _parents = P.pruneParents(_parents, sessionID);
        gone.forEach(id => {
            activity(id,false);
            _unresolved.delete(id);
            if (_status)
                _status.forgotten.add(id);
            delete _strangers[id];
            if (askers[id])
                _about(id, null);
        });
        _prune(false);
    }

    function describe(sessionID: string): void {
        if (!sessionID || askers[sessionID] || _reads.some(r => r.origin === sessionID && !r.kind))
            return;
        const read = _read(Api.sessionPath(sessionID), (ok, data) => {
            if (ok && data?.id === sessionID)
                _about(sessionID, data);
        });
        read.key = sessions[ownerIndex(sessionID)].key;
        read.origin = sessionID;
    }

    function _about(sessionID: string, info: var): void {
        const next = Object.assign({}, askers);
        if (info)
            next[sessionID] = { agent: typeof info.agent === "string" ? info.agent : "", title: typeof info.title === "string" ? info.title : "" };
        else
            delete next[sessionID];
        askers = next;
    }

    function _setDecisions(next: var): void {
        _decisions = next;
        if (_publishingDecisions)
            return;
        _publishingDecisions = true;
        try {
            while (_publishedDecisions !== _decisions)
                _publishedDecisions = _decisions;
        } finally {
            _publishingDecisions = false;
        }
    }

    function answers(key: int): var {
        const result = Object.create(null);
        _publishedDecisions.forEach(sent => {
            if (sent.key === key)
                result[sent.ask.id] = sent.decision;
        });
        return result;
    }

    function _rememberForm(key: int, origin: string, form: var, closedID: var): void {
        _forms = _forms.filter(entry => entry.key !== key || entry.form.sessionID !== origin
            || (!form && closedID !== undefined && entry.form.id !== closedID));
        if (form?.id)
            _forms.unshift({ key, form: P.formInfo(form, origin) });
    }

    function _remainingForm(key: int): var {
        return _forms.find(entry => entry.key === key && sessions[ownerIndex(entry.form.sessionID)]?.key === key)?.form ?? null;
    }

    function _owned(tab: var): var {
        const mine = r => sessions[ownerIndex(r.sessionID)]?.key === tab.key;
        return {
            owner: tab.sessionID, id: tab.sessionID,
            permissions: P.asksOf(tab).filter(mine),
            form: tab.form && mine(tab.form) ? tab.form : _remainingForm(tab.key)
        };
    }

    function _merged(tab: var, result: var): var {
        const next = P.applyPending([tab], [result])[0];
        if (next.form?.sessionID !== result.form?.sessionID)
            return Object.assign({}, next, { form: result.form });
        return next;
    }

    function _prune(defer: bool): void {
        for (const id in _dirty)
            if (sessions[ownerIndex(id)]?.key !== _dirty[id].key)
                delete _dirty[id];
        _retire(read => read.lookup ? ownerIndex(read.lookup) >= 0
                                   : sessions[ownerIndex(read.origin)]?.key !== read.key);
        _collisions = _collisions.filter(c => sessions[ownerIndex(c.origin)]?.key === c.key);
        const cleared = new Set(_collisions.filter(c => sessions[ownerIndex(c.blocker)]?.key !== c.key).map(c => c.key));
        _forms = _forms.filter(entry => sessions[ownerIndex(entry.form.sessionID)]?.key === entry.key);
        const updates = [];
        sessions.forEach(tab => {
            const owned = _owned(tab);
            if (owned.permissions.length !== P.asksOf(tab).length || owned.form !== tab.form)
                updates.push(_preferVerified(_merged(tab, owned)));
        });
        if (!updates.length && !cleared.size)
            return;
        if (defer)
            Qt.callLater(_prune, false);
        else {
            if (updates.length)
                listed(updates);
            cleared.forEach(key => _retryCleared(key));
        }
    }

    onSessionsChanged: {
        if (_tabs.length !== sessions.length || sessions.some((s, i) => s.key !== _tabs[i].key || s.sessionID !== _tabs[i].id)) {
            _tabs = sessions.map(s => ({ key: s.key, id: s.sessionID }));
            _prune(true);
        }
        const current = token => {
            const tab = sessions[ownerIndex(token.ask.sessionID)];
            return tab?.key === token.key && P.asksOf(tab).includes(token.ask);
        };
        if (_verified.length)
            _verified = _verified.filter(current);
        if (_decisions.length) {
            const kept = _decisions.filter(current);
            if (kept.length !== _decisions.length)
                _setDecisions(kept);
        }
    }

    function unverify(origin: string): void {
        _verified = _verified.filter(v => v.ask.sessionID !== origin);
        const tab = sessions[ownerIndex(origin)];
        const next = _preferVerified(tab);
        if (next !== tab)
            listed([next]);
    }

    function prepareReview(tab: var, origin: string, ids: var): var {
        const key = tab.key;
        if (!shown || sessions[ownerIndex(origin)]?.key !== key)
            return tab;
        P.asksOf(tab).forEach(ask => {
            if (ask.sessionID === origin && ids.includes(ask.id) && !_verified.some(v => v.key === key && v.ask === ask))
                _verified.push({ key, ask });
        });
        return _preferVerified(tab);
    }

    function reportFailures(key: int, origin: string): void {
        _decisions.filter(d => d.key === key && d.ask.sessionID === origin && d.failed).forEach(sent => _failed(sent));
    }

    function _preferVerified(tab: var): var {
        if (!shown || !tab?.permission || _listing(tab.key, tab.permission.sessionID, "permission"))
            return tab;
        const queue = P.asksOf(tab);
        const ready = queue.filter(ask => sessions[ownerIndex(ask.sessionID)]?.key === tab.key
            && _verified.some(v => v.key === tab.key && v.ask === ask));
        if (!ready.length || ready[0] === tab.permission)
            return tab;
        const asks = ready.concat(queue.filter(ask => !ready.includes(ask)));
        return Object.assign({}, tab, { asks, permission: asks[0] });
    }

    function _failed(sent: var): void {
        if (!_decisions.includes(sent))
            return;
        sent.failed = true;
        if (!shown || !_verified.some(v => v.key === sent.key && v.ask === sent.ask))
            return;
        _setDecisions(_decisions.filter(d => d !== sent));
        replyFailed(sent.ask.id);
        told("Could not answer the permission request");
    }

    function reply(session: var, requestID: string, decision: string): void {
        const asked = session ? session.permission : null;
        if (_publishingDecisions || !shown || !asked || asked.id !== requestID
                || ["once", "always", "reject"].indexOf(decision) < 0)
            return;
        const key = session.key;
        const origin = asked.sessionID;
        const proof = _verified.find(v => v.key === key && v.ask === asked);
        const current = () => {
            const tab = sessions[ownerIndex(origin)];
            return shown && tab?.key === key && tab.permission === asked && asked.sessionID === origin
                && asked.id === requestID && _verified.includes(proof);
        };
        if (!proof || !current()) {
            told("Waiting for the server to confirm this permission request.");
            return;
        }
        const sent = _decisions.find(d => d.key === key && d.ask === asked);
        if (sent) {
            if (sent.decision !== decision)
                told("This request was already answered “" + sent.decision + "”, so “" + decision + "” was not sent");
            return;
        }
        if (decision === "always" && !asked.save.length) {
            told("This request has nothing to save: allow it once or reject it");
            return;
        }
        const token = { key, ask: asked, decision };
        _setDecisions(_decisions.concat([token]));
        if (!_decisions.includes(token))
            return;
        if (!current()) {
            _setDecisions(_decisions.filter(d => d !== token));
            return;
        }
        Api.reply(link, origin, requestID, decision, ok => {
            if (ok || !_decisions.includes(token))
                return;
            _failed(token);
            if (shown)
                refresh(false);
        });
    }

    function resetStrangers(): void {
        _strangers = {};
    }

    function isStranger(sessionID: string): bool {
        return !!_strangers[sessionID];
    }

    function _markStrangers(ids: var): void {
        ids.forEach(id => {
            _unresolved.delete(id);
            _strangers[id] = true;
        });
    }

    function prepareRelay(tab: var, origin: string, ev: var): var {
        if (!shown)
            return null;
        relist.start();
        const kind = ev.type.split(".")[0];
        _supersede(tab.key, origin, kind);
        if (kind === "form") {
            if (ev.type === "form.created") {
                if (ev.data.form?.id)
                    _rememberForm(tab.key, origin, ev.data.form, undefined);
                return null;
            }
            _rememberForm(tab.key, origin, null, ev.data.id);
            if (tab.form && tab.form.sessionID !== origin && sessions[ownerIndex(tab.form.sessionID)]?.key === tab.key)
                return tab.form;
            return _remainingForm(tab.key);
        }
        const asks = P.asksOf(tab);
        if (ev.type === "permission.replied") {
            const request = ev.data.requestID === undefined ? asks.find(r => r.sessionID === origin)?.id : ev.data.requestID;
            if (request && !asks.some(r => r.id === request && r.sessionID !== origin))
                _supersedeIDs(tab.key, [request], origin);
        } else if (ev.data.id && (P.validPermission(ev.data, origin) || !asks.some(r => r.id === ev.data.id))) {
            _supersedeIDs(tab.key, [ev.data.id]);
        }
        return null;
    }

    function _supersede(key: int, origin: string, kind: string): void {
        if (_dirty[origin]?.key !== key)
            _dirty[origin] = { key };
        _dirty[origin][kind] = true;
        if (kind === "permission")
            _collisions = _collisions.filter(c => c.origin !== origin);
        _retire(read => read.key === key && read.origin === origin && read.kind === kind);
    }

    function _supersedeIDs(key: int, ids: var, withdrawnBy = ""): void {
        if (!ids.length)
            return;
        _collisions = _collisions.filter(c => c.key !== key || !ids.includes(c.id) || c.blocker === withdrawnBy);
        _reads.forEach(read => {
            if (read.key !== key || read.kind !== "permission")
                return;
            const snapshot = read.snapshot;
            ids.forEach(id => {
                if (snapshot.superseded.has(id))
                    return;
                const check = snapshot.retry?.get(id);
                if (check?.blocker === withdrawnBy) {
                    if (check.afterWithdrawal)
                        return;
                    _collisions.push(Object.assign({}, check, { afterWithdrawal: true }));
                }
                snapshot.superseded.add(id);
            });
        });
    }

    function _permissionSnapshot(tab: var, origin: string, batch: var, retry: var): var {
        if (!retry)
            _collisions = _collisions.filter(c => c.origin !== origin);
        const snapshot = { batch, retry, superseded: new Set(), cached: new Map() };
        const asks = P.asksOf(tab);
        _reads.forEach(read => {
            if (read.key !== tab.key || read.kind !== "permission")
                return;
            for (const ask of asks) {
                if (ask.sessionID === origin)
                    read.snapshot.cached.set(ask.id, origin);
                if (read.snapshot.batch === batch && ask.sessionID === read.origin)
                    snapshot.cached.set(ask.id, read.origin);
            }
        });
        const protectedAsks = retry ? asks : _verified.concat(_decisions).filter(t => t.key === tab.key).map(t => t.ask);
        protectedAsks.forEach(ask => {
            if (ask.sessionID !== origin)
                snapshot.cached.set(ask.id, ask.sessionID);
        });
        return snapshot;
    }

    function _retryCleared(key: int): void {
        if (!shown || !_collisions.length)
            return;
        const waiting = new Set();
        _collisions.forEach(c => {
            if (c.key === key && sessions[ownerIndex(c.blocker)]?.key === key
                    && (_dirty[c.blocker]?.permission || _listing(key, c.blocker, "permission")))
                waiting.add(c.origin);
        });
        const retry = new Map();
        _collisions = _collisions.filter(c => {
            if (c.key !== key || waiting.has(c.origin) || _listing(key, c.origin, "permission"))
                return true;
            const tab = sessions[ownerIndex(c.origin)];
            if (tab?.key !== key)
                return false;
            const current = _owned(tab).permissions.find(r => r.id === c.id);
            if (!current) {
                if (!retry.has(c.origin))
                    retry.set(c.origin, new Map());
                retry.get(c.origin).set(c.id, c);
            }
            return current?.sessionID === c.blocker && !_verified.some(v => v.key === key && v.ask === current);
        });
        retry.forEach((checks, id) => _list(id, { permission: true, retry: checks }, {}));
    }

    function _listing(key: int, origin: string, kind: string): bool {
        return _reads.some(read => read.key === key && read.origin === origin && read.kind === kind);
    }

    function _retire(matches: var): void {
        const retired = _reads.filter(matches);
        if (!retired.length)
            return;
        _reads = _reads.filter(read => !matches(read));
        if (!_reads.length)
            readWait.stop();
        retired.forEach(read => {
            if (read.cancel)
                read.cancel();
        });
    }

    function _relist(): void {
        if (!shown || _status || retryStatus.running)
            return;
        const dirty = _dirty;
        _dirty = Object.create(null);
        for (const id in dirty) {
            const tab = sessions[ownerIndex(id)];
            if (tab?.key !== dirty[id].key)
                continue;
            _list(id, dirty[id], dirty);
        }
    }

    function _stopStatus(): void {
        statusWait.stop();
        retryStatus.stop();
        if (_status?.cancel)
            _status.cancel();
        _status = null;
    }

    function cancel(): void {
        runningIDs = [];
        _peek = null;
        _gen++;
        _stopStatus();
        _retire(() => true);
        readWait.stop();
        _dirty = Object.create(null);
        _collisions = [];
        _failures = 0;
        _verified = [];
        _unresolved.clear();
        _reconcileDue = false;
        relist.stop();
    }

    function _statusFailed(): void {
        if (_status?.due)
            _reconcileDue = true;
        _stopStatus();
        if (!shown)
            return;
        if (++_failures < 3)
            retryStatus.restart();
        else
            link.syncFailed("Could not check which sessions are running");
    }

    function _read(path: string, done: var): var {
        const read = { deadline: Date.now() + 3000 };
        _reads.push(read);
        read.finish = (ok, data, status) => {
            const i = _reads.indexOf(read);
            if (i < 0)
                return;
            _reads.splice(i, 1);
            if (!_reads.length)
                readWait.stop();
            if (!shown)
                return;
            if (Date.now() >= read.deadline)
                done(false, null, 0);
            else
                done(ok, data, status);
            if (read.afterLookup)
                read.afterLookup();
        };
        read.cancel = Api.read(link, path, read.finish);
        if (!readWait.running)
            _armReadWait();
        return read;
    }

    function _armReadWait(): void {
        if (_reads.length) {
            readWait.interval = Math.max(1, _reads[0].deadline - Date.now());
            readWait.restart();
        }
    }

    function _expireReads(): void {
        const now = Date.now();
        _reads.slice().forEach(read => {
            if (read.deadline > now)
                return;
            if (read.cancel)
                read.cancel();
            read.finish(false, null, 0);
        });
        _armReadWait();
    }

    function resolveOwner(id: string, apply: var): void {
        _discover(id, []);
    }

    function waitForParent(id: string, resume: var): bool {
        const read = _reads.find(r => r.lookup === id);
        if (!read)
            return false;
        read.afterLookup = resume;
        return true;
    }

    function _waitingIn(id: string): var {
        return _unresolved.size ? _branch(id).filter(origin => _unresolved.has(origin)) : [];
    }

    function _discover(id: string, chain: var): void {
        if (!shown || ownerIndex(id) >= 0 || isStranger(id))
            return;
        if (!chain.length)
            _unresolved.add(id);
        if (_reads.some(read => read.lookup === id))
            return;
        const known = _parents[id];
        if (known) {
            const path = chain.concat([id]);
            if (isStranger(known) || path.includes(known))
                _markStrangers(_branch(id));
            else if (path.length >= 8)
                _markStrangers([path[0]]);
            else
                _discover(known, path);
            return;
        }
        const read = _read(Api.sessionPath(id), (ok, data, status) => {
            const waiting = _waitingIn(id);
            if (!waiting.length)
                return;
            const parent = ok && data?.id === id && typeof data.parentID === "string" ? data.parentID : "";
            if (!P.isSessionID(parent) || P.rootSession(parent, _parents, id) === id) {
                if (ok || status === 404)
                    _markStrangers(_branch(id));
                return;
            }
            if (ownerIndex(id) >= 0)
                return;
            _setParent(id, parent);
            _about(id, data);
            if (ownerIndex(parent) >= 0)
                _listBranch(id);
            else
                waiting.forEach(origin => _discover(origin, []));
        });
        read.lookup = id;
    }

    function _branch(id: string): var {
        const ids = [id];
        for (let i = 0; i < ids.length; ++i)
            for (const child in _parents)
                if (_parents[child] === ids[i] && !ids.includes(child))
                    ids.push(child);
        return ids;
    }

    function _listBranch(id: string): void {
        const key = sessions[ownerIndex(id)]?.key;
        if (!shown || !key || _status || retryStatus.running)
            return;
        const batch = _branch(id);
        batch.forEach(origin => {
            if (sessions[ownerIndex(origin)]?.key === key)
                _list(origin, null, batch);
        });
    }

    function statusStamp(): var {
        const keys = {};
        for (const s of sessions)
            if (s.sessionID)
                keys[s.sessionID] = s.key;
        return { order: ++_statusOrder, keys };
    }

    function refresh(reconcile: bool): void {
        if (!shown)
            return;
        _prune(false);
        relist.stop();
        if (reconcile)
            _reconcileDue = true;
        if (_status || retryStatus.running)
            return;
        _gen++;
        _peek = null;
        _retire(read => read.kind || read.peek);
        _collisions = [];
        const attempt = _status = { due: _reconcileDue, forgotten: new Set(), changes:new Map() };
        _reconcileDue = false;
        const marks = Object.assign({}, touched);
        const stamp = attempt.due ? statusStamp() : null;
        statusWait.restart();
        attempt.cancel = Api.read(link, Api.active, (ok, data) => {
            if (!shown || _status !== attempt)
                return;
            if (!ok) {
                _statusFailed();
                return;
            }
            _status = null;
            statusWait.stop();
            relist.stop();
            _dirty = Object.create(null);
            _failures = 0;
            const live = new Set(Object.keys(data).filter(id => data[id].type === "running"));
            for (const [id,busy] of attempt.changes) {
                if (busy) live.add(id);
                else live.delete(id);
            }
            runningIDs = Array.from(live);
            activeObserved(data);
            if (_reconcileDue) {
                refresh(false);
                return;
            }
            const gen = _gen;
            if (attempt.due)
                active(data, marks, stamp);
            if (shown && gen === _gen) {
                const running = Object.keys(data).filter(id => !attempt.forgotten.has(id));
                const targets = P.pendingTargets(sessions, _parents, running);
                targets.forEach(t => _list(t.id, null, targets));
                running.forEach(id => _discover(id, []));
            }
        });
    }

    function observe(): void {
        if (!shown || _status || retryStatus.running)
            return;
        _retire(read => read.peek);
        const changes = _peek = new Map();
        _read(Api.active, (ok, data) => {
            if (_peek !== changes)
                return;
            _peek = null;
            if (!ok)
                return;
            const ids = Object.keys(data);
            const live = new Set(ids.filter(id => data[id].type === "running"));
            for (const [id,busy] of changes) {
                if (busy) live.add(id);
                else live.delete(id);
            }
            runningIDs = Array.from(live);
            ids.filter(id => changes.get(id) !== false).forEach(id => _discover(id, []));
        }).peek = true;
    }

    function _list(id: string, kinds: var, batch: var): void {
        const owner = sessions[ownerIndex(id)];
        if (!shown || !owner?.key)
            return;
        const key = owner.key;
        const retry = kinds?.retry;
        _unresolved.delete(id);
        const answer = (kind, snapshot) => (ok, data, status) => {
            const tab = sessions[ownerIndex(id)];
            if (tab?.key !== key)
                return;
            const valid = ok && Array.isArray(data) && data.every(r => kind === "permission"
                ? P.validPermission(r, id)
                : r && typeof r.id === "string" && r.id && (!r.sessionID || r.sessionID === id));
            if (!valid && status !== 404) {
                if (kind === "permission") {
                    unverify(id);
                    _retryCleared(key);
                }
                return;
            }
            let list = valid ? data : [];
            const result = _owned(tab);
            if (kind === "permission") {
                const siblings = result.permissions.filter(r => r.sessionID !== id);
                list = list.filter(r => {
                    if (snapshot.superseded.has(r.id))
                        return false;
                    const blocker = snapshot.cached.get(r.id);
                    if (!blocker)
                        return true;
                    if (!retry)
                        _collisions.push({ key, origin: id, blocker, id: r.id });
                    return false;
                });
                result.permissions = list.map(r => {
                    const ask = P.permissionOf(r, id, key);
                    if (retry)
                        ask.key = "retry:" + (++_reviewSeq) + ":" + ask.key;
                    return ask;
                }).concat(siblings);
                if (list.length && id !== tab.sessionID)
                    describe(id);
            } else {
                _rememberForm(key, id, list[0], undefined);
                if (list.length || !tab.form || tab.form.sessionID === id)
                    result.form = _remainingForm(key);
            }
            let next = _merged(tab, result);
            if (kind === "permission") {
                const ids = list.map(r => r.id);
                _supersedeIDs(key, ids);
                next = prepareReview(next, id, ids);
            }
            if (next !== tab)
                listed([next]);
            if (kind === "permission") {
                reportFailures(key, id);
                _retryCleared(key);
            }
        };
        for (const kind of ["permission", "form"]) {
            if ((kinds && !kinds[kind]) || _listing(key, id, kind))
                continue;
            const snapshot = kind === "permission" ? _permissionSnapshot(owner, id, batch, retry) : null;
            const read = _read(Api.pending(id, kind), answer(kind, snapshot));
            read.snapshot = snapshot;
            read.key = key;
            read.origin = id;
            read.kind = kind;
        }
    }

    Timer {
        id: readWait
        onTriggered: root._expireReads()
    }

    Timer {
        id: statusWait
        interval: 3000
        onTriggered: root._statusFailed()
    }

    Timer {
        id: retryStatus
        interval: 500
        onTriggered: root.refresh(false)
    }

    Timer {
        id: relist
        interval: 100
        onTriggered: root._relist()
    }
}
