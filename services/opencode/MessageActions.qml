pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../OpencodeProtocol.js" as P
import "Api.js" as Api

Scope {
    id: root

    required property var link
    required property var sessionFor
    required property var reading
    property bool active: false
    property string activeID: ""
    property var acting: ({})
    property var prompts: ({})
    property var activityObserver: null
    property var forkBucket: null

    signal told(string text)
    signal stale(string sessionID)
    signal missingAnswer(string sessionID, string messageID)
    signal staged(string sessionID, var revert)
    signal reverted(string sessionID, string messageID, var repair)
    signal checkedHistory(string sessionID, var messages)
    signal compose(string sessionID, string text, var owner, bool refresh)
    signal resend(string sessionID, string text, var owner)
    signal forked(var info, bool background, string sourceID, string bucket)

    property var _jobs: ({})
    property var _removed: ({})
    property var _redelivered: ({})
    property var _recentDeliveries: ({})
    property var _deliveryWindows: ({})
    property double _deliverySerial: 0
    property var _parents: ({})
    readonly property var _raw: new Map()
    property var _unverified: new Set()
    property var _parts: ({})
    property var _streams: ({})
    property var _accepted: ({})
    property var _checking: ({})
    property int _epoch: 0
    property bool _suspended: false
    property var _outstanding: ({})
    property var _recoveries: ({})
    property var _forkResults: []

    function invalidate(): void {
        _suspended = true;
        ++_epoch;
        _parts = {};
        _streams = {};
        _recentDeliveries = {};
        Object.keys(_deliveryWindows).forEach(id => _uncertainCut(id, true));
        Object.keys(_checking).forEach(id => _checking[id] = { started: 0 });
        Object.keys(_jobs).forEach(id => {
            const job = _jobs[id];
            job.late = true;
            if (job.kind !== "fork") {
                _checking[id] = { started: 0 };
                if (job.committing && (job.status < 0 || job.uncertain))
                    _recoveries[id] = job;
            }
            _release(job);
        });
    }

    function resume(): void {
        _suspended = false;
        const recoveries = _recoveries, forks = _forkResults;
        _recoveries = {};
        _forkResults = [];
        Object.keys(recoveries).forEach(id => _recover(recoveries[id]));
        forks.forEach(deliver => deliver());
    }

    function edit(session: var, messageID: string, owner: var): void {
        _start(session, messageID, "edit", "Could not edit the message", owner);
    }

    function retry(session: var, messageID: string, owner: var): void {
        _start(session, messageID, "retry", "Could not retry", owner);
    }

    function fork(session: var, messageID: string): void {
        _start(session, messageID, "fork", "Could not fork the session", null);
    }

    function branch(session: var): bool {
        const id = session.sessionID;
        if (_suspended || acting[id] || prompts[id] || P.isBusy(session.status)) {
            told("Wait for the session to finish before branching");
            return false;
        }
        const job = _job(id, "fork", "Could not branch the session", "");
        job.tabKey = session.key;
        _fork(job, "");
        return true;
    }

    function clear(sessionID: string, messageID: string): void {
        if (!messageID || _suspended)
            return;
        if (prompts[sessionID]) {
            told("Wait for confirmation of the previous message before clearing the revert.");
            return;
        }
        if (_outstanding[sessionID]?.step === "compact") {
            told("Clearing the revert is blocked until the server confirms Compact.");
            return;
        }
        if (_outstanding[sessionID] || _checking[sessionID]) {
            if (!_outstanding[sessionID] && Date.now() - _checking[sessionID].started > P.ACTION_MS)
                check(sessionID, null);
            told(_outstanding[sessionID]?.lost ? "The previous revert request was not confirmed. Clearing is blocked for this session."
                : "Wait for the pending revert to finish before clearing it.");
            return;
        }
        if (confirmedRemoval(sessionID, messageID)) {
            recheckStage(sessionID);
            return;
        }
        const job = _job(sessionID, "clear", "Could not clear the staged revert", "");
        if (!job)
            return;
        job.messageID = messageID;
        job.clears = 1;
        _step(job, "check");
    }

    function _matches(job: var, boundary: var): bool {
        return !!boundary && boundary.messageID === job.messageID && Array.isArray(boundary.files)
            && !boundary.files.length && !job.observed && job.step !== "proof";
    }

    function _conflict(job: var, boundary: var): bool {
        if (!job || job.kind === "fork")
            return false;
        if (boundary)
            return (!job.touched && job.kind !== "clear") || !_matches(job, boundary);
        return job.step === "verify" || job.step === "clear" || (job.step === "stage" && job.sawStage);
    }

    function check(sessionID: string, done: var, observeTurn = null): void {
        _read(sessionID, done, null, observeTurn);
    }

    function _read(sessionID: string, done: var, advance: var, observeTurn = null): void {
        if (_suspended)
            return;
        if (_outstanding[sessionID])
            _outstanding[sessionID].removed = false;
        const epoch = _epoch;
        const previous = _checking[sessionID];
        const observe = activityObserver && activityObserver(sessionID);
        const read = { started: Date.now(), initial: !previous && !advance && !observeTurn, advance: advance || previous?.advance,
            observeTurn: observeTurn || previous?.observeTurn };
        _checking[sessionID] = read;
        _checkingChanged();
        Api.read(link, Api.sessionPath(sessionID), (ok, data, status) => {
            if (epoch !== _epoch || read.received)
                return;
            read.received = true;
            let current = _checking[sessionID] === read;
            const revert = P.revertOf(data);
            const valid = current && ok && data && data.id === sessionID && (data.revert == null || !!revert);
            if (current) {
                const next = read.advance;
                read.advance = null;
                if (valid && next)
                    delete _checking[sessionID];
                else if (!valid)
                    read.started = 0;
                if (observe)
                    observe(valid ? data : null);
                if (next) {
                    next(!!valid, data, status);
                } else if (valid && _checking[sessionID] === read) {
                    const job = _jobs[sessionID];
                    if (revert && job?.step === "stage" && job.messageID === revert.messageID)
                        job.sawStage = true;
                    staged(sessionID, revert);
                    if (_conflict(job, data.revert))
                        _interrupt(job);
                }
                if (valid && read.observeTurn)
                    read.observeTurn(data);
                if (valid && !next) {
                    current = _checking[sessionID] === read;
                    if (current)
                        delete _checking[sessionID];
                }
            }
            if (done)
                done(current && !!valid, current ? data : null, current ? status : 0);
            if (valid)
                _checkingChanged();
        });
    }

    function compact(id: string, current: var, dropped: var): void {
        const read = { started: Date.now() };
        _checking[id] = read;
        _checkingChanged();
        const fresh = () => {
            const age = Date.now() - read.started;
            return age >= 0 && age < P.ACTION_MS && current();
        };
        Api.read(link, Api.active, (ok, running, status) => {
            if (_checking[id] !== read) {
                dropped();
                return;
            }
            delete _checking[id];
            if (!fresh()) {
                _checkingChanged();
                dropped();
                return;
            }
            if (!ok || status !== 200 || id in running) {
                _checkingChanged();
                dropped();
                told("Could not confirm that the session is idle. Compact was cancelled.");
                return;
            }
            check(id, (valid, info, code) => {
                if (!valid || code !== 200 || !P.validActivity(info, id) || info.time.busy > (info.time.idle || 0)) {
                    dropped();
                    if (activeID === id)
                        told("Could not verify the session for Compact. Check the conversation before trying again.");
                    return;
                }
                if (info.revert == null && fresh())
                    _postCompact(id, dropped);
                else
                    dropped();
            });
        });
    }

    function _postCompact(id: string, dropped: var): void {
        const write = _outstanding[id] = { step: "compact" };
        Api.compact(link, id, (ok, data, status, cursor, dispatched) => {
            if (!ok)
                dropped();
            if (_outstanding[id] !== write || write.lost)
                return;
            if (dispatched !== false && (!status || status >= 500))
                write.lost = true;
            else
                delete _outstanding[id];
            _outstandingChanged();
            if (!ok)
                told(write.lost ? "Compact was not confirmed. Sending and editing are blocked for this session." : "Could not compact the session");
        });
    }

    function sendRefusal(session: var, refresh = true, defer = false): string {
        const group = prompts[session.sessionID];
        if (group && (group.key !== session.key || group.generation !== link.generation || group.uncertain))
            return "The previous message was not confirmed. Sending is blocked for this session.";
        if (_outstanding[session.sessionID]?.step === "compact")
            return _outstanding[session.sessionID].lost ? "Compact was not confirmed. Sending and further edits are blocked for this session."
                : "Wait for Compact to finish before sending or editing.";
        if (_outstanding[session.sessionID]?.lost)
            return "The server did not confirm a revert request. Sending and further edits are blocked for this session.";
        if (_suspended || _outstanding[session.sessionID])
            return "Waiting for the server to confirm the conversation before sending.";
        const read = _checking[session.sessionID];
        if (read && !(defer && read.initial && !read.received) && (!session.revert || wasRemoved(session.sessionID, session.revert.messageID))) {
            if (refresh && Date.now() - read.started > P.ACTION_MS)
                check(session.sessionID, null);
            return "Checking for an unfinished edit. Try sending again in a moment.";
        }
        const job = _jobs[session.sessionID];
        return P.sendBlock(session, !!job && job.kind !== "fork");
    }

    function alreadyCommitted(sessionID: string, messageID: string): bool {
        const cut = _removed[sessionID]?.[messageID];
        return !!cut && Date.now() - cut.time < P.ACTION_MS;
    }

    function wasRemoved(sessionID: string, messageID: string): bool {
        return !!_removed[sessionID]?.[messageID];
    }

    function confirmedRemoval(sessionID: string, messageID: string): bool {
        const entry = _removed[sessionID]?.[messageID];
        return !!entry && !entry.inferred;
    }

    function _retired(sessionID: string, messageID: string): bool {
        return confirmedRemoval(sessionID, messageID) && !_raw.get(sessionID)?.[messageID]?.currentShell;
    }

    function duplicateCommit(sessionID: string, messageID: string): bool {
        if (!_retired(sessionID, messageID) || _redelivered[sessionID]?.has(messageID))
            return false;
        _uncertainCut(sessionID);
        return true;
    }

    function _deliveryPosition(sessionID: string, serial: double, receipt = null): var {
        if (!_deliveryWindows[sessionID])
            _deliveryWindows[sessionID] = { epoch: _epoch };
        return { serial, window: _deliveryWindows[sessionID], receipt };
    }

    function _uncertainCut(sessionID: string, disconnected = false): void {
        const window = _deliveryWindows[sessionID];
        if (window) {
            window.through = _deliverySerial;
            window.disconnected = disconnected;
            delete _deliveryWindows[sessionID];
        }
        const load = reading(sessionID);
        if (load)
            load.uncertainCut = true;
    }

    function _canVerifyDeliveries(load: var): bool {
        return !!load?.open && !load.proof && !load.uncertainCut && (load.deliveryThrough == null || !!load.cursor);
    }

    function mutationActive(sessionID: string): bool {
        const job = _jobs[sessionID];
        return !!job && job.kind !== "fork";
    }

    function recheckStage(sessionID: string): void {
        if (!mutationActive(sessionID))
            check(sessionID, null);
    }

    function observePart(sessionID: string, messageID: string): void {
        if (!_parts[sessionID])
            _parts[sessionID] = new Set();
        if (!_streams[sessionID])
            _streams[sessionID] = new Map();
        _parts[sessionID].add(messageID);
    }

    function finishParts(sessionID: string): void {
        delete _streams[sessionID];
    }

    function textParts(sessionID: string): var {
        return _streams[sessionID];
    }

    function rejectPage(sessionID: string, failed: var, before: var): void {
        _streams[sessionID] = P.rejectHistory(failed, before, _streams[sessionID]);
    }

    function observeDelivery(sessionID: string, messageID: string): void {
        const known = _removed[sessionID];
        if (!known)
            return;
        _recentDeliveries[sessionID]?.delete(messageID);
        if (!known[messageID]) {
            const raw = _raw.get(sessionID);
            const cut = raw?.[messageID]?.cutRole && Object.values(known).find(entry => entry.hidden?.has(messageID));
            if (!cut) {
                const position = _deliveryPosition(sessionID, ++_deliverySerial);
                if (raw?.[messageID]?.seenAt) {
                    raw[messageID].seenAt = _deliveryPosition(sessionID, position.serial, position);
                    return;
                }
                if (!_recentDeliveries[sessionID])
                    _recentDeliveries[sessionID] = new Map();
                const recent = _recentDeliveries[sessionID];
                recent.set(messageID, position);
                if (recent.size > Api.HISTORY_PAGE_SIZE)
                    recent.delete(recent.keys().next().value);
                return;
            }
            const suffix = Object.create(null);
            suffix[messageID] = true;
            _includeDescendants(_parents[sessionID] || {}, raw, suffix);
            for (const id in suffix)
                if (!cut.hidden.has(id) || !raw[id]?.cutRole || known[id])
                    delete suffix[id];
            _recordRemoved(sessionID, cut, suffix);
        }
        if (!_redelivered[sessionID])
            _redelivered[sessionID] = new Map();
        const load = reading(sessionID);
        if (load && !load.cursor && load.deliveryThrough == null)
            load.deliveryThrough = _deliverySerial;
        _redelivered[sessionID].set(messageID, _deliveryPosition(sessionID, ++_deliverySerial));
    }

    function observePrompt(sessionID: string, messageID: string, local: string): void {
        if (!_accepted[sessionID])
            _accepted[sessionID] = new Set();
        _accepted[sessionID].add(messageID);
        _streams[sessionID]?.forEach(part => {
            if (part.user === local)
                part.acknowledged = messageID;
        });
        const raw = _raw.get(sessionID);
        for (const id in raw)
            if (raw[id].user === local)
                raw[id].user = messageID;
        const known = _removed[sessionID], entry = known?.[messageID];
        const inference = entry?.inferred ? entry : raw?.[messageID]?.displaced;
        if (inference) {
            const retired = new Set([inference]);
            for (const group of retired)
                group.dependents?.forEach(child => retired.add(child));
            for (const id in known) {
                if (retired.has(known[id]))
                    delete known[id];
                else if (retired.has(raw?.[id]?.displaced))
                    delete raw[id].displaced;
            }
        }
        if (_retired(sessionID, messageID)) {
            const removed = Object.create(null);
            removed[messageID] = true;
            _includeDescendants(_parents[sessionID] || {}, raw, removed);
            _recordRemoved(sessionID, entry, removed);
        }
        _invalidateFork(sessionID);
    }

    function _compatibleOrder(sessionID: string, ids: var, learned = null, fresh = null): bool {
        const parents = _parents[sessionID];
        const seen = new Set();
        let prior = "";
        for (const id of ids) {
            const parent = fresh?.has(id) ? null : parents?.[id];
            if (!P.isRawID(id) || seen.has(id) || (parent != null && parent !== prior && !learned?.[parent]))
                return false;
            seen.add(id);
            prior = id;
        }
        return true;
    }

    function _agrees(sessionID: string, prior: string, id: string, fresh = null): bool {
        const raw = _raw.get(sessionID);
        const next = !fresh?.has(prior) && raw?.[prior]?.next;
        const previous = !fresh?.has(id) && (_parents[sessionID]?.[id] || raw?.[id]?.prior);
        return (!next || next === id || _retired(sessionID, next))
            && (!previous || previous === prior || _retired(sessionID, previous));
    }

    function _coversDisplay(job: var, seen: var, interior: bool): bool {
        let last = -1;
        for (const id of job.display) {
            if (confirmedRemoval(job.id, id))
                continue;
            const at = seen.get(id);
            if (at === undefined || at <= last)
                return false;
            if (interior && id === job.target)
                return true;
            last = at;
        }
        const raw = _raw.get(job.id);
        for (const id in raw) {
            const owner = raw[id].conditional;
            if (owner && seen.has(owner) && !seen.has(id) && !confirmedRemoval(job.id, id))
                return false;
        }
        return true;
    }

    function _extendsEdit(job: var, ids: var): bool {
        if (job.kind !== "edit")
            return false;
        const parents = _parents[job.id];
        const first = ids.findIndex(id => parents?.[id] != null);
        return first > 0 && parents[ids[first]] === "" && ids.indexOf(job.target) >= first
            && _compatibleOrder(job.id, ids.slice(first));
    }

    function _observeOrder(sessionID: string, evidence: var, complete: bool, display = false): void {
        const { ids, continuations, hidden, learned, deliveryThrough } = evidence;
        const known = evidence.reset ? null : _removed[sessionID];
        const parents = _parents[sessionID] || Object.create(null);
        const raw = _raw.get(sessionID) || Object.create(null);
        _raw.set(sessionID, raw);
        const load = display && reading(sessionID);
        const observed = _canVerifyDeliveries(load) && !evidence.ambiguous
            && !ids.some(id => known?.[id] || learned[id] || hidden.has(id));
        if (observed && complete && !load.earlier && !load.live && !load.unverified && _removed[sessionID]
                && _coversReceipts(sessionID, evidence.seen, deliveryThrough)
                && _agrees(sessionID, ids[ids.length - 1] || "", "")) {
            const pending = _redelivered[sessionID];
            pending?.forEach((receipt, id) => {
                const left = _removed[sessionID][id]?.survivingLeft;
                if (receipt.serial <= deliveryThrough && receipt.window.through != null
                        && !evidence.seen.has(id) && (!left || evidence.seen.has(left)))
                    pending.delete(id);
            });
        }
        const observation = observed && _deliveryPosition(sessionID, deliveryThrough);
        let anchored = !display && parents[ids[0]] === "";
        for (let i = 0; i < ids.length; ++i) {
            const id = ids[i], prior = i ? ids[i - 1] : "";
            if (known?.[id] || learned[id] || hidden.has(id))
                anchored = false;
            if (known && confirmedRemoval(sessionID, id))
                continue;
            if (!raw[id])
                raw[id] = { continuation: continuations.has(id) };
            if (observed && (!raw[id].seenAt || raw[id].seenAt.window.through != null)) {
                const recent = _recentDeliveries[sessionID];
                const receipt = _redelivered[sessionID]?.get(id) || recent?.get(id)
                    || (evidence.repeated === id && raw[id].seenAt?.receipt);
                const serial = receipt && receipt.window.epoch === _epoch && !evidence.shells.has(id)
                    ? receipt.serial : observation.serial;
                raw[id].seenAt = receipt ? _deliveryPosition(sessionID, serial, receipt) : observation;
                recent?.delete(id);
            }
            if (evidence.reset?.has(id) && !evidence.fresh)
                raw[id].currentShell = true;
            if (display && !known?.[id] && !hidden.has(id))
                raw[id].starter = evidence.starters.has(id);
            if ((!prior && !complete) || hidden.has(id) || hidden.has(prior) || (known && confirmedRemoval(sessionID, prior)))
                continue;
            if ((prior && parents[id] === "") || !_agrees(sessionID, prior, id)) {
                anchored = false;
                if (display && prior && continuations.has(id) && parents[id] == null && !raw[id].prior && !raw[id].conditional)
                    raw[id].conditional = prior;
                continue;
            }
            if ((complete || anchored) && (display || prior) && !known?.[id] && !known?.[prior]) {
                parents[id] = prior;
                delete raw[id].conditional;
            }
            if (prior) {
                raw[prior].next = id;
                if ((!known?.[prior] && !learned[prior]) || raw[id].continuation)
                    raw[id].prior = prior;
            }
        }
        _parents[sessionID] = parents;
    }

    function _rememberCut(sessionID: string, messageID: string, removed: var, prefix: var, parts = null, hidden = null): void {
        const pending = _redelivered[sessionID];
        const recent = _recentDeliveries[sessionID];
        const raw = _raw.get(sessionID);
        const boundary = pending?.get(messageID) || recent?.get(messageID) || raw?.[messageID]?.seenAt;
        if (!boundary || boundary.window.through != null)
            _uncertainCut(sessionID);
        const follows = position => boundary && position.serial > boundary.serial
            && position.serial <= (boundary.window.through ?? _deliverySerial);
        pending?.forEach((position, id) => {
            if (id === messageID || follows(position))
                pending.delete(id);
        });
        recent?.forEach((position, id) => {
            if (!boundary || removed[id] || follows(position))
                recent.delete(id);
        });
        const parents = _parents[sessionID];
        for (const id in raw) {
            const position = raw[id].seenAt;
            if (position && (removed[id] || (parents?.[id] == null && (!position.receipt || follows(position)))))
                delete raw[id].seenAt;
            if (removed[id] && raw[id].currentShell) {
                delete raw[id].currentShell;
                delete _removed[sessionID][id];
            }
        }
        const cut = confirmedRemoval(sessionID, messageID) ? _removed[sessionID][messageID] : { time: Date.now(), messageID, left: null };
        if (cut.left === null && prefix && _compatibleOrder(sessionID, prefix)) {
            cut.left = prefix.length ? prefix[prefix.length - 1] : "";
            cut.survivingLeft = cut.left;
        }
        for (const prior of new Set(Object.values(_removed[sessionID] || {})))
            if (removed[prior.survivingLeft])
                prior.survivingLeft = cut.survivingLeft;
        if (parts?.size)
            cut.parts = parts;
        if (hidden?.size)
            cut.hidden = hidden;
        _recordRemoved(sessionID, cut, removed);
    }

    function _recordRemoved(sessionID: string, cut: var, removed: var): void {
        const known = _removed[sessionID] || Object.create(null);
        const raw = _raw.get(sessionID);
        for (const id in removed) {
            if (known[id]?.inferred && raw?.[id])
                raw[id].displaced = known[id];
            if (!known[id] || known[id].inferred)
                known[id] = cut;
            _parts[sessionID]?.delete(id);
        }
        _streams[sessionID]?.forEach((part, id) => {
            if (removed[P.serverMessageID(part.row)] || removed[part.acknowledged || part.user] || removed[P.boundaryID(part.compaction)])
                _streams[sessionID].delete(id);
        });
        _removed[sessionID] = known;
    }

    function revertEvent(sessionID: string, ev: var): var {
        if (_suspended)
            return null;
        const job = _jobs[sessionID];
        const changed = ev.type === "session.revert.staged";
        const committed = ev.type === "session.revert.committed";
        const stage = P.revertOf(ev.data);
        if (job && job.kind !== "fork") {
            const current = Date.now() - job.started < P.ACTION_MS;
            if (current && changed && job.touched && _matches(job, ev.data.revert)) {
                job.sawStage = true;
                return null;
            }
            if (current && committed && (job.step === "commit" || job.step === "proof") && ev.data.to === job.messageID) {
                if (job.kind === "retry") {
                    _showCut(job);
                    if (job.step === "commit")
                        check(sessionID, null);
                } else {
                    if (job.step === "commit")
                        _proveCommit(job);
                    _finish(job, { step: "done" });
                }
                return null;
            }
            if (current && ev.type === "session.revert.cleared" && job.step === "clear" && ev.data.to === job.messageID) {
                _finish(job, { step: "failed" });
                return null;
            }
            _interrupt(job, committed);
            return committed ? { action: true, cut: job.observed } : null;
        }
        if (committed)
            _invalidateFork(sessionID);
        if (_checking[sessionID] || !changed || !stage || wasRemoved(sessionID, stage.messageID))
            check(sessionID, null);
        return committed ? { action: false } : null;
    }

    function forget(id: string): void {
        delete _checking[id];
        delete _removed[id];
        delete _redelivered[id];
        delete _recentDeliveries[id];
        delete _deliveryWindows[id];
        delete _parents[id];
        _raw.delete(id);
        _unverified.delete(id);
        delete _parts[id];
        delete _streams[id];
        delete _accepted[id];
        if (_outstanding[id])
            _outstanding[id].removed = true;
        delete _recoveries[id];
        if (_jobs[id])
            _release(_jobs[id]);
    }

    function _job(sessionID: string, kind: string, what: string, target: string): var {
        if (!sessionID || acting[sessionID])
            return null;
        const job = { id: sessionID, kind: kind, what: what, target: target, started: Date.now(), step: "plan", late: false, touched: false, clears: 0, status: -1, messageID: "", text: "", serial: 0 };
        if (kind === "fork")
            job.bucket = forkBucket ? forkBucket(sessionID) : "";
        _jobs[sessionID] = job;
        _mark(sessionID, true);
        return job;
    }

    function _start(session: var, messageID: string, kind: string, what: string, owner: var): void {
        const id = session && session.sessionID ? session.sessionID : "";
        if (!id || acting[id] || _suspended)
            return;
        const selection = P.actionSelection(session.messages, messageID);
        const target = P.serverMessageID(selection);
        const refusal = P.isBusy(session.status) ? "The session is busy"
            : kind === "edit" && session.messages.some(m => m.inbox && P.transcriptKey(m) === messageID) ? "Wait for this message to be delivered."
            : kind !== "fork" && prompts[id] ? "Wait for confirmation of the previous message before editing."
            : kind !== "fork" && (session.revert || _checking[id] || _outstanding[id]) ? sendRefusal(session)
            : _unverified.has(id) ? "Reload the conversation to verify its messages before continuing."
            : !target || (kind === "edit" && (selection.role !== "user" || messageID !== P.userKey(target)))
                ? "Could not identify the message and its prompt. Load the conversation and try again."
            : kind === "retry" && selection?.promptType !== "user" ? "There is no user message to retry."
            : "";
        if (refusal)
            told(refusal);
        else {
            const job = _job(id, kind, what, target);
            job.owner = owner;
            job.tabKey = session.key;
            job.selection = selection;
            const rows = new Map(session.messages.map(row => [P.historyKey(row), P.serverMessageID(row)]));
            job.display = new Set((session.confirmed || []).map(key => rows.get(key)).filter(Boolean));
            if (observeRead(id))
                _plan(job);
        }
    }

    function history(id: string, current: var, done: var, display = null): void {
        if (_suspended)
            return;
        const epoch = _epoch;
        const all = [], cursors = new Set();
        let expected = 0;
        const page = (token, n) => Api.read(link, Api.actionPage(id, token), (ok, data, status, cursor) => {
            if (epoch !== _epoch || !current() || n !== expected)
                return;
            ++expected;
            if (!ok || !Array.isArray(data) || (cursor != null && !P.isObject(cursor))) {
                done(null, status);
                return;
            }
            data.forEach(m => all.push(m));
            if (cursor == null || cursor.next == null || cursor.next === "")
                done(all, status);
            else if (n >= 200 || typeof cursor.next !== "string" || cursors.has(cursor.next))
                done(null, status);
            else {
                if (display) {
                    display.prefix = all;
                    observeRead(id);
                    if (!current())
                        return;
                }
                cursors.add(cursor.next);
                page(cursor.next, n + 1);
            }
        });
        page("", 0);
    }

    function _invalidateFork(id: string): void {
        const job = _jobs[id];
        if (job?.kind === "fork" && job.step === "plan")
            _end(job, "The conversation changed; try again");
    }

    function _watchingSelection(job: var): bool {
        return !!job?.selection && ["plan", "begin", "stage", "verify"].includes(job.step);
    }

    function observeSelection(s: var, evicted = null): void {
        const job = _jobs[s.sessionID];
        if (!_watchingSelection(job) || job.changed)
            return;
        job.changed = s.key !== job.tabKey || !P.sameAction(s.messages, job.selection);
        job.evicted = evicted;
    }

    function observeRead(id: string): bool {
        const job = _jobs[id];
        if (!_watchingSelection(job))
            return true;
        const load = reading(id);
        if (load?.prefix && !job.readIDs)
            job.readIDs = new Set();
        if (!load || !P.conflictsWithRead(load, job.selection, job.readIDs))
            return true;
        if (job.touched)
            job.changed = true;
        else
            _end(job, "The selected message or its prompt changed. Select it again.");
        return false;
    }

    function _selectionMatches(job: var): bool {
        const s = sessionFor(job.id);
        return !!job.selection && !job.changed && s?.key === job.tabKey && (P.sameAction(s.messages, job.selection)
            || (job.id !== activeID && job.evicted === s.messages));
    }

    function _selected(job: var): bool {
        if (_selectionMatches(job))
            return true;
        _end(job, "The selected message or its prompt changed. Select it again.");
        return false;
    }

    function _recoverMissing(job: var, complete: bool): void {
        if (!job.selection) {
            stale(job.id);
            return;
        }
        const s = sessionFor(job.id);
        if (job.changed || job.id !== activeID || s?.key !== job.tabKey || prompts[job.id] || s.executing || s.provisional
                || s.refreshFailed || !s.confirmed?.includes(P.historyKey(job.selection))
                || !P.sameAction(s.messages, job.selection))
            return;
        const rows = s.messages.filter(m => m.role === job.selection.role && m.id === job.selection.id);
        if (rows.length !== 1 || rows[0].archiveKey || s.staleRows?.has(rows[0])
                || (rows[0].role !== "user" && !rows[0].answer?.persisted))
            return;
        if (rows[0].role === "assistant")
            missingAnswer(job.id, job.target);
        if (complete || s.earlier === "")
            stale(job.id);
    }

    function _plan(job: var): void {
        history(job.id, () => _jobs[job.id] === job && job.step === "plan", (all, status) => {
            if (!all) {
                _end(job, job.what + ": " + P.statusReason(status));
                return;
            }
            const ids = all.map(m => m?.id);
            const evidence = _orderEvidence(job.id, ids, all, true, null);
            const removed = _removed[job.id] && ids.some(id => wasRemoved(job.id, id));
            const changed = !evidence || ids.some((id, i) => !_agrees(job.id, i ? ids[i - 1] : "", id));
            const complete = !removed && !changed && evidence.complete;
            const last = ids[ids.length - 1];
            const fork = job.kind === "fork", interior = fork && last !== job.target;
            const endConflict = !_agrees(job.id, last || "", "");
            const omitted = evidence?.seen.has(job.target) && !_coversDisplay(job, evidence.seen, interior);
            const origin = complete && !endConflict && !omitted && sessionFor(job.id)?.earlier === "";
            if (evidence)
                _observeOrder(job.id, evidence, origin);
            if (removed || changed || (!complete && !_extendsEdit(job, ids))
                    || omitted || (!interior && endConflict)
                    || (fork && (prompts[job.id] || Date.now() - job.started >= P.ACTION_MS))) {
                _end(job, "The conversation changed; try again");
                if (removed)
                    stale(job.id);
                else if (job.selection && evidence && !ids.includes(job.target))
                    _recoverMissing(job, complete);
                return;
            }
            const plan = P.actionPlan(all, job.target, job.kind, job.selection);
            if (!plan.ok) {
                _end(job, plan.error);
                if (plan.gone)
                    _recoverMissing(job, complete);
                return;
            }
            if (!_selected(job))
                return;
            if (origin)
                _parents[job.id][ids[0]] = "";
            if (fork)
                _fork(job, plan.before);
            else {
                job.messageID = plan.revertTo;
                job.text = plan.text;
                const at = ids.indexOf(plan.revertTo);
                job.prefix = all.slice(0, at).map(m => m.id);
                job.removed = Object.create(null);
                for (let i = at; i < all.length; ++i)
                    job.removed[all[i].id] = true;
                _step(job, "begin");
            }
        });
    }

    function _fork(job: var, before: string): void {
        job.step = "fork";
        Api.fork(link, job.id, before, (ok, data, status) => {
            if (job.received)
                return;
            job.received = true;
            if (_suspended)
                _forkResults.push(() => _finishFork(job, ok, data, status));
            else
                _finishFork(job, ok, data, status);
        });
    }

    function _finishFork(job: var, ok: bool, data: var, status: int): void {
        const late = job.late || Date.now() - job.started >= P.ACTION_MS;
        if (!job.late)
            _release(job);
        const ownsSource = sessionFor(job.id)?.key === job.tabKey;
        if (ok && (!P.isSessionID(data?.id) || !/^ses_[A-Za-z0-9_-]+$/.test(data.id)
                || data.parentID || data.id === job.id || sessionFor(data.id))) {
            told("Could not verify the new fork. Check History before trying again.");
        } else if (ok) {
            const background = !ownsSource || P.forkLanding(activeID, job.id, late) !== "activate";
            forked(data, background, job.id, job.bucket);
        } else
            told((late ? "The fork did not complete" : job.what) + ": " + P.statusReason(status));
        if (!ok && status === 404 && ownsSource)
            stale(job.id);
    }

    function _settle(job: var, write: var, status: int, dispatched: var): bool {
        const id = job.id;
        if (_outstanding[id] !== write || write.lost)
            return false;
        if (!status && dispatched !== false)
            write.lost = true;
        else
            delete _outstanding[id];
        if (_jobs[id] === job) {
            if (!status)
                _interrupt(job);
            return !!status;
        }
        if (write.lost)
            return false;
        if (_suspended || write.removed)
            _checking[id] = { started: 0 };
        else {
            check(id, null);
            if (write.step === "commit" && !(job.kind === "edit" && job.observed))
                stale(id);
        }
        return false;
    }

    function _step(job: var, step: string): void {
        if (_jobs[job.id] !== job || (step === "stage" && !_selected(job)))
            return;
        const serial = ++job.serial;
        job.step = step;
        if (step === "stage")
            job.touched = true;
        else if (step === "clear")
            job.clears++;
        else if (step === "commit")
            job.committing = true;
        const write = ["stage", "commit", "clear"].includes(step) ? { step } : null;
        const reply = (ok, data, status, cursor, dispatched) => {
            if (write && !_settle(job, write, status, dispatched))
                return;
            if (_jobs[job.id] !== job || job.serial !== serial)
                return;
            if (step === "commit" && !ok && job.observed) {
                _interrupt(job);
                return;
            }
            const next = P.revertNext(step, ok, data, status, job.messageID, job.clears);
            if (!write && ok)
                next.revert = P.revertOf(data);
            if (step === "commit" && !ok)
                job.uncertain = status >= 500;
            if (next.status !== undefined && job.status < 0)
                job.status = next.status;
            if (next.step === "clear" && !job.committing && job.kind !== "clear")
                next.step = "staged";
            if (next.step === "commit" && !_selectionMatches(job))
                next.step = "staged";
            if (Date.now() - job.started >= P.ACTION_MS && next.step !== "done")
                _interrupt(job);
            else if (next.step === "done")
                _proveCommit(job);
            else if (["stage", "verify", "commit", "clear", "check"].indexOf(next.step) >= 0)
                _step(job, next.step);
            else
                _finish(job, next);
        };
        if (!write)
            _read(job.id, null, reply);
        else {
            _outstanding[job.id] = write;
            Api.revert(link, job.id, step, job.messageID, reply);
        }
    }

    function _proveCommit(job: var): void {
        job.step = "proof";
        ++job.serial;
        stale(job.id);
    }

    function historyChanged(id: string, refreshing: bool): var {
        const job = _jobs[id];
        if (job?.kind === "fork") {
            _invalidateFork(id);
            return null;
        }
        if (!job || (job.kind !== "edit" && job.kind !== "retry"))
            return null;
        if (!refreshing || ["plan", "begin", "stage", "verify"].includes(job.step)
            || (job.kind === "retry" && (job.step === "retry" || job.step === "commit")))
            _interrupt(job, refreshing || job.step === "proof");
        return job.observed;
    }

    function beginHistory(id: string): var {
        const job = _jobs[id];
        if (job?.step !== "proof" || (job.kind === "edit" && job.observed)) {
            historyChanged(id, true);
            return null;
        }
        return all => _proofResult(job, all);
    }

    function _includeDescendants(parents: var, raw: var, ids: var): void {
        const children = Object.create(null), open = [];
        const linkChild = (parent, id) => {
            if (!children[parent])
                children[parent] = [];
            children[parent].push(id);
        };
        for (const id in raw) {
            const record = raw[id];
            const parent = parents[id] ?? (record.continuation && record.prior);
            if (record.conditional)
                linkChild(record.conditional, id);
            if (parent)
                linkChild(parent, id);
            else if (!record.conditional && record.continuation && parents[id] == null)
                open.push(id);
        }
        for (let i = 0; i < open.length; ++i)
            for (const child of children[open[i]] || [])
                if (raw[child].continuation && !raw[child].conditional && parents[child] == null)
                    open.push(child);
        for (const id of open)
            if (raw[id].user)
                linkChild(raw[id].user, id);
        const stack = Object.keys(ids);
        while (stack.length) {
            for (const id of children[stack.pop()] || []) {
                if (ids[id])
                    continue;
                ids[id] = true;
                stack.push(id);
            }
        }
    }

    function applyCut(sessionID: string, messageID: string, session: var, previous = null): var {
        const removed = Object.create(null);
        removed[messageID] = true;
        const at = previous?.prefix?.indexOf(messageID) ?? -1;
        const parents = _parents[sessionID] || Object.create(null);
        const raw = _raw.get(sessionID) || Object.create(null);
        _raw.set(sessionID, raw);
        let prefix = at < 0 ? null : previous.prefix.slice(0, at);
        if (at >= 0)
            previous.prefix.slice(at).forEach(id => removed[id] = true);
        else if (messageID in parents) {
            prefix = [];
            let id = parents[messageID];
            for (; id; id = parents[id])
                prefix.push(id);
            prefix = id === "" ? prefix.reverse() : null;
        }
        _includeDescendants(parents, raw, removed);
        const walk = session.walk;
        const observed = walk && new Set(walk.ids);
        const from = walk?.ids.indexOf(messageID) ?? -1;
        if (from >= 0) {
            for (let i = from + 1; i < walk.ids.length; ++i) {
                const mid = walk.ids[i], prior = walk.ids[i - 1];
                if (!raw[mid]?.currentShell && (_accepted[sessionID]?.has(mid) || wasRemoved(sessionID, mid)))
                    break;
                if (raw[prior]?.next !== mid || raw[mid]?.prior !== prior || parents[mid] === "" || !_agrees(sessionID, prior, mid))
                    break;
                removed[mid] = true;
            }
        }
        const partial = session.earlier !== "";
        const kept = !partial && at >= 0 ? new Set(prefix) : null;
        const confirmed = new Set(session.confirmed || []);
        const active = session.executing || session.provisional || P.isBusy(session.status);
        const hidden = new Set(), parts = new Set();
        const provisional = new Map();
        for (const cut of new Set(Object.values(_removed[sessionID] || {})))
            cut.hidden?.forEach(id => provisional.set(id, null));
        _streams[sessionID]?.forEach(part => provisional.set(P.serverMessageID(part.row), part));
        let past = false, independent = false, user = "";
        let removedShells = session.removedShells;
        let survivors = session.messages.filter((row, index) => {
            const id = P.serverMessageID(row);
            if (row.role === "user")
                user = row.id;
            if (id === messageID)
                past = true;
            if (row.role === "shell" && (past || removed[id] || (kept && id && !kept.has(id)))) {
                if (removedShells === session.removedShells)
                    removedShells = new Set(removedShells);
                removedShells.add(row.shellID);
            }
            if ((past || removed[id]) && raw[id] && confirmed.has(P.historyKey(row)))
                raw[id].cutRole = row.role;
            if ((past || kept) && (row.role === "user" || row.role === "note") && !removed[id] && !kept?.has(id))
                independent = true;
            if (row.role === "user" && row.id?.startsWith("local:"))
                return true;
            if (past || (kept && id && !kept.has(id))) {
                if (!independent && id && !provisional.has(id) && !(id in parents) && !observed?.has(id) && !walk?.blocked?.has(id)
                        && !confirmed.has(P.historyKey(row)) && _parts[sessionID]?.has(id)) {
                    removed[id] = true;
                    parts.add(id);
                }
                if (id && !removed[id]) {
                    hidden.add(id);
                    if (row.role === "assistant" && _parts[sessionID]?.has(id)) {
                        if (!raw[id])
                            raw[id] = { continuation: true };
                        if (user && !raw[id].user)
                            raw[id].user = user;
                        if (!active || row.archiveKey || !row.streaming)
                            return false;
                        if (!_streams[sessionID])
                            _streams[sessionID] = new Map();
                        const prior = _streams[sessionID].get(row.id);
                        if (prior)
                            prior.row = row;
                        else {
                            const part = P.cutPart(session.messages, index);
                            const saved = provisional.get(id);
                            if (saved) {
                                part.user = saved.user ?? part.user;
                                part.acknowledged = saved.acknowledged;
                                if (!part.compaction && saved.compaction) {
                                    part.compaction = saved.compaction;
                                    part.compactionAfter = saved.compactionAfter;
                                }
                            }
                            _streams[sessionID].set(row.id, part);
                        }
                    }
                }
                return false;
            }
            return !removed[id] && !wasRemoved(sessionID, id)
                && (!partial || confirmed.has(P.historyKey(row)) || row.streaming);
        });
        if (partial && !past)
            survivors = survivors.filter(row => row.streaming || (row.role === "user" && row.id?.startsWith("local:")));
        _rememberCut(sessionID, messageID, removed, prefix, parts, hidden);
        return { messages: survivors, removedShells, repair: { messageID, prefix, placed: !!kept || past } };
    }

    function _currentOccurrences(sessionID: string, ids: var, records: var, walk: var, changedShells: var): var {
        const pending = _redelivered[sessionID];
        if (!pending?.size && !walk?.fresh && !changedShells.size)
            return null;
        if (!_canVerifyDeliveries(reading(sessionID)) || walk?.invalid || walk?.blocked)
            return null;
        const fresh = new Set();
        for (const id of walk?.fresh || [])
            if (pending?.has(id) && !changedShells.has(id))
                fresh.add(id);
        for (const record of records) {
            if (pending?.has(record?.id) && (P.rawStarter(record) || (record.type === "compaction"
                    && ["running", "completed", "failed"].includes(record.status))))
                fresh.add(record.id);
        }
        const delivered = !!fresh.size || !!walk?.fresh;
        for (const id of changedShells)
            if (!pending?.has(id) || pending.get(id).window.through != null)
                fresh.add(id);
        if (!fresh.size || ids.some(id => wasRemoved(sessionID, id) && !fresh.has(id)))
            return null;
        return { ids: fresh, delivered };
    }

    function _coversReceipts(sessionID: string, seen: var, through: double, after = 0): bool {
        for (const [id, receipt] of _redelivered[sessionID] || [])
            if (receipt.serial > after && receipt.serial <= through && receipt.window.through == null && !seen.has(id))
                return false;
        return true;
    }

    function _receiptOrder(sessionID: string, ids: var, shells: var, seen: var, origin: bool, through: double): bool {
        const pending = _redelivered[sessionID], recent = _recentDeliveries[sessionID], raw = _raw.get(sessionID);
        const survivors = new Map(), lastByEpoch = new Map();
        let first = origin ? 0 : Infinity;
        for (const id of ids) {
            const receipt = pending?.get(id) || recent?.get(id) || raw?.[id]?.seenAt?.receipt;
            if (!receipt)
                continue;
            const { serial, window } = receipt;
            const epoch = window.epoch, last = lastByEpoch.get(epoch) || 0;
            if (serial > through && pending?.has(id))
                return false;
            if (shells.has(id)) {
                if (window.through == null || survivors.get(window) > serial)
                    return false;
                lastByEpoch.set(epoch, Math.max(last, window.through));
            } else {
                if (serial <= last || (epoch !== _epoch && lastByEpoch.has(_epoch)))
                    return false;
                survivors.set(window, serial);
                first = Math.min(first, serial);
                lastByEpoch.set(epoch, serial);
            }
        }
        return _coversReceipts(sessionID, seen, through, first);
    }

    function _orderEvidence(sessionID: string, ids: var, records: var, origin: bool, cut: var, walk = null, allowReuse = false): var {
        const parents = _parents[sessionID];
        const raw = _raw.get(sessionID);
        const continuations = new Set(walk?.continuations || []);
        const starters = new Set(walk?.starters || []);
        const shells = new Set(walk?.shells || []);
        for (const record of records) {
            if (!P.isObject(record) || !P.hasMessageID(record) || typeof record.type !== "string" || !record.type.trim())
                return null;
            if (P.continuesReply(record.type))
                continuations.add(record.id);
            else if (P.rawStarter(record))
                starters.add(record.id);
            else if (record.type === "shell" && typeof record.command === "string")
                shells.add(record.id);
        }
        const changedShells = new Set();
        for (const id of shells)
            if (confirmedRemoval(sessionID, id) && (raw?.[id]?.starter || raw?.[id]?.currentShell))
                changedShells.add(id);
        const current = allowReuse ? _currentOccurrences(sessionID, ids, records, walk, changedShells) : null;
        const fresh = current?.delivered ? current.ids : null;
        let reset = current && new Set(Array.from(current.ids).filter(id => !raw?.[id]?.currentShell || !shells.has(id)));
        const known = fresh ? null : _removed[sessionID];
        const canAnchorCut = id => !changedShells.has(id) && !fresh?.has(id);
        const seen = new Map(), ranges = new Map(), starts = new Map(), hidden = new Set();
        let unclassified = -1, starter = -1;
        for (let i = 0; i < ids.length; ++i) {
            const id = ids[i];
            if (!P.isRawID(id) || seen.has(id))
                return null;
            if (reset && (origin || i) && !_agrees(sessionID, i ? ids[i - 1] : "", id, reset))
                reset = null;
            if (origin && reset && current.ids.has(id)) {
                const left = _removed[sessionID][id]?.survivingLeft;
                if (left && !wasRemoved(sessionID, left) && !seen.has(left))
                    reset = null;
            }
            if (!continuations.has(id))
                starter = i;
            const conditional = !fresh?.has(id) && raw?.[id]?.conditional;
            if (conditional && !known?.[id] && ((origin && !seen.has(conditional)) || (seen.get(conditional) ?? -1) < starter))
                return null;
            seen.set(id, i);
            const owner = known?.[id];
            if (!owner || owner.inferred || !canAnchorCut(id)) {
                unclassified = i;
                continue;
            }
            if (!ranges.has(owner))
                ranges.set(owner, { start: i, end: i, owner, part: false });
            const range = ranges.get(owner);
            range.end = i;
            if (unclassified > range.start)
                range.gap = true;
            if (owner.parts?.has(id))
                range.part = true;
        }
        if (origin && cut?.prefix && canAnchorCut(cut.messageID) && seen.has(cut.messageID)
                && (seen.get(cut.messageID) !== cut.prefix.length || !cut.prefix.every((id, i) => ids[i] === id)))
            return null;
        let ambiguous = false;
        for (const range of ranges.values()) {
            range.owner.hidden?.forEach(id => {
                if (!parents || !(id in parents))
                    hidden.add(id);
            });
            const { left, messageID } = range.owner;
            const boundary = canAnchorCut(messageID) ? seen.get(messageID) : undefined;
            if (boundary !== undefined && boundary !== range.start)
                return null;
            if ((range.part || range.gap) && left !== null) {
                if (!origin) {
                    if (range.start || range.gap)
                        ambiguous = true;
                    continue;
                }
                if (left && !seen.has(left))
                    return null;
                const start = left ? seen.get(left) + 1 : 0;
                if (start > range.start || (boundary !== undefined && boundary !== start))
                    return null;
                for (let i = 0; i < start; ++i)
                    if (parents?.[ids[i]] !== (i ? ids[i - 1] : ""))
                        return null;
                if (range.part)
                    range.start = start;
            } else if (range.part && boundary === undefined && range.start === range.end) {
                if (origin)
                    return null;
                ambiguous = range.start > 0 || ambiguous;
            }
            if (range.start < range.end || range.part) {
                if (starts.has(range.start))
                    return null;
                starts.set(range.start, range);
            }
        }
        const learned = Object.create(null), order = [], following = [];
        let range = null, prior = origin ? "" : null, edge = null;
        for (let i = 0; i < ids.length; ++i) {
            const id = ids[i];
            if (starts.has(i)) {
                if (range && starts.get(i).end > range.end)
                    return null;
                if (!range)
                    range = starts.get(i);
            }
            if (range && !known?.[id]) {
                if (_accepted[sessionID]?.has(id) || range.owner.following?.has(id)
                        || (parents?.[id] != null && parents[id] !== prior))
                    return null;
                if (!range.inference)
                    range.inference = { inferred: range.owner, time: range.owner.time };
                learned[id] = range.inference;
            } else if (!known?.[id] && !hidden.has(id)) {
                order.push(id);
                if (edge)
                    following.push({ owner: edge, id });
            }
            edge = null;
            if (!known?.[id] || known[id].inferred)
                prior = id;
            if (range?.end === i) {
                edge = range.owner;
                range = null;
            }
        }
        const deliveryThrough = walk?.deliveryThrough ?? reading(sessionID)?.deliveryThrough ?? _deliverySerial;
        if (current && !_receiptOrder(sessionID, ids, shells, seen, origin, deliveryThrough))
            return null;
        if (origin && reset && !_compatibleOrder(sessionID, ids, learned, reset))
            reset = null;
        if (fresh && !reset)
            return null;
        const complete = origin && (!!reset || _compatibleOrder(sessionID, order, learned));
        if (origin && !complete && Object.keys(learned).length)
            return null;
        return { learned, ambiguous, hidden, following, ids, complete, continuations, starters, shells, seen, ranges, fresh, reset, deliveryThrough };
    }

    function afterCut(sessionID: string, all: var, cut: var): var {
        const ids = all?.map(m => m?.id);
        const evidence = all && _orderEvidence(sessionID, ids, all, true, cut, null, true);
        if (!evidence)
            return null;
        const include = m => evidence.fresh?.has(m.id) || (!wasRemoved(sessionID, m.id) && !evidence.learned[m.id] && !evidence.hidden?.has(m.id));
        const page = {};
        const messages = P.fromHistory(all, include, page);
        return { messages, earlier: "", evidence, thoughts:page.thoughts, rawIDs:page.rawIDs };
    }

    function _matchesRepeatedAnswers(sessionID: string, data: var): bool {
        const s = sessionFor(sessionID);
        const prompt = s?.pendingTurn?.prompt || s?.sentPrompt;
        if (!s?.executing || !_accepted[sessionID]?.has(prompt))
            return false;
        const seen = new Map();
        let user = "", at = 0, repeated = false;
        for (let i = data.length - 1; i >= 0; --i) {
            const m = data[i];
            if (!P.isObject(m) || !P.hasMessageID(m))
                return false;
            if (m.type === "user") {
                const row = s.messages[at++];
                if (seen.has(m.id) || row?.role !== "user" || m.id !== row.id || typeof m.text !== "string"
                        || m.text !== row.text || P.attachmentCount(m) !== (row.attachments || 0))
                    return false;
                user = m.id;
                seen.set(m.id, "");
                continue;
            }
            if (!user || m.type !== "assistant" || !Array.isArray(m.content) || !m.content.length)
                return false;
            if (seen.has(m.id)) {
                if (!seen.get(m.id) || seen.get(m.id) === user || user !== prompt || !_parts[sessionID]?.has(m.id))
                    return false;
                repeated = true;
            }
            seen.set(m.id, user);
            for (let j = 0; j < m.content.length; ++j) {
                const part = m.content[j], row = s.messages[at++];
                if (part?.type !== "text" || typeof part.text !== "string" || row?.role !== "assistant"
                        || row.id !== m.id + ":" + j || row.text !== part.text)
                    return false;
            }
        }
        return repeated && user === prompt && at === s.messages.length;
    }

    function displayPage(sessionID: string, data: var, cursors: var, walk: var, cut: var): var {
        const known = _removed[sessionID];
        const ids = data.map(m => m?.id).reverse().concat(walk?.ids || []);
        const anchored = known && ids.some(id => known[id]);
        const earlier = cursors?.next;
        if (cursors != null && (!P.isObject(cursors) || (cursors.next != null && typeof cursors.next !== "string")))
            return null;
        const overlap = walk?.blocked && data.some(m => walk.blocked.has(m?.id));
        const evidence = !overlap && !walk?.invalid && _orderEvidence(sessionID, ids, data, !earlier, cut, walk, anchored);
        if (!evidence) {
            if (!known && !cut && !walk && !cursors?.next && data.length <= Api.HISTORY_PAGE_SIZE && _matchesRepeatedAnswers(sessionID, data))
                return P.historyPage(data, cursors);
            const skipped = earlier && data.every(m => m?.type === "idle");
            if (anchored || (!skipped && (!walk || !_orderEvidence(sessionID, ids.slice(0, data.length), data, false, null))))
                return null;
            const page = P.historyPage(data, cursors);
            if (page.earlier)
                page.walk = { invalid: true, ids: [], cursors: (walk?.cursors || []).concat(page.earlier) };
            return page;
        }
        const { fresh } = evidence;
        const page = P.historyPage(data, cursors, m => fresh?.has(m.id) || (!known?.[m.id] && !evidence.learned[m.id] && !evidence.hidden?.has(m.id)));
        if (walk?.blocked)
            evidence.complete = false;
        if (page.earlier) {
            page.walk = { ids, starters: evidence.starters, shells: evidence.shells, continuations: evidence.continuations, blocked: walk?.blocked,
                deliveryThrough: evidence.deliveryThrough, cursors: (walk?.cursors || []).concat(page.earlier) };
            if (fresh || (!anchored && walk?.fresh))
                page.walk.fresh = fresh || walk.fresh;
            else if (anchored) {
                page.walk.cutSize = data.length + (walk?.cutSize || 0);
                page.cutRange = ids.slice(0, page.walk.cutSize);
            }
        }
        if (page.earlier && !known && !cut && !walk && _unverified.has(sessionID)) {
            const prefix = _repeatedPrefix(sessionID, page.messages, evidence);
            if (prefix) {
                page.displayPrefix = prefix;
                delete page.actionTurn;
                return page;
            }
        }
        page.evidence = evidence;
        return page;
    }

    function _repeatedPrefix(id: string, fresh: var, evidence: var): var {
        const session = sessionFor(id), prior = session?.confirmed?.rows, prompt = session?.sentPrompt;
        if (!session?.executing || session.pendingTurn || !_accepted[id]?.has(prompt) || session.earlier !== ""
                || session.refreshFailed || session.cutRange || !prior || prior.length <= fresh.length
                || fresh.length !== Api.HISTORY_PAGE_SIZE || evidence.ids.length !== fresh.length
                || fresh[0].role !== "user" || fresh[fresh.length - 1].answer?.starter?.id !== prompt)
            return null;
        const offset = prior.length - fresh.length;
        for (let i = 0; i < fresh.length; ++i) {
            const row = fresh[i], old = prior[offset + i];
            if (evidence.ids[i] !== P.serverMessageID(row) || row.id !== old.id || row.role !== old.role
                    || row.text !== old.text || row.attachments !== old.attachments
                    || (row.role === "assistant" && !P.sameStarter(row.answer?.starter, old.answer?.starter)))
                return null;
        }
        let repeated = false;
        for (let i = 0; i < offset; ++i) {
            const old = prior[i], owner = old.answer?.starter, mid = P.serverMessageID(old);
            if (evidence.seen.has(owner?.id))
                return null;
            const at = evidence.seen.get(mid);
            if (at === undefined)
                continue;
            if (!owner?.displayOnly || old.id !== fresh[at].id || fresh[at].answer?.starter?.id !== prompt || !_parts[id]?.has(mid))
                return null;
            repeated = true;
        }
        return repeated ? prior.slice(0, offset) : null;
    }

    function _acceptEvidence(sessionID: string, evidence: var): void {
        if (!evidence)
            return;
        const { learned, following, complete, fresh, reset } = evidence;
        const raw = _raw.get(sessionID);
        if (fresh) {
            for (const id of fresh) {
                _accepted[sessionID]?.delete(id);
                _removed[sessionID][id]?.hidden?.delete(id);
                delete _removed[sessionID][id];
                if (raw?.[id]?.currentShell)
                    delete raw[id].currentShell;
            }
        }
        if (reset?.size) {
            const parents = _parents[sessionID];
            for (const id of reset) {
                if (parents)
                    delete parents[id];
                if (raw)
                    delete raw[id];
            }
            for (const id in raw) {
                if (reset.has(raw[id].next))
                    delete raw[id].next;
                if (reset.has(raw[id].prior))
                    delete raw[id].prior;
                if (reset.has(parents?.[id]))
                    delete parents[id];
            }
        }
        if (Object.keys(learned).length) {
            const known = _removed[sessionID];
            for (const { start, end, owner, inference } of evidence.ranges.values()) {
                if (!inference)
                    continue;
                for (let i = start; i <= end; ++i) {
                    const id = evidence.ids[i];
                    const source = known[id]?.inferred ? known[id] : raw?.[id]?.displaced;
                    if (source?.inferred !== owner)
                        continue;
                    if (!source.dependents)
                        source.dependents = new Set();
                    source.dependents.add(inference);
                }
            }
            Object.assign(known, learned);
            const parents = _parents[sessionID];
            if (parents) {
                for (const id in parents) {
                    if (learned[id] || learned[parents[id]])
                        parents[id] = null;
                }
            }
            for (const id in raw)
                if (learned[raw[id].prior] && !raw[id].continuation)
                    delete raw[id].prior;
        }
        if (complete) {
            for (const { owner, id } of following) {
                if (!owner.following)
                    owner.following = new Set();
                owner.following.add(id);
            }
        }
        _observeOrder(sessionID, evidence, complete, true);
        (fresh || reset)?.forEach(id => _redelivered[sessionID]?.delete(id));
    }

    function _repeatDelivery(sessionID: string, session: var, page: var): void {
        const prior = session.walk, load = reading(sessionID);
        if (!prior?.fresh || prior.invalid || prior.blocked || !_canVerifyDeliveries(load)
                || load.live || load.unverified || load.beforeCut || session.refreshFailed
                || !session.confirmed?.rows || session.earlier !== page.earlier || !P.sameList(prior.ids, page.walk.ids))
            return;
        const raw = _raw.get(sessionID);
        for (const row of page.messages) {
            const id = row.answer?.starter?.id;
            const seen = raw?.[id]?.seenAt;
            if (!seen?.receipt || seen.serial > prior.deliveryThrough || (seen.window.through != null && !seen.window.disconnected)
                    || !prior.fresh.has(id) || !page.evidence.starters.has(id))
                continue;
            const selection = P.actionSelection(page.messages, row.id);
            if (selection && P.sameAction(session.confirmed.rows, selection)) {
                page.evidence.repeated = id;
                page.walk.fresh = new Set([id]);
            }
            return;
        }
    }

    function acceptPage(sessionID: string, session: var, page: var, gap = false, earlier = false): var {
        if (gap || (page && !page.evidence))
            _unverified.add(sessionID);
        else if (page && !earlier) {
            if (_unverified.has(sessionID) && page.earlier)
                session = Object.assign({}, session, { walk: { invalid: true } });
            else if (page.walk && !page.walk.fresh && !page.cutRange)
                _repeatDelivery(sessionID, session, page);
            _unverified.delete(sessionID);
        }
        _acceptEvidence(sessionID, page?.evidence);
        const known = _removed[sessionID];
        if (!known)
            return session;
        const cursorID = session.textCursor?.id;
        const mid = P.targetID(cursorID);
        const ids = page?.evidence?.ids;
        if (mid && !known[mid] && session.textCursor.state !== "closed" && ids
                && !ids.includes(mid) && ids.some(id => known[id]?.hidden?.has(mid))) {
            const at = session.messages.findIndex(m => m.role === "assistant" && !m.archiveKey && m.id === cursorID);
            if (at >= 0 && !_streams[sessionID]?.has(cursorID)) {
                if (!_streams[sessionID])
                    _streams[sessionID] = new Map();
                _streams[sessionID].set(cursorID, P.cutPart(session.messages, at));
            }
            page.evidence.hidden.add(mid);
        }
        const visible = row => {
            const id = P.serverMessageID(row);
            return !known[id] && !page?.evidence?.hidden?.has(id);
        };
        const messages = session.messages.filter(visible);
        const confirmed = P.filterRange(session.confirmed, visible, messages);
        const removed = part => part && known[P.boundaryID(part.id)];
        const retired = part => part && (removed(part) || known[part.user] || known[part.acknowledged]
            || known[session.acknowledged?.get(part.user)] || known[P.boundaryID(part.after)]
            || known[P.boundaryID(part.step)] || known[P.boundaryID(part.compaction)] || known[P.boundaryID(part.compactionAfter)]);
        _streams[sessionID]?.forEach((part, id) => {
            if (removed(part))
                _streams[sessionID].delete(id);
            else if (retired(part))
                part.continuous = false;
        });
        const cursor = removed(session.textCursor);
        const paused = retired(session.pausedText);
        const removedUser = id => id && (known[id] || known[session.acknowledged?.get(id)]);
        const retiredPrompt = removedUser(session.pendingTurn?.prompt || session.pendingTurn?.previous);
        const retiredAction = removedUser(session.actionTurn?.id);
        const retiredSent = removedUser(session.sentPrompt);
        const queue = session.pendingTurn?.queue;
        const retiredQueued = queue?.some(removedUser);
        const continuing = retired(session.pendingTurn?.continuing);
        const observed = session.pendingTurn?.observed;
        const retiredStep = observed && known[P.boundaryID(observed)];
        const compaction = P.filterCompactions(session.compaction, retired, retiredPrompt);
        const inherited = P.filterInherited(session.inheritedText, removed, retired);
        if (messages.length === session.messages.length && !cursor && !paused && !retiredPrompt && !retiredStep
                && !retiredSent && !retiredAction && !retiredQueued && !continuing && confirmed.length === (session.confirmed?.length || 0)
                && compaction === session.compaction && inherited === session.inheritedText)
            return session;
        P.retireTextGenerations(session);
        const next = Object.assign({}, session, { messages: P.historyRows(messages), confirmed });
        if (cursor) {
            delete next.textCursor;
            delete next.skippedText;
        }
        if (paused)
            delete next.pausedText;
        if (retiredPrompt) {
            delete next.pendingTurn;
        } else {
            if (retiredStep) {
                next.pendingTurn = Object.assign({}, next.pendingTurn);
                delete next.pendingTurn.observed;
            }
            if (retiredQueued)
                next.pendingTurn = Object.assign({}, next.pendingTurn, { queue: queue.filter(id => !removedUser(id)) });
            if (continuing)
                P.endContinuation(next);
        }
        if (retiredSent)
            delete next.sentPrompt;
        if (retiredAction)
            delete next.actionTurn;
        if (compaction)
            next.compaction = compaction;
        else
            delete next.compaction;
        if (inherited)
            next.inheritedText = inherited;
        else
            delete next.inheritedText;
        return next;
    }

    function _proofResult(job: var, all: var): void {
        const id = job.id;
        if (_jobs[id] !== job || job.step !== "proof")
            return;
        const exact = all && all.length === job.prefix.length && job.prefix.every((mid, i) => all[i]?.id === mid);
        const visible = afterCut(id, all, job.observed);
        if (visible) {
            _acceptEvidence(id, visible.evidence);
            job.loaded = true;
            checkedHistory(id, visible.messages);
        }
        if (!exact || !visible || all.some(m => wasRemoved(id, m.id)))
            _interrupt(job);
        else
            _finish(job, { step: "done" });
    }

    function _retry(job: var): void {
        job.step = "retry";
        ++job.serial;
        check(job.id, (ok, data) => {
            if (_jobs[job.id] !== job)
                return;
            _release(job);
            if (ok && data && data.id === job.id && !data.revert && Date.now() - job.started < P.ACTION_MS)
                resend(job.id, job.text, job.owner);
            else
                _recover(job);
        });
    }

    function _interrupt(job: var, refreshing = false): void {
        if (_jobs[job.id] !== job)
            return;
        check(job.id, null);
        _release(job);
        if (job.committing && (job.status < 0 || job.uncertain))
            _recover(job, refreshing);
        else {
            if (!refreshing)
                stale(job.id);
            told(job.what + ": the revert changed or timed out. Checking the conversation.");
        }
    }

    function _recover(job: var, refreshing = false): void {
        compose(job.id, job.text, job.owner, !job.loaded && !refreshing);
        told(job.step === "retry" ? "The revert completed. Retry was not sent. The original text was kept."
            : "Could not confirm the edit. Check the conversation before sending. The original text was kept.");
    }

    function _showCut(job: var): void {
        if (job.observed)
            return;
        job.observed = { messageID: job.messageID, prefix: job.prefix };
        _rememberCut(job.id, job.messageID, job.removed, job.prefix);
        staged(job.id, null);
        reverted(job.id, job.messageID, job.kind === "edit" && !job.loaded ? job.observed : null);
    }

    function _finish(job: var, next: var): void {
        if (_jobs[job.id] !== job)
            return;
        const late = Date.now() - job.started >= P.ACTION_MS;
        const why = P.statusReason(job.status < 0 ? 0 : job.status);
        if (next.step === "done") {
            _showCut(job);
            if (late || job.kind === "edit") {
                check(job.id, null);
                _release(job);
                compose(job.id, job.text, job.owner, false);
                told("Later messages were removed. Review the original message before sending.");
            } else {
                _retry(job);
            }
            return;
        }
        if (next.step === "refused" || next.step === "staged")
            staged(job.id, next.revert || { messageID: next.messageID || job.messageID });
        else if (job.touched || job.kind === "clear")
            staged(job.id, null);
        if (job.step === "clear")
            check(job.id, null);
        _release(job);
        if (job.uncertain) {
            _recover(job);
            return;
        }
        if (job.status === 404 || job.step === "verify" || next.step === "refused")
            stale(job.id);
        if (next.revert?.reviewFiles)
            told(P.sendBlock({ revert: next.revert }, false));
        else if (next.step === "refused" || next.step === "staged")
            told(job.what + ". A revert may be staged: sending is blocked until it is cleared.");
        else if (job.kind === "clear")
            told(job.step === "clear" ? "Checking that the revert was cleared." : "The server reports no staged revert.");
        else
            told(job.what + ": " + why);
    }

    function _expire(now: real): void {
        Object.keys(_jobs).forEach(id => {
            const job = _jobs[id];
            if (now - job.started < P.ACTION_MS)
                return;
            job.late = true;
            if (job.touched || job.kind === "clear") {
                _interrupt(job);
                return;
            }
            _release(job);
            if (job.step === "fork") {
                told("The fork is taking long. It will be added to the rail when it is ready.");
            } else {
                told(job.what + ": the server did not answer");
            }
        });
    }

    function _release(job: var): void {
        if (_jobs[job.id] !== job)
            return;
        if (job.kind !== "fork" && _checking[job.id])
            _checking[job.id].advance = null;
        delete _jobs[job.id];
        _mark(job.id, false);
    }

    function _end(job: var, text: string): void {
        _release(job);
        told(text);
    }

    function _mark(id: string, on: bool): void {
        const next = Object.assign({}, acting);
        if (on)
            next[id] = true;
        else
            delete next[id];
        acting = next;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.active && Object.keys(root.acting).length > 0
        onTriggered: root._expire(Date.now())
    }

    onActiveChanged: if (active) _expire(Date.now())
}
