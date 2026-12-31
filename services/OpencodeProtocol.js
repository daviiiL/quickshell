var EVENT_TYPES = [
    "experimental.job.updated",
    "session.created",
    "session.deleted",
    "session.renamed",
    "session.viewed",
    "session.moved",
    "session.inbox.delivered",
    "session.inbox.enqueued",
    "session.model.selected",
    "session.usage.updated",
    "session.inbox.cancelled",
    "session.shell.started",
    "session.shell.ended",
    "session.execution.started",
    "session.execution.succeeded",
    "session.execution.failed",
    "session.execution.interrupted",
    "session.step.failed",
    "session.reasoning.started",
    "session.reasoning.delta",
    "session.reasoning.ended",
    "session.text.started",
    "session.text.delta",
    "session.text.ended",
    "session.tool.input.started",
    "session.tool.called",
    "session.tool.success",
    "session.tool.failed",
    "session.compaction.started",
    "session.compaction.ended",
    "session.compaction.failed",
    "session.revert.staged",
    "session.revert.cleared",
    "session.revert.committed",
    "permission.asked",
    "permission.replied",
    "form.created",
    "form.replied",
    "form.cancelled",
];

var RELAYED = ["permission.asked", "permission.replied", "form.created", "form.replied", "form.cancelled"];
var TURN_ENDS = ["session.execution.succeeded", "session.execution.failed", "session.execution.interrupted", "session.deleted"];

var DONE_MS = 1500;
var STARTING_MS = 10000;
var METER_SEGMENTS = 8;
var ARM_MS = 600;
var ACTION_MS = 15000;
var COMPLETIONS_KEPT = 32;
var DELIVERY_READS = 4;
var REVIEW_CHARS = 64000;
var REVIEW_LINES = 400;
var NEW_SESSION_AGENT = "build";

function isObject(v) { return v !== null && typeof v === "object" && !Array.isArray(v); }

function parseSseLine(line) {
    if (typeof line !== "string" || line.indexOf("data:") !== 0) return null;
    try {
        const value = JSON.parse(line.slice(5));
        return isObject(value) ? value : null;
    } catch (e) {
        return null;
    }
}

function parseModelRef(s) {
    if (typeof s !== "string") return null;
    const slash = s.indexOf("/");
    if (slash <= 0) return null;
    const hash = s.lastIndexOf("#");
    const id = hash > slash ? s.slice(slash + 1, hash) : s.slice(slash + 1);
    if (!id) return null;
    const ref = { providerID: s.slice(0, slash), id: id };
    if (hash > slash && hash < s.length - 1) ref.variant = s.slice(hash + 1);
    return ref;
}

function formatModelRef(ref) {
    if (typeof ref === "string") ref = parseModelRef(ref);
    if (!isObject(ref) || !ref.providerID || !ref.id) return "";
    const base = ref.providerID + "/" + ref.id;
    return ref.variant && ref.variant !== "default" ? base + "#" + ref.variant : base;
}

function newSession(directory, modelRefString) {
    return {
        sessionID: "",
        directory: directory,
        model: modelRefString,
        title: "",
        status: "draft",
        executing: false,
        messages: [],
        permission: null,
        asks: [],
        form: null,
        revert: null,
        usage: null,
        cost: 0,
        unseen: false,
        doneAt: 0,
    };
}

function isSessionID(id) {
    return typeof id === "string" && id.startsWith("ses_") && id.length > 4;
}

function rootSession(id, parents, stopAt = "") {
    const seen = new Set();
    while (id !== stopAt && parents[id] && !seen.has(id)) {
        seen.add(id);
        id = parents[id];
    }
    return id;
}

function activeAgents(current, parents, running, jobs, names) {
    if (!current) return [];
    const active = new Set(running);
    for (const job of jobs) {
        const seen = new Set();
        let id = job.kind === "subagent" ? job.childSessionID : job.sessionID;
        while (isSessionID(id) && !seen.has(id)) {
            seen.add(id);
            active.add(id);
            id = parents[id];
        }
    }
    const result = [];
    for (const id of active) {
        if (id === current || rootSession(id, parents, current) !== current) continue;
        const info = names[id];
        result.push({id, title:info?.title || info?.agent || id, agent:info?.agent || ""});
    }
    return result;
}

function activeShells(current, parents, jobs, names) {
    if (!current) return [];
    const own = [], nested = [];
    for (const job of jobs) {
        if (job?.kind !== "shell" || job.status !== "running" || !job.id || !isSessionID(job.sessionID)) continue;
        const mine = job.sessionID === current;
        if (!mine && rootSession(job.sessionID, parents, current) !== current) continue;
        const info = names[job.sessionID];
        const title = String(job.command || job.title || "").replace(/\s+/g, " ").trim();
        (mine ? own : nested).push({started:job.time?.started || 0, row:{id:job.id, title:title || job.id,
            agent:mine ? "shell" : info?.title || info?.agent || job.sessionID, shell:true}});
    }
    const ordered = list => list.sort((a, b) => a.started - b.started).map(entry => entry.row);
    return ordered(own).concat(ordered(nested));
}

function elapsedLabel(ms) {
    if (!Number.isFinite(ms) || ms < 0) return "";
    const seconds = Math.floor(ms / 1000), minutes = Math.floor(seconds / 60), hours = Math.floor(minutes / 60);
    if (hours) return hours + "h " + minutes % 60 + "m";
    return minutes ? minutes + "m " + seconds % 60 + "s" : seconds + "s";
}

function activityLabel(agents, shells, noun, separator) {
    const parts = [];
    if (agents > 0) parts.push(agents + " " + noun + (agents === 1 ? "" : "s"));
    if (shells > 0) parts.push(shells + (shells === 1 ? " shell" : " shells"));
    return parts.join(separator);
}

function eventSessionID(event) {
    const data = event.data;
    if (!isObject(data)) return "";
    if (typeof data.sessionID === "string") return data.sessionID;
    if (isObject(data.form) && typeof data.form.sessionID === "string") return data.form.sessionID;
    return "";
}

function readdress(event, sessionID) {
    if (!isObject(event) || !isObject(event.data)) return event;
    const data = Object.assign({}, event.data, {
        sessionID: sessionID,
        originSessionID: event.data.originSessionID || eventSessionID(event),
    });
    if (isObject(data.form)) data.form = Object.assign({}, data.form, { sessionID: sessionID });
    return Object.assign({}, event, { data: data });
}

function errorText(data) {
    if (isObject(data.error) && data.error.message) return String(data.error.message);
    if (typeof data.error === "string" && data.error) return data.error;
    return "Something went wrong";
}

function userKey(id) {
    return isRawID(id) && id.includes(":") ? "user:" + id : id;
}

function historyKey(m) {
    if (m.role === "shell") return "shell:" + m.shellID;
    if (m.role === "user") return userKey(m.id);
    if ((m.role === "note" || m.role === "error") && isRawID(m.id) && m.id.includes(":")) return "compaction:" + m.id;
    if (m.role === "report" && m.id.includes(":")) return "report:" + m.id;
    return m.role === "tool" ? "tool:" + JSON.stringify([m.messageID || "", m.id]) : m.id;
}

function transcriptKey(m) {
    return m.archiveKey || historyKey(m);
}

function rawStarter(msg) {
    if (!hasMessageID(msg) || (msg.type !== "user" && msg.type !== "synthetic") || typeof msg.text !== "string")
        return null;
    for (const field of ["files", "agents", "skills"])
        if (msg[field] !== undefined && !Array.isArray(msg[field])) return null;
    return { type: msg.type, id: msg.id, text: msg.text, attachments: attachmentCount(msg) };
}

function sameStarter(a, b) {
    return a === b || (!!a && !!b && a.type === b.type && a.id === b.id && a.text === b.text && a.attachments === b.attachments);
}

function bindAnswer(row, starter, persisted = false, run = null) {
    if (starter)
        Object.defineProperty(row, "answer", { value: { starter, persisted, run } });
    return row;
}

function copyRow(row, changes, starter = row.answer?.starter) {
    const copy = Object.assign({}, row, changes);
    if (!copy.streaming && copy.streamPosition !== undefined) delete copy.streamPosition;
    if (row.completedStep && !copy.archiveKey)
        Object.defineProperty(copy, "completedStep", { value: true });
    return bindAnswer(copy, starter);
}

function unbindAnswer(session, id) {
    const unbind = rows => historyRows(rows.map(row => row.answer?.persisted && !row.archiveKey && serverMessageID(row) === id
        ? Object.assign({}, row) : row));
    const messages = unbind(session.messages), prior = session.confirmed;
    if (!prior?.rows) return { messages };
    const confirmed = confirmedRange(unbind(prior.rows));
    if (prior.cutAfter) Object.defineProperty(confirmed, "cutAfter", { value: prior.cutAfter });
    return { messages, confirmed };
}

function checkAnswer(row, server) {
    if (row === server || !server || !row.answer) return row;
    if (sameStarter(row.answer.starter, server.answer?.starter)) return row;
    return Object.assign({}, row);
}

function archivedPart(row, user) {
    return copyRow(row, { archiveKey: row.id + ":before:" + user, beforeUser: user, streaming: false });
}

function withMessage(messages, index, make, change, insert) {
    if (index < 0 && insert === undefined) return make ? messages.concat([change(make())]) : messages;
    const out = messages.slice();
    if (index < 0) out.splice(insert, 0, change(make()));
    else out[index] = change(Object.assign({}, messages[index]), messages[index]);
    return out;
}

function appended(messages, role, text, now, local) {
    const id = role + ":" + (local || now + ":" + messages.length);
    return messages.concat([{ id: id, role: role, text: text, streaming: false }]);
}

function appendedError(messages, text, now) {
    const last = messages[messages.length - 1];
    if (last?.role === "error" && last.text === text && !last.autoFailure) return messages;
    return appended(messages, "error", text, now);
}

function settled(messages, toolState) {
    return messages.map(function (m) {
        const running = m.tool && m.tool.state === "running";
        if (!m.streaming && !running) return m;
        revokeText(m);
        const out = copyRow(m, { streaming: false });
        if (running) out.tool = Object.assign({}, m.tool, { state: toolState });
        return out;
    });
}

let sourceKey, retiredKey;
let generationPrefix = "";
let generationSerial = 0;

function textSourceKey() {
    if (!sourceKey) sourceKey = Symbol.for("qs.OpencodeProtocol.textSource");
    return sourceKey;
}

function newTextGeneration() {
    if (!Number.isSafeInteger(generationSerial + 1)) return "";
    if (!generationPrefix) {
        for (let i = 0; i < 4; ++i)
            generationPrefix += Math.floor(Math.random() * Math.pow(2, 48)).toString(36) + ":";
    }
    return generationPrefix + ++generationSerial;
}

function textStep(messages) {
    const step = messages && messages[textSourceKey()];
    return step && step.messages === messages ? step : null;
}

function textSource(session) {
    const step = session && textStep(session.messages);
    const source = step && step.source;
    return source && source.key === session.key && source.sessionID === session.sessionID ? source : null;
}

function directTextStep(messages, before, after) {
    const step = textStep(messages);
    return step && step.before === before && step.after === after;
}

function textProof(message) {
    const proof = message && message[textSourceKey()];
    return proof && proof.source && proof.row === message ? proof : null;
}

function appendGeneration(session, message) {
    const proof = textProof(message);
    return proof && proof.source === textSource(session) ? proof.generation : "";
}

function revokeText(message, step) {
    const proof = textProof(message);
    if (!proof || !proof.generation) return;
    const source = proof.source, before = source.revision;
    proof.generation = "";
    source.revision = {};
    if (step && step.source === source) {
        step.before = before;
        step.after = source.revision;
    }
}

function retirementSlot(messages) {
    if (!retiredKey) retiredKey = Symbol.for("qs.OpencodeProtocol.retiredText");
    const slot = messages[retiredKey];
    if (slot && (!slot.retired || slot.retired === messages)) return slot;
    if (!Object.isExtensible(messages) || (slot && !Object.getOwnPropertyDescriptor(messages, retiredKey)?.configurable))
        return null;
    const fresh = {};
    Object.defineProperty(messages, retiredKey, { value: fresh, configurable: true });
    return fresh;
}

function historyRows(messages) {
    retirementSlot(messages);
    return messages;
}

function retireTextGenerations(session) {
    const messages = session.messages;
    if (!messages?.length) return;
    const slot = textStep(messages) || retirementSlot(messages);
    if (slot?.retired === messages) return;
    messages.forEach(m => revokeText(m));
    if (slot) slot.retired = messages;
}

function invalidateTextGenerations(session, replacements) {
    const key = textSourceKey();
    if (!session.messages.some(m => m[key])) return session;
    const messages = session.messages.map(function (m) {
        if (!m[key]) return m;
        revokeText(m);
        const clean = copyRow(m);
        if (replacements) replacements.set(m, clean);
        return clean;
    });
    return Object.assign({}, session, { messages });
}

function clearTextContinuity(next, recovering = false) {
    delete next.pausedText;
    delete next.inheritedText;
    delete next.textCursor;
    delete next.skippedText;
    if (!recovering || !next.compaction || next.pendingTurn?.prompt)
        delete next.pendingTurn;
    if (!recovering) delete next.compaction;
    if (!recovering || !next.autoAttempt) {
        delete next.autoAttempt;
        delete next.lastDeliveryID;
    }
    delete next.queuedAfter;
    delete next.actionTurn;
    delete next.sentPrompt;
    delete next.acknowledged;
    delete next.deferredInbox;
}

function isTurnUser(row) {
    return row.role === "user" && !row.failedCreation;
}

function stepEnd(rows, end) {
    while (end > 0 && rows[end - 1].role === "report") --end;
    return end;
}

function textBoundary(rows, end) {
    end = stepEnd(rows, end);
    const previous = rows[end - 1], before = stepEnd(rows, end - 1);
    let i = end - 1;
    let compaction = -1;
    while (i >= 0 && !isTurnUser(rows[i])) {
        if (compaction < 0 && rows[i].role === "note" && rows[i].text === "compacted")
            compaction = i;
        --i;
    }
    const edge = {
        user: rows[i]?.id || "",
        after: previous ? transcriptKey(previous) : "",
        note: previous?.role === "note" ? previous.text : "",
        step: previous?.role === "note" && before > 0 ? transcriptKey(rows[before - 1]) : ""
    };
    if (compaction >= 0) {
        const prior = stepEnd(rows, compaction);
        edge.compaction = historyKey(rows[compaction]);
        if (prior && edge.compaction?.startsWith("note:"))
            edge.compactionAfter = transcriptKey(rows[prior - 1]);
    }
    return edge;
}

function advanceBoundary(edge, row) {
    if (row.role === "report") return;
    if (isTurnUser(row)) {
        edge.user = row.id;
        delete edge.compaction;
        delete edge.compactionAfter;
    }
    const note = row.role === "note";
    if (note && row.text === "compacted") {
        edge.compaction = historyKey(row);
        if (row.id?.startsWith("note:")) edge.compactionAfter = edge.after;
        else delete edge.compactionAfter;
    }
    edge.note = note ? row.text : "";
    edge.step = note ? edge.after : "";
    edge.after = transcriptKey(row);
}

function matchesBoundary(part, edge, aliases, notes) {
    const alias = key => aliases?.get(key) || key;
    const note = notes?.get(part.after), step = alias(part.step);
    return edge.note === part.note && alias(edge.step) === (note && note.anchor === step ? note.after : step)
        && ["user", "after", "compaction"].every(k => alias(edge[k]) === alias(part[k]));
}

function toolKey(key) {
    if (typeof key !== "string" || !key.startsWith("tool:")) return null;
    try {
        const pair = JSON.parse(key.slice(5));
        return Array.isArray(pair) ? pair : null;
    } catch (e) {
        return null;
    }
}

function boundaryID(key) {
    if (typeof key === "string" && key.startsWith("user:msg_")) return key.slice(5);
    if (typeof key === "string" && key.startsWith("compaction:msg_")) return key.slice(11);
    const pair = toolKey(key);
    if (pair && isServerID(pair[0])) return pair[0];
    const archive = typeof key === "string" ? key.indexOf(":before:") : -1;
    return targetID(archive < 0 ? key : key.slice(0, archive));
}

function cutPart(rows, at) {
    const row = rows[at];
    return Object.assign(textBoundary(rows, at), {
        id: row.id, text: row.text, continuous: true, row, position: row.text.length, runs: []
    });
}

function appendRun(runs, start, length, offset = start, gap) {
    if (!length) return;
    const last = runs[runs.length - 1];
    if (!gap && last && last.start + last.length === start && last.offset + last.length === offset)
        runs[runs.length - 1] = { start: last.start, offset: last.offset, length: last.length + length, gap: last.gap };
    else runs.push({ start, offset, length, gap });
}

function receivedText(runs, text) {
    return runs?.map(run => text.slice(run.offset, run.offset + run.length)).join("") || "";
}

function receivedLength(runs) {
    return runs.reduce((size, run) => size + run.length, 0);
}

function textReceipts(parts, hiddenOnly = false) {
    if (!parts?.size) return null;
    const receipts = new Map();
    parts.forEach((part, id) => {
        if (part.hiddenTurn) receipts.set(id, { turn: part.hiddenTurn, length: part.row.text.length });
        else if (!hiddenOnly && !part.confirmed) receipts.set(id, receivedLength(part.runs));
    });
    return receipts;
}

function resumeReceipts(session, parts) {
    const source = textSource(session);
    if (!parts || !source?.hasReceipts || session.staleRows || session.pendingTurn) return;
    const edge = textBoundary([], 0);
    for (const row of session.messages) {
        const proof = textProof(row);
        if (proof?.receipt && proof.source === source && proof.generation && row.streaming && !row.archiveKey
                && edge.user === proof.receipt.user && !parts.has(row.id) && !session.inheritedText?.has(row.id)) {
            const runs = proof.receipt.runs.slice(), last = runs[runs.length - 1];
            const end = last.start + last.length;
            if (end < row.text.length) appendRun(runs, end, row.text.length - end);
            parts.set(row.id, Object.assign({}, edge, { id: row.id, text: row.text, row, runs,
                position: row.text.length, continuous: true, confirmed: true }));
        }
        advanceBoundary(edge, row);
    }
}

function closeText(next, id) {
    const part = id || next.textCursor?.id;
    if (part) next.textCursor = { id: part, state: "closed" };
    delete next.pausedText;
    delete next.skippedText;
}

function endContinuation(next) {
    if (!next.pendingTurn?.continuing) return;
    if (next.sentPrompt && next.sentPrompt === next.pendingTurn.prompt) {
        delete next.pendingTurn;
        return;
    }
    next.pendingTurn = Object.assign({}, next.pendingTurn);
    delete next.pendingTurn.continuing;
}

function streamPosition(row) {
    return row?.streamPosition ?? row?.text.length ?? 0;
}

function streamPrefix(row, text, position, streaming = row.streaming) {
    const copy = copyRow(row, { text, streaming });
    if (streaming && position < text.length) copy.streamPosition = position;
    else delete copy.streamPosition;
    return copy;
}

function streamPart(rows, continuous, at = rows.length - 1) {
    const row = rows[at], part = textBoundary(rows, at);
    if (row.streamPosition !== undefined) part.position = row.streamPosition;
    return Object.assign(part, { id: row.id, text: row.text, continuous, streaming: row.streaming });
}

function sameAssistant(row, id) {
    if (row?.archiveKey || (row?.role !== "assistant" && row?.role !== "tool")) return false;
    const owner = targetID(id);
    return !!owner && serverMessageID(row) === owner;
}

function beforeShells(rows, skipInbox = false) {
    let end = rows.length;
    while (end && (rows[end - 1].role === "shell" || (skipInbox && rows[end - 1].inbox))) --end;
    return end;
}

function assistantInsert(rows, parent) {
    const end = beforeShells(rows);
    if (end < rows.length && sameAssistant(rows[end - 1], parent)) return end;
}

function streamTailIndex(rows, id) {
    let at = rows.length - 1;
    while (rows[at]?.inbox || rows[at]?.role === "shell" || (rows[at]?.role === "note" && rows[at].id?.startsWith("note:") && rows[at].text !== "compacted")) --at;
    while (rows[at]?.id !== id && !rows[at]?.streaming && sameAssistant(rows[at], id)) --at;
    return at;
}

function promptPredecessor(rows, end) {
    const tail = rows[end - 1];
    if (tail?.archiveKey || (tail?.role !== "assistant" && tail?.role !== "tool")) return;
    const assistant = serverMessageID(tail);
    if (!assistant) return;
    const user = tail.turnUser || tail.answer?.starter?.id || textBoundary(rows, end - 1).user;
    return { assistant, user, live: tail.streaming ? tail.id : "" };
}

function beginPrompt(session, local, viewed, text) {
    const next = Object.assign({}, session);
    const pending = session.pendingTurn, cursor = session.textCursor;
    if (cursor?.state !== "live" || targetID(cursor.id) !== session.queuedAfter?.assistant) {
        delete next.textCursor;
        delete next.skippedText;
        delete next.inheritedText;
    }
    delete next.pausedText;
    delete next.compaction;
    next.pendingTurn = { prompt: local };
    if (typeof text === "string")
        next.actionTurn = { type: "user", id: local, text, attachments: 0 };
    else
        delete next.actionTurn;
    if (pending?.prompt) {
        next.pendingTurn.queue = pending.delivered === pending.prompt ? pending.queue : (pending.queue || []).concat(pending.prompt);
        if (pending.delivered && next.pendingTurn.queue?.length) next.pendingTurn.delivered = pending.delivered;
    }
    if (pending?.continuing) next.pendingTurn.continuing = pending.continuing;
    else if (cursor?.state === "live" && !session.skippedText) {
        const rows = session.messages, part = session.pausedText;
        const at = viewed ? streamTailIndex(rows, cursor.id) : rows.length - 1;
        const tail = rows[at];
        if (tail?.role === "assistant" && tail.streaming && !tail.archiveKey && tail.id === cursor.id
                && (at === rows.length - 1 || !tail.reused)) {
            if (!session.staleRows?.has(tail))
                next.pendingTurn.continuing = streamPart(rows, true, at);
            else if (viewed && part?.continuous && part.streaming && part.id === cursor.id && part.text === tail.text
                    && matchesBoundary(part, textBoundary(rows, at), session.acknowledged))
                next.pendingTurn.continuing = part;
        } else if (viewed && part?.continuous && part.streaming && part.id === cursor.id &&
                matchesBoundary(part, textBoundary(rows, rows.length), session.acknowledged)) {
            next.pendingTurn.continuing = part;
            next.messages = rows.concat([{ id: part.id, role: "assistant", text: part.text, streaming: true, model: session.model, turnUser: part.user }]);
        }
    }
    if (session.executing || next.pendingTurn.continuing)
        next.queuedAfter = promptPredecessor(next.messages, next.messages.length) || session.queuedAfter || { assistant: "" };
    else delete next.queuedAfter;
    return next;
}

function awaitingPromptStart(session) {
    const turn = session.pendingTurn;
    return isServerID(turn?.prompt) && !turn.started && !turn.observed && !session.textCursor
        && session.actionTurn?.type === "user" && session.actionTurn.id === turn.prompt;
}

function acknowledgeAnswers(next, messages, local, id) {
    if (next.actionTurn?.id === local)
        next.actionTurn = Object.assign({}, next.actionTurn, { id });
    for (let i = 0; i < messages.length; ++i) {
        const row = messages[i], starter = row.answer?.starter;
        if (starter?.id === local)
            messages[i] = copyRow(row, null, Object.assign({}, starter, { id }));
    }
}

function settlePrompt(next, local, accepted, rejected) {
    if (accepted && next.queuedAfter?.user === local)
        next.queuedAfter = Object.assign({}, next.queuedAfter, { user: accepted });
    const pending = next.pendingTurn;
    if (!pending?.prompt) return;
    const prompts = (pending.queue || []).concat(pending.prompt);
    const at = prompts.indexOf(local);
    if (at < 0) return;
    const newerAccepted = at < prompts.length - 1 && prompts.some((id, i) => i > at && isServerID(id));
    if (accepted) prompts[at] = accepted;
    else prompts.splice(at, 1);
    if (newerAccepted) {
        prompts.pop();
        next.pendingTurn = Object.assign({}, pending, { queue: prompts });
        return;
    }
    if (!rejected) delete next.sentPrompt;
    const part = (rejected || (accepted && (next.executing || next.provisional))) && pending.continuing;
    if (!part && pending.continuing && next.textCursor?.id === pending.continuing.id)
        delete next.textCursor;
    const prior = prompts[prompts.length - 1];
    if (!accepted && isServerID(prior)
            && (!rejected || !next.messages.some(m => m.role === "user" && (next.acknowledged?.get(m.id) || m.id) === prior)))
        prompts.length = 0;
    if (prompts.length) {
        next.pendingTurn = { prompt: prompts.pop() };
        if (pending.delivered) next.pendingTurn.delivered = pending.delivered;
        if (next.pendingTurn.prompt === pending.prompt || (pending.prompt === local && accepted)) {
            if (pending.observed) next.pendingTurn.observed = pending.observed;
            if (pending.started) next.pendingTurn.started = true;
        }
        if (prompts.length) next.pendingTurn.queue = prompts;
        if (part && (next.executing || next.provisional || !isServerID(next.pendingTurn.prompt))) next.pendingTurn.continuing = part;
        return;
    }
    delete next.pendingTurn;
    if (!rejected || !next.messages.some(row => row.inbox && row.id !== local))
        delete next.queuedAfter;
    if (!part) return;
    const row = next.messages.find(m => m.role === "assistant" && !m.archiveKey && m.id === part.id && m.streaming);
    if (!row) return;
    if (!next.textCursor) next.textCursor = { id: part.id, state: "live" };
    next.pausedText = Object.assign({}, part, { text: row.text, position: row.streamPosition });
}

function publishPrompts(rows, aliases) {
    const out = historyRows([]), ids = new Set(rows.map(transcriptKey));
    for (let row of rows) {
        if (row.role === "user" && aliases.has(row.id)) {
            const id = aliases.get(row.id);
            if (!id || (id !== row.id && ids.has(id))) continue;
            ids.add(id);
            row = Object.assign({}, row, { id, inbox: isServerID(id) && !aliases.has(id) });
        } else if (row.role === "assistant") {
            if (aliases.has(row.turnUser)) row = copyRow(row, { turnUser: aliases.get(row.turnUser) || "" });
            const following = aliases.get(row.beforeUser);
            if (following) row = archivedPart(row, following);
        }
        out.push(row);
    }
    return out;
}

function retireQueued(next, retired) {
    const pending = next.pendingTurn;
    if (!pending?.queue?.length) return;
    const queue = pending.queue.filter(id => !retired(id));
    if (queue.length !== pending.queue.length)
        next.pendingTurn = Object.assign({}, pending, { queue });
}

function observeInboxPart(receipt, event) {
    const data = event.data;
    receipt.assistant = data.assistantMessageID;
    if (event.type === "session.text.started")
        receipt.parts.add(textPartID(data));
    else if (event.type === "session.tool.input.started")
        receipt.parts.add(historyKey({ role: "tool", messageID: receipt.assistant, id: data.id }));
}

function placeInboxReplies(next, rows, inbox) {
    const users = new Map(), parts = new Map();
    for (const receipt of inbox.values()) {
        if (!receipt) continue;
        for (const key of receipt.parts) parts.set(key, null);
    }
    for (const row of rows) {
        if (row.role === "user" && row.inbox === false && inbox.get(row.id)) users.set(row.id, row);
        else if (!row.archiveKey && (row.role === "assistant" || row.role === "tool")) {
            const key = transcriptKey(row);
            if (parts.has(key)) parts.set(key, row);
        }
    }
    const groups = [], moved = new Set();
    for (const [id, receipt] of inbox) {
        if (!users.has(id)) continue;
        const group = [users.get(id)];
        for (const key of receipt.parts) {
            const row = parts.get(key);
            if (!row || moved.has(row)) continue;
            moved.add(row);
            const conflict = row.answer && row.answer.starter.id !== id;
            group.push(row.role === "assistant" && (row.turnUser !== id || conflict)
                ? copyRow(row, { turnUser: id }, conflict ? null : row.answer?.starter) : row);
        }
        groups.push(group);
    }
    const out = historyRows([]);
    let at = 0;
    function placeGroup() {
        for (const item of groups[at++]) {
            if (item.streaming && item.id === next.textCursor?.id) {
                const part = next.inheritedText?.get(item.id);
                if (part?.continuous && part.user !== item.turnUser) {
                    next.inheritedText = new Map(next.inheritedText);
                    next.inheritedText.set(item.id, Object.assign({}, part, textBoundary(out, out.length)));
                }
            }
            out.push(item);
        }
    }
    for (const row of rows) {
        if (moved.has(row)) continue;
        if (row === next.terminalRow && row.role === "note" && at < groups.length) {
            while (at < groups.length) placeGroup();
            next.terminalPrompt = groups[at - 1][0].id;
        }
        if (users.get(row.id) === row) {
            if (at < groups.length) placeGroup();
        } else out.push(row);
    }
    return out;
}

function resolveInbox(session, id, cancelled, metadataOnly, inbox) {
    if (!isRawID(id)) return session;
    const pending = session.pendingTurn;
    const at = session.messages.findIndex(m => m.role === "user"
        && (m.inbox && m.id === id || session.acknowledged?.get(m.id) === id));
    if (at < 0 && !pending?.queue?.includes(id) && pending?.prompt !== id) return session;
    const next = Object.assign({}, session);
    if (cancelled) {
        settlePrompt(next, id, "", true);
        if (metadataOnly && next.textCursor?.state === "live" && targetID(next.textCursor.id) === session.queuedAfter?.assistant)
            next.queuedAfter = session.queuedAfter;
        if (next.actionTurn?.id === id) delete next.actionTurn;
    } else {
        if (pending?.prompt !== id) retireQueued(next, key => key === id);
        const receipt = inbox?.get(id);
        if (receipt?.assistant && receipt.assistant === next.queuedAfter?.assistant)
            next.queuedAfter = Object.assign({}, next.queuedAfter, { user: id });
        else if (receipt && next.executing && next.textCursor?.state === "live" && receipt.parts.has(next.textCursor.id))
            next.queuedAfter = { assistant: targetID(next.textCursor.id), user: id };
        if (pending?.prompt && (pending.prompt === id || at >= 0)
                && (!receipt || receipt.order > (inbox.get(pending.delivered)?.order ?? -1)))
            next.pendingTurn = Object.assign({}, next.pendingTurn, { delivered: id });
    }
    if (at < 0) return next;
    const row = session.messages[at];
    if (metadataOnly) {
        next.acknowledged = new Map(session.acknowledged);
        next.acknowledged.set(cancelled ? row.id : id, cancelled ? null : id);
        if (inbox && !cancelled) {
            next.deferredInbox = new Map(session.deferredInbox);
            for (const [key, receipt] of inbox)
                if (receipt) next.deferredInbox.set(key, { parts: new Set(receipt.parts) });
        }
    } else {
        next.messages = session.messages.slice();
        if (cancelled) next.messages.splice(at, 1);
        else {
            const delivered = Object.assign({}, row, { id, inbox: false });
            const prior = pending ? pending.delivered : session.sentPrompt;
            if (!inbox && prior && next.messages.findIndex(m => m.role === "user" && m.id === prior) > at) {
                next.messages.splice(at, 1);
                let end = next.messages.length;
                while (end && next.messages[end - 1].inbox) --end;
                next.messages.splice(end, 0, delivered);
                if (pending?.prompt === prior) delete next.pendingTurn;
                if (!next.pendingTurn) next.sentPrompt = id;
                delete next.actionTurn;
            } else next.messages[at] = delivered;
            if (inbox) next.messages = placeInboxReplies(next, next.messages, inbox);
        }
        const source = textSource(session);
        if (source) Object.defineProperty(next.messages, textSourceKey(), { value: { source, messages: next.messages } });
    }
    return next;
}

function pauseTranscript(session, continuous, snapshot) {
    const rows = session.messages;
    const cursor = session.textCursor;
    const at = continuous && cursor?.state === "live" ? streamTailIndex(rows, cursor.id) : rows.length - 1;
    const tail = rows[at];
    let pausedText = session.pausedText;
    if (cursor && cursor.state !== "closed" && tail?.role === "assistant" && (!snapshot || snapshot[at] === tail)
            && (at === rows.length - 1
                ? tail.id === cursor.id || (tail.streaming && sameAssistant(tail, cursor.id))
                : tail.streaming && !tail.reused && tail.id === cursor.id)
            && !tail.archiveKey && (!session.pendingTurn || tail.streaming)
            && !session.inheritedText?.has(tail.id) && !session.staleRows?.has(tail) && typeof tail.text === "string") {
        pausedText = streamPart(rows, continuous, at);
    }
    if (continuous)
        return pausedText === session.pausedText ? session : Object.assign({}, session, { pausedText });
    if (!pausedText && !session.inheritedText && !session.skippedText && !session.pendingTurn?.continuing && (!cursor || cursor.state === "closed"))
        return session;
    const gap = Object.assign({}, session);
    endContinuation(gap);
    if (pausedText) gap.pausedText = Object.assign({}, pausedText, { continuous: false });
    if (cursor?.state !== "closed") delete gap.textCursor;
    delete gap.skippedText;
    delete gap.inheritedText;
    return gap;
}

function failedDraftUser(local, text) {
    return { id: local, role: "user", text, streaming: false, failedCreation: true };
}

function resumeTranscript(session, recovering = false) {
    const clean = invalidateTextGenerations(session);
    if (clean.rewound) return forgetTranscript(clean);
    if (!clean.sessionID && !clean.messages.length && clean.draftFailures) {
        const messages = [];
        for (const { local, text, reason } of clean.draftFailures) {
            messages.push(failedDraftUser(local, text));
            messages.push({ id: "error:" + local, role: "error", text: reason, streaming: false });
        }
        return Object.assign({}, clean, { messages });
    }
    if (!clean.messages.length) return clean;
    const next = Object.assign({}, clean);
    let rows = clean.acknowledged ? publishPrompts(clean.messages, clean.acknowledged) : clean.messages;
    if (clean.deferredInbox) rows = placeInboxReplies(next, rows, clean.deferredInbox);
    if (clean.interruptedInbox) rows = interruptedRows(rows);
    const pending = m => m.role === "assistant" && !m.archiveKey && clean.inheritedText?.has(m.id);
    const live = clean.pausedText?.continuous && clean.pausedText.streaming ? clean.pausedText.id : clean.pendingTurn?.continuing?.id;
    const owner = targetID(live);
    const cursor = clean.textCursor;
    const queued = cursor?.state === "live" && (clean.queuedAfter || cursor.inbox) ? cursor.id : "";
    const active = m => m.role === "assistant" && !m.archiveKey && (m.id === queued || m.id === live || (owner && targetID(m.id) === owner));
    const messages = !recovering && rows.some(m => m.streaming)
        ? rows.map(m => m.streaming && !active(m) && !pending(m) ? copyRow(m, { streaming: false }) : m)
        : rows;
    const staleRows = new Set(clean.inheritedText ? messages.filter(m => !pending(m)) : messages);
    Object.assign(next, { messages, staleRows });
    delete next.deferredInbox;
    delete next.interruptedInbox;
    if (recovering || !queued || !cursor.inbox || next.inheritedText?.has(queued)) return next;
    const at = messages.findIndex(m => m.role === "assistant" && !m.archiveKey && m.id === queued);
    const row = messages[at];
    if (!row?.streaming) return next;
    staleRows.delete(row);
    next.inheritedText = new Map(next.inheritedText);
    next.inheritedText.set(queued, streamPart(messages, true, at));
    if (next.pausedText?.id === queued) delete next.pausedText;
    return next;
}

function filterInherited(parts, removed, retired) {
    if (!parts) return parts;
    let next = parts;
    parts.forEach((part, id) => {
        const drop = removed(part);
        if (!drop && !(retired && retired(part))) return;
        if (next === parts) next = new Map(parts);
        if (drop) next.delete(id);
        else next.set(id, Object.assign({}, part, { continuous: false }));
    });
    return next.size ? next : null;
}

function filterCompactions(events, removed, retirePending) {
    if (!events) return events;
    const drop = entry => removed(entry) || (entry.prior && removed(entry.prior))
        || (entry.path && (removed(entry.path.start) || entry.path.keys.some(after => removed({ after }))));
    const notes = events.notes.some(drop) ? events.notes.filter(entry => !drop(entry)) : events.notes;
    const tail = events.tail && drop(events.tail) ? null : events.tail;
    let deferred;
    if (events.deferred && !retirePending) {
        const keep = [];
        for (let run = events.deferred; run; run = run.previous)
            if (!drop(run)) keep.push(run);
        while (keep.length) {
            const run = keep.pop();
            deferred = run.previous === deferred ? run : Object.assign({}, run, { previous: deferred });
        }
    }
    if (notes === events.notes && tail === events.tail && deferred === events.deferred) return events;
    return compactionQueue(notes, tail, deferred);
}

function discardSplit(next, id) {
    if (!next.inheritedText?.has(id)) return;
    next.inheritedText = new Map(next.inheritedText);
    next.inheritedText.delete(id);
    if (!next.inheritedText.size) delete next.inheritedText;
}

function textInput(session, next, id, snapshot, replace, saved) {
    if (replace) discardSplit(next, id);
    let messages = session.messages, at = -1, archived = false;
    let user = "", following;
    const priorAssistant = next.queuedAfter;
    let insert;
    for (let i = messages.length - 1; i >= 0; --i) {
        if (isTurnUser(messages[i])) {
            if (priorAssistant && insert === undefined && messages[i].id === priorAssistant.user) insert = following;
            following = i;
            if (!user) user = messages[i].id;
            continue;
        }
        if (messages[i].role === "assistant" && messages[i].id === id && !messages[i].archiveKey) {
            if (user && priorAssistant)
                return { messages, at: i, row: messages[i], owner: priorAssistant.user };
            const continuing = (session.refreshFailed && saved?.row === messages[i])
                || (messages[i].reused && !session.pendingTurn && !session.staleRows);
            if (user && messages[i].streaming && (next.pendingTurn?.continuing?.id === id || (!replace && continuing)))
                return { messages, at: i, row: messages[i] };
            if (user && (replace || session.pendingTurn || !messages[i].streaming || !appendGeneration(session, messages[i]))) {
                messages = messages.slice();
                revokeText(messages[i]);
                messages[i] = archivedPart(messages[i], messages[following].id);
                archived = true;
                break;
            }
            at = i;
            break;
        }
        if (priorAssistant && user && insert === undefined && !messages[i].archiveKey
                && serverMessageID(messages[i]) === priorAssistant.assistant) insert = i + 1;
    }
    if (at < 0 && insert !== undefined)
        return { messages, at, insert, user: priorAssistant.user, text: "", conflict: true };
    const stale = session.staleRows, row = messages[at], cursor = session.textCursor;
    const direct = !stale && cursor?.id === id && cursor.state !== "closed" && at === messages.length - 1;
    let part = session.pausedText;
    if (!replace && !session.inheritedText?.has(id) && row && snapshot?.[at] === row && typeof row.text === "string"
            && ((direct && !session.pendingTurn) || (row.streaming && (!stale || (!saved && !session.refreshFailed))))) {
        part = streamPart(snapshot, true, at);
    }
    const end = at < 0 ? messages.length : at;
    const seed = !replace && part?.id === id && (!stale || part.continuous)
        && matchesBoundary(part, textBoundary(messages, end), session.acknowledged) ? part : null;
    if (seed && (stale || snapshot)) {
        next.inheritedText = new Map(session.inheritedText);
        next.inheritedText.set(id, seed);
    }
    const prior = messages[at]?.answer;
    const conflict = prior?.run?.closed || (at >= 0 && session.actionTurn && !sameStarter(prior?.starter, session.actionTurn));
    const retired = session.pendingTurn && !row?.streaming && !seed && !session.inheritedText?.has(id);
    const retry = !replace && !user && session.refreshFailed && stale?.has(row) && saved?.row.text === row?.text;
    if (at >= 0 && ((stale?.has(row) && !retry && seed?.text !== row.text) || retired)) {
        messages = messages.slice();
        messages.splice(at, 1);
        at = -1;
    }
    return { messages, at, row: retired ? null : row, text: seed ? seed.text : "", conflict, archived,
        user: at < 0 ? user || textBoundary(messages, messages.length).user : "" };
}

function textPartID(data) {
    const assistant = data.assistantMessageID, ordinal = data.ordinal;
    if (typeof assistant !== "string" || !assistant || !Number.isSafeInteger(ordinal) || ordinal < 0)
        return "";
    return assistant + ":" + ordinal;
}

function consumeDelta(next, id, saved, delta, snapshot) {
    const prior = next.inheritedText?.get(id);
    if (saved?.confirmed && prior?.start === undefined && (prior || snapshot)) {
        next.inheritedText = new Map(next.inheritedText);
        next.inheritedText.set(id, Object.assign({}, prior, {
            id, text: saved.row.text, start: saved.position
        }));
    } else if (!saved && prior) {
        const runs = prior.runs ? prior.runs.slice() : [];
        const start = prior.position ?? prior.text.length;
        const last = runs[runs.length - 1];
        const offset = last ? last.offset + last.length : Math.min(start, prior.text.length);
        appendRun(runs, start, delta.length, offset);
        next.inheritedText = new Map(next.inheritedText);
        next.inheritedText.set(id, Object.assign({}, prior, { runs, position: start + delta.length }));
    }
    if (!saved) return delta;
    const { position, row } = saved;
    const mapped = saved.continuous || saved.retryBody !== undefined;
    const ahead = mapped ? row.text.length - position : 0;
    const covered = ahead <= 0 ? 0 : row.text.startsWith(delta, position) ? delta.length
        : deliveryMatch(row.text, position, delta, 0, Math.min(ahead, delta.length));
    appendRun(saved.runs, position, covered);
    saved.position = position + covered;
    if (covered === delta.length) return "";
    const start = ahead > covered ? row.text.length : saved.position;
    const gap = start > saved.position ? { at: saved.position, text: row.text.slice(saved.position) } : undefined;
    appendRun(saved.runs, start, delta.length - covered, mapped ? start : row.text.length, gap);
    saved.position = start + delta.length - covered;
    return delta.slice(covered);
}

function sliceRuns(runs, start, end = Infinity) {
    const slice = [];
    for (const run of runs || []) {
        const skip = Math.max(0, start - run.start);
        const limit = Math.min(run.length, end - run.start);
        if (skip < limit)
            appendRun(slice, run.start + skip, limit - skip, run.offset + skip, skip ? undefined : run.gap);
    }
    return slice;
}

function delivery(part, split) {
    if (!part.confirmed) return part;
    return Object.assign({}, part, {
        confirmed: false,
        text: split?.text ?? part.row.text,
        runs: split?.start === undefined ? [] : sliceRuns(part.runs, split.start)
    });
}

function appendStream(row, delta, position) {
    const count = position < row.text.length
        ? deliveryMatch(row.text, position, delta, 0, Math.min(delta.length, row.text.length - position)) : 0;
    if (count < delta.length && position + count < row.text.length) {
        row.text = ipcCut(row.text, position) + delta;
        return false;
    }
    if (count === delta.length && position + count < row.text.length) row.streamPosition = position + count;
    row.text += count ? delta.slice(count) : delta;
    return true;
}

function textPart(session, input, type, part, step, next) {
    const { id, delta, finalText, saved } = part;
    const source = textSource(session) || { key: session.key, sessionID: session.sessionID, revision: {} };
    step.source = source;
    return withMessage(input.messages, input.at, function () {
        const row = { id: id, role: "assistant", text: saved?.row.text ?? input.text, streaming: true, model: session.model };
        const user = saved?.acknowledged || saved?.user || input.user;
        if (user) row.turnUser = user;
        if (input.archived || input.row?.reused || part.reused) row.reused = true;
        return row;
    }, function (m, previous) {
        let generation = previous && previous.streaming && appendGeneration(session, previous);
        const receipt = part.receipt || (!saved && generation && type === "session.text.delta" && textProof(previous).receipt);
        const position = session.inheritedText?.get(id)?.position ?? m.streamPosition;
        if (position !== undefined) delete m.streamPosition;
        let replay;
        if (type === "session.text.started") {
            const owner = input.owner || session.sentPrompt;
            replay = owner && previous?.answer?.starter?.id === owner && !input.conflict;
            if (replay) {
                m.turnUser = owner;
                m.streamPosition = 0;
            } else m.text = "";
            generation = newTextGeneration();
        } else if (type === "session.text.delta") {
            if (typeof m.text === "string") {
                if (!saved && position !== undefined) {
                    if (!appendStream(m, delta, position)) generation = null;
                } else m.text += delta;
                generation = generation || newTextGeneration();
            } else {
                m.text = delta;
                generation = null;
            }
        } else {
            if (finalText !== undefined && finalText !== m.text) generation = null;
            if (typeof finalText === "string") m.text = finalText;
        }
        m.streaming = type !== "session.text.ended";
        if (!m.streaming) Object.defineProperty(m, "completedStep", { value: true });
        const fresh = type === "session.text.started" || !previous;
        if (!input.conflict && !replay)
            bindAnswer(m, fresh ? session.actionTurn : previous.answer?.starter);
        revokeText(previous, step);
        if (generation && m.role === "assistant" && !m.tool
                && Number.isSafeInteger(session.key) && session.key > 0) {
            const proof = { source, row: m, generation };
            if (receipt) {
                proof.receipt = receipt;
                source.hasReceipts = true;
            }
            Object.defineProperty(m, textSourceKey(), { value: proof });
            Object.freeze(m);
        }
        if (saved && type === "session.text.delta") saved.row = m;
        return m;
    }, input.insert ?? (input.at < 0 ? assistantInsert(input.messages, id) : undefined));
}

function withTool(messages, data, make, change, priorAssistant) {
    const parent = data.assistantMessageID;
    let at = -1, insert, afterOwner = false;
    for (let i = 0; i < messages.length; ++i) {
        const m = messages[i];
        if (priorAssistant && m.role === "user") {
            if (afterOwner && insert === undefined) insert = i;
            afterOwner = m.id === priorAssistant.user;
        }
        if (priorAssistant && !m.archiveKey && serverMessageID(m) === parent) insert = i + 1;
        if (m.role !== "tool" || m.id !== data.id) continue;
        if (parent && m.messageID === parent) {
            at = i;
            break;
        }
        if (parent && m.messageID) continue;
        if (at >= 0) return messages;
        at = i;
    }
    return withMessage(messages, at, make, function (m) {
        if (parent) m.messageID = parent;
        return change(m);
    }, insert ?? (at < 0 && parent ? assistantInsert(messages, parent) : undefined));
}

function toolFinished(messages, data, state) {
    return withTool(messages, data, null, function (m) {
        m.tool = Object.assign({ name: m.text, summary: m.text }, m.tool, { state: state });
        if (m.tool.name === "subagent" && isSessionID(data.metadata?.sessionID))
            m.tool.childID = data.metadata.sessionID;
        if (m.messageID) Object.defineProperty(m, "completedStep", { value: true });
        return m;
    });
}

function firstLine(text) {
    const lines = text.slice(0, 4096).split(/[\n\r\u000b\u000c\u0085\u2028\u2029]/);
    for (let i = 0; i < lines.length; ++i)
        if (lines[i].trim()) return lines[i].replace(/\s+/g, " ").trim();
    return "";
}

function cutText(text, max) {
    let count = 0, keep = 0, i = 0;
    while (i < text.length) {
        const c = text.charCodeAt(i), next = i + 1 < text.length ? text.charCodeAt(i + 1) : 0;
        i += c >= 0xd800 && c <= 0xdbff && next >= 0xdc00 && next <= 0xdfff ? 2 : 1;
        if (++count === max - 1) keep = i;
        if (count > max) return text.slice(0, keep) + "\u2026";
    }
    return text;
}

function toolSummary(name, input) {
    const tool = typeof name === "string" ? firstLine(name) : "";
    let arg = "";
    if (isObject(input)) {
        const keys = tool === "skill" ? ["id", "name"] : tool === "subagent" ? ["description"] : ["filePath", "command", "pattern", "query", "url", "path"];
        keys.some(function (key) {
            if (typeof input[key] !== "string") return false;
            arg = firstLine(input[key]);
            if (key === "filePath" || key === "path") {
                let end = arg.length;
                while (end > 0 && arg.charAt(end - 1) === "/") end--;
                arg = arg.slice(arg.lastIndexOf("/", end - 1) + 1, end);
            }
            return arg !== "";
        });
    }
    const text = cutText(tool && arg ? tool + " \u00b7 " + arg : tool || arg, 60);
    return arg && (tool === "shell" || tool === "subagent") ? tool + " started: " + text.slice(tool.length + 3) : text;
}

function reportRow(id, item) {
    const meta = isObject(item) ? item.metadata : null;
    if (!isRawID(id) || !isObject(meta) || meta.source !== "subagent" || !isSessionID(meta.childID)) return null;
    const outcome = { completed: "completed", error: "failed", failed: "failed", cancelled: "cancelled" }[meta.state];
    if (!outcome) return null;
    const about = typeof item.description === "string" ? firstLine(item.description) : "";
    const cut = cutText("subagent " + outcome + (about ? " \u00b7 " + about : ""), 60);
    const word = outcome === "completed" ? "closed" : outcome;
    const text = "subagent " + word + (about ? ": " + cut.slice(outcome.length + 12) : "");
    return { id, role: "report", text, streaming: false,
        tool: { childID: meta.childID, name: "subagent", state: outcome === "completed" ? "done" : "failed", summary: text } };
}

function deliverReport(session, id, drop) {
    const row = session.reports?.get(id);
    if (!row) return session;
    const next = Object.assign({}, session, { reports: new Map(session.reports) });
    next.reports.delete(id);
    if (!next.reports.size) delete next.reports;
    const key = transcriptKey(row);
    if (drop || session.messages.some(m => transcriptKey(m) === key)) return next;
    let end = session.messages.length;
    while (end && session.messages[end - 1].inbox) --end;
    next.messages = session.messages.slice(0, end).concat([row], session.messages.slice(end));
    const source = textSource(session);
    if (source) Object.defineProperty(next.messages, textSourceKey(), { value: { source, messages: next.messages } });
    return next;
}

function compactionQueue(notes, tail, deferred) {
    if (deferred) return { notes, tail, deferred };
    if (notes.length || tail) return { notes, tail };
}

function saveCompactions(next, notes, tail, deferred) {
    const queue = compactionQueue(notes, tail, deferred);
    if (queue) next.compaction = queue;
    else delete next.compaction;
}

function completionAnchor(next, notes) {
    const last = next.messages[stepEnd(next.messages, next.messages.length) - 1];
    if (next.pendingTurn && (!notes.length || notes[notes.length - 1].local !== last?.id))
        return next.pendingTurn.observed || next.pendingTurn.prompt || "";
    return last ? transcriptKey(last) : "";
}

function completionEdge(next, after) {
    const rows = next.messages.slice(0, stepEnd(next.messages, next.messages.length)), last = rows[rows.length - 1];
    if ((last?.role === "assistant" && !last.archiveKey || last?.role === "tool")
            && (next.pendingTurn ? next.pendingTurn.observed === transcriptKey(last) : !next.staleRows?.has(last))) {
        const prior = textBoundary(rows, rows.length - 1);
        const entry = { user: prior.user, after, hidden: 0, prior };
        let start = rows.length - 1;
        while (start && rows[start - 1].completedStep && !next.staleRows?.has(rows[start - 1])) --start;
        if (start < rows.length - 1)
            entry.path = { start: textBoundary(rows, start), keys: rows.slice(start).map(transcriptKey) };
        return entry;
    }
    if (next.pendingTurn) {
        const { prompt, previous, observed } = next.pendingTurn;
        return { user: prompt || previous || "", after, hidden: 0, scoped: !!observed && observed === after };
    }
    return { user: textBoundary(rows, rows.length).user, after, hidden: 0 };
}

function recordCompaction(next, type, now, metadataOnly) {
    delete next.actionTurn;
    let notes = next.compaction?.notes || [], tail = next.compaction?.tail;
    const started = type === "session.compaction.started";
    const after = tail?.started && !started ? tail.after : completionAnchor(next, notes);
    if (tail && (started || !tail.started) && (tail.id || tail.after !== after)) tail = null;
    if (type === "session.compaction.ended" && tail?.id) {
        tail = Object.assign({}, tail, { started: false });
    } else if (started || type === "session.compaction.ended") {
        const edge = tail || completionEdge(next, after);
        if (started) {
            tail = Object.assign({}, edge, { started: true });
        } else if (metadataOnly) {
            tail = Object.assign({}, edge, { hidden: edge.hidden + 1 });
            delete tail.started;
        } else {
            next.messages = appended(next.messages, "note", "compacted", now);
            const local = next.messages[next.messages.length - 1].id;
            if (edge.after || next.pendingTurn) {
                const note = Object.assign({}, edge, { local });
                delete note.started;
                notes = notes.concat([note]);
            }
            tail = null;
        }
    } else {
        tail = tail?.hidden ? Object.assign({}, tail) : null;
        if (tail) delete tail.started;
    }
    saveCompactions(next, notes, tail, next.compaction?.deferred);
}

function reduce(session, event, now, metadataOnly, snapshot, parts) {
    return reduceEvent(session, event, now, metadataOnly, snapshot, parts) || rejectedText(session, metadataOnly);
}

function rejectedText(session, metadataOnly) {
    if (!metadataOnly || (!session.pausedText && !session.inheritedText && !session.skippedText && !session.pendingTurn?.continuing)) return session;
    const interrupted = Object.assign({}, session);
    closeText(interrupted);
    endContinuation(interrupted);
    delete interrupted.inheritedText;
    return interrupted;
}

function failedCompaction(id, data, delivery, startID) {
    const unavailable = data.error?.type === "compaction.unavailable";
    const row = { id, role: unavailable ? "note" : "error", text: unavailable ? "nothing to compact yet" : errorText(data), streaming: false };
    if (data.reason === "auto" && data.error && !unavailable)
        row.autoFailure = { id: isRawID(id) ? id : startID, delivery, type: data.error.type, text: row.text };
    return row;
}

function autoStartID(event) {
    if (isRawID(event.data.inputID)) return event.data.inputID;
    if (typeof event.id === "string" && event.id.startsWith("evt_")) return "msg_" + event.id.slice(4);
}

function hasAutoFailure(rows, attempt) {
    return rows.some(row => {
        if (row.autoFailure === attempt) return true;
        if (!row.autoFailure || !isRawID(row.id)) return false;
        if (attempt.id) return row.id === attempt.id;
        return attempt.delivery && row.autoFailure.delivery === attempt.delivery
            && row.autoFailure.type === attempt.type && row.text === attempt.text;
    });
}

function withAutoFailure(rows, attempt, now) {
    if (hasAutoFailure(rows, attempt)) return rows;
    const result = appended(rows, "error", attempt.text, now);
    result[result.length - 1].autoFailure = attempt;
    return result;
}

function settlesAutoFailure(attempt, event) {
    return !!attempt && event.type === "session.execution.failed"
        && attempt.type === event.data.error?.type && attempt.text === errorText(event.data);
}

function interruptedRows(rows, tentative) {
    if (!rows.some(row => row.inbox)) return rows;
    if (tentative && rows.some(row => row.inbox && row.id !== tentative)) tentative = "";
    const waiting = [], finished = [];
    for (const row of rows) {
        const group = row.inbox && row.id !== tentative ? waiting : finished;
        group.push(row.inbox && !row.queuedAtStop ? Object.assign({}, row, { queuedAtStop: true }) : row);
    }
    return historyRows(finished.concat(waiting));
}

function retainTerminal(next, previous, missing, event) {
    const rows = next.messages;
    let at = settlesAutoFailure(previous.autoAttempt, event)
        ? rows.findIndex(row => row.autoFailure === previous.autoAttempt) : rows.length - 1;
    if (next.status === "error")
        while (rows[at]?.inbox) --at;
    const terminal = rows[at];
    if (next.status === "error" && (terminal?.role !== "error" || isRawID(terminal.id))) return;
    const turn = previous.pendingTurn;
    let prompt = turn?.prompt;
    if (prompt && at < rows.length - 1 && rows.some((row, i) => i > at && isTurnUser(row) && row.id === prompt))
        prompt = "";
    next.terminalRow = terminal;
    if (next.terminalRow.role === "note") {
        const tentative = !previous.executing && !turn?.started && !turn?.delivered && !missing ? prompt : "";
        next.messages = interruptedRows(rows, tentative);
        if (next.messages !== rows) {
            next.terminalPrompt = textBoundary(next.messages, next.messages.indexOf(next.terminalRow)).user;
            return;
        }
    }
    const user = textBoundary(rows, at).user;
    next.terminalPrompt = prompt || user;
    if (prompt && prompt !== user && prompt !== next.acknowledged?.get(user))
        next.messages = rows.filter(row => row !== terminal);
}

function retireTerminal(session, metadataOnly) {
    const next = Object.assign({}, session);
    if (!metadataOnly) next.messages = session.messages.filter(m => m !== session.terminalRow);
    delete next.terminalRow;
    delete next.terminalPrompt;
    delete next.terminalIdleID;
    return next;
}

function resolveTerminal(next, id, uncertain, viewed) {
    if (isServerID(id)) {
        next.terminalPrompt = id;
        return viewed ? placeTerminal(next) : next;
    }
    if (!uncertain) return retireTerminal(next, !viewed);
    if (viewed) next.messages = next.messages.filter(m => m !== next.terminalRow);
    return next;
}

function placeTerminal(next, deliveries) {
    const rows = next.messages;
    let end = rows.length;
    if (next.earlier)
        while (end && rows[end - 1].inbox) --end;
    const ownedError = next.terminalPrompt && next.terminalRow?.role === "error";
    while (end && rows[end - 1].inbox && rows[end - 1].id !== next.terminalPrompt
            && (ownedError || rows[end - 1].queuedAtStop)) --end;
    const user = textBoundary(rows, end).user;
    if (deliveries?.has(user))
        next.terminalPrompt = user;
    const prompt = next.terminalPrompt;
    if (!prompt) {
        if (rows.some((m, i) => i < end && isTurnUser(m) && m.id !== user))
            return retireTerminal(next, !rows.includes(next.terminalRow));
        next.terminalPrompt = user;
    } else if (user !== prompt) {
        const at = next.confirmed?.indexOf(userKey(prompt)) ?? -1;
        if (at >= 0 && next.confirmed.indexOf(userKey(user)) > at)
            return retireTerminal(next, !rows.includes(next.terminalRow));
        return next;
    }
    if (!rows.includes(next.terminalRow))
        next.messages = historyRows(rows.slice(0, end).concat(next.terminalRow, rows.slice(end)));
    return next;
}

function closeSuperseded(rows, owner, partID, ordinal, kept) {
    const first = rows.findIndex(m => !m.archiveKey && serverMessageID(m) === owner);
    const superseded = (m, i) => m.streaming && m.role === "assistant" && !m.archiveKey && m.id !== partID && !kept.includes(m.id)
        && (serverMessageID(m) === owner ? !partID || Number(m.id.slice(owner.length + 1)) < ordinal : first < 0 || i < first);
    if (!rows.some(superseded)) return rows;
    return rows.map((m, i) => {
        if (!superseded(m, i)) return m;
        revokeText(m);
        return Object.defineProperties(copyRow(m, { streaming: false }), { completedStep: { value: true }, closedFrom: { value: m } });
    });
}

function repeatedCompletion(session, event) {
    return isObject(event) && event.type === "session.compaction.ended" && typeof event.id === "string" && !!event.id
        && !!session.sessionID && eventSessionID(event) === session.sessionID && !!session.completions?.has(event.id);
}

function shellRow(id, shellID, shell, output) {
    if (typeof shellID !== "string" || !shellID || typeof shell.command !== "string"
            || !["running", "exited", "timeout", "killed"].includes(shell.status)) return null;
    const running = shell.status === "running";
    const status = shell.status === "exited" && Number.isFinite(shell.exit) ? "exit " + shell.exit : shell.status;
    const hasOutput = !running && typeof output?.output === "string";
    const body = hasOutput ? output.output || "(no output)" : "(output unavailable)";
    const text = "$ " + shell.command + "\n[" + status + (output?.truncated ? ", truncated" : "") + "]" + (running ? "" : "\n" + body);
    return { id, shellID, role: "shell", text, running, hasOutput, streaming: false };
}

function shellCut(session, cut, recovery) {
    const removedShells = cut?.removedShells ?? session.removedShells;
    const pending = new Map(session.pendingShellCuts);
    if (recovery?.changes && recovery.key === session.key) {
        for (const event of recovery.changes.values())
            if (event.type.startsWith("session.shell.") && event.data.shell?.id && !pending.has(event.data.shell.id))
                pending.set(event.data.shell.id, null);
    }
    if (!cut?.repair.placed) {
        const kept = new Set(cut?.messages);
        for (const row of session.messages)
            if (row.role === "shell" && !removedShells?.has(row.shellID) && !kept.has(row))
                pending.set(row.shellID, row);
    }
    return { removedShells, pendingShellCuts: pending.size ? pending : undefined };
}

function mergeShell(current, saved) {
    const newer = !saved.hasOutput && (current.hasOutput || (saved.running && !current.running));
    return newer ? Object.assign({}, current, { id: saved.id }) : saved;
}

function resolveShellCut(session, page) {
    if (!session.pendingShellCuts || !page) return session;
    const pending = new Map(session.pendingShellCuts);
    page.messages.forEach((row, i) => {
        if (row.role !== "shell") return;
        const held = pending.get(row.shellID);
        if (held) page.messages[i] = mergeShell(held, row);
        pending.delete(row.shellID);
    });
    const next = Object.assign({}, session);
    if (pending.size && !page.evidence?.complete) {
        next.pendingShellCuts = pending;
        return next;
    }
    delete next.pendingShellCuts;
    if (pending.size) {
        next.removedShells = new Set(session.removedShells);
        for (const id of pending.keys()) next.removedShells.add(id);
        if (session.messages.some(row => pending.has(row.shellID)))
            next.messages = session.messages.filter(row => !pending.has(row.shellID));
    }
    return next;
}

function shellEvent(session, event) {
    const { shell, output } = event.data;
    if (!isObject(shell)) return session;
    const at = session.messages.findIndex(m => m.role === "shell" && m.shellID === shell.id);
    const prior = session.messages[at];
    if (!prior && session.removedShells?.has(shell.id)) return session;
    const start = event.type === "session.shell.started";
    const id = start && typeof event.id === "string" ? event.id.replace(/^evt_/, "msg_") : prior?.id || "";
    if (prior && (prior.hasOutput || start)) {
        if (start && !prior.id && isRawID(id)) {
            const messages = session.messages.slice();
            messages[at] = Object.assign({}, prior, { id });
            return Object.assign({}, session, { messages });
        }
        return session;
    }
    const row = shellRow(id, shell.id, shell, output);
    if (!row) return session;
    if (!prior && session.pendingShellCuts?.has(shell.id)) {
        const held = session.pendingShellCuts.get(shell.id);
        if (start || (held?.hasOutput && !row.hasOutput)) return session;
        return Object.assign({}, session, { pendingShellCuts: new Map(session.pendingShellCuts).set(shell.id, row) });
    }
    const messages = session.messages.slice();
    if (at < 0) {
        let end = messages.length;
        while (end && messages[end - 1].inbox) --end;
        messages.splice(end, 0, row);
    } else messages[at] = row;
    return Object.assign({}, session, { messages });
}

function reduceEvent(session, event, now, metadataOnly, snapshot, parts, inboxPart) {
    if (!isObject(event) || !session.sessionID || eventSessionID(event) !== session.sessionID) return session;
    const data = event.data;
    if (event.type === "session.shell.started" || event.type === "session.shell.ended")
        return metadataOnly ? session : shellEvent(session, event);
    if (event.type === "session.inbox.enqueued") {
        const row = isObject(data.item) && data.item.type === "synthetic" ? reportRow(data.inboxID, data.item.payload) : null;
        if (!row) return session;
        const reports = new Map(session.reports);
        reports.set(row.id, row);
        return Object.assign({}, session, { reports });
    }
    if (event.type === "session.inbox.cancelled" || event.type === "session.inbox.delivered") {
        const cancelled = event.type === "session.inbox.cancelled";
        const result = deliverReport(resolveInbox(session, data.inboxID, cancelled, metadataOnly), data.inboxID, cancelled || metadataOnly);
        return cancelled || !isRawID(data.inboxID) ? result : Object.assign({}, result, { lastDeliveryID: data.inboxID });
    }
    if (event.type === "form.created" && !isObject(data.form)) return session;
    if (repeatedCompletion(session, event)) return session;
    const completion = event.type === "session.compaction.ended" && typeof event.id === "string" ? event.id : "";
    const origin = data.originSessionID || session.sessionID;
    const liveText = event.type === "session.text.delta" || event.type === "session.text.started";
    let step, partID, delta;
    if (liveText || event.type === "session.text.ended") {
        partID = textPartID(data);
        delta = partID && event.type === "session.text.delta" ? data.delta : "";
        if (!partID || typeof delta !== "string") return null;
    }
    let saved = partID && parts?.get(partID);
    const prompt = session.pendingTurn?.prompt || session.sentPrompt;
    const finalText = event.type === "session.text.ended" ? data.text : undefined;
    const replace = event.type === "session.text.started" || typeof finalText === "string";
    if (saved?.hiddenTurn && prompt && prompt !== (saved.acknowledged || saved.user)
            && (replace || (liveText && (!saved.row.streaming || session.pendingTurn?.started)))) {
        parts.delete(partID);
        saved = null;
    }
    if (saved?.hiddenTurn) {
        const text = replace ? (liveText ? "" : finalText) : saved.row.text + delta;
        saved.row = Object.assign({}, saved.row, { text, streaming: liveText });
        if (replace) saved.hiddenTurn = {};
    } else if (saved && (metadataOnly || event.type !== "session.text.delta")) parts.delete(partID);
    const samePart = liveText && session.textCursor?.state === "live" && session.textCursor.id === partID;
    if (metadataOnly) {
        retireTextGenerations(session);
        if (event.type === "session.text.delta" && session.status === "responding" && session.unseen && saved?.position === undefined
                && !session.pausedText && !session.pendingTurn?.continuing && ((!session.inheritedText && !session.skippedText)
                    || (samePart && !session.inheritedText?.has(partID)))) {
            return session;
        }
    }
    const execution = isTurnEnd(event.type) || event.type === "session.execution.started";
    const activity = !!partID || /^session\.(text|tool)\./.test(event.type)
        || event.type === "session.reasoning.started" || event.type === "session.step.failed"
        || (data.reason === "auto" && /^session\.compaction\./.test(event.type));
    if (session.terminalRow && (execution || activity))
        session = retireTerminal(session, metadataOnly);
    const next = Object.assign({}, session);
    if (next.queuedAfter && !next.queuedAfter.assistant && session.executing && activity && data.assistantMessageID) {
        const first = session.messages.findIndex(m => m.inbox);
        if (first > 0)
            next.queuedAfter = { assistant: data.assistantMessageID, user: textBoundary(session.messages,first).user };
    }
    if (next.queuedAfter && (execution || (!session.executing && !next.pendingTurn?.continuing)
            || (activity && data.assistantMessageID && data.assistantMessageID !== next.queuedAfter.assistant)
            || (event.type === "session.text.started" && partID === next.queuedAfter.live)))
        delete next.queuedAfter;
    const delivered = next.pendingTurn?.delivered;
    if (!next.queuedAfter && delivered && delivered !== next.pendingTurn.prompt && activity && data.assistantMessageID && session.executing)
        next.queuedAfter = { assistant: data.assistantMessageID, user: delivered };
    if (execution) {
        next.executing = event.type === "session.execution.started";
        if (!next.executing || session.pendingTurn?.started || (session.executing && !awaitingPromptStart(session)))
            delete next.actionTurn;
        if (!next.executing || session.executing)
            delete next.sentPrompt;
        delete next.provisional;
        delete next.compaction;
        delete next.autoAttempt;
        delete next.lastDeliveryID;
        closeText(next);
        delete next.inheritedText;
        if (!next.executing) delete next.pendingTurn;
        else if (!next.sentPrompt && !next.pendingTurn && (metadataOnly || session.executing || (session.textCursor && session.textCursor.state !== "history"))) {
            const rows = session.confirmed?.rows || [];
            next.pendingTurn = { previous: textBoundary(rows, rows.length).user };
        } else if (next.pendingTurn?.observed || next.pendingTurn?.continuing || next.pendingTurn?.prompt) {
            next.pendingTurn = Object.assign({}, next.pendingTurn);
            if (next.pendingTurn.prompt) next.pendingTurn.started = true;
            delete next.pendingTurn.observed;
            delete next.pendingTurn.continuing;
        }
        if (next.executing && !metadataOnly && (session.inheritedText || session.textCursor?.state === "live")) {
            Object.assign(next, resumeTranscript(next));
            step = {};
        }
    } else if (!next.executing && !next.provisional && activity)
        next.provisional = true;

    switch (event.type) {
    case "session.execution.started":
        next.status = "thinking";
        next.doneAt = 0;
        break;
    case "session.reasoning.started":
        next.status = "thinking";
        break;
    case "session.text.started":
    case "session.text.delta":
    case "session.text.ended":
        if (metadataOnly || event.type === "session.text.started" || partID !== next.pendingTurn?.continuing?.id)
            endContinuation(next);
        if (liveText) {
            delete next.pausedText;
            next.status = "responding";
            if (inboxPart) {
                next.textCursor = { id: partID, state: "live", inbox: inboxPart.user };
                if (inboxPart.parts.size > 1) next.textCursor.inboxParts = inboxPart.parts;
            } else if (!samePart || replace) next.textCursor = { id: partID, state: "live" };
            if (metadataOnly) next.skippedText = true;
            else delete next.skippedText;
        } else {
            closeText(next, partID);
        }
        if (metadataOnly) {
            discardSplit(next, partID);
            next.unseen = true;
        } else if (!saved?.hiddenTurn) {
            const input = textInput(session, next, partID, snapshot, replace, saved);
            let receipt;
            if (event.type === "session.text.delta") {
                delta = consumeDelta(next, partID, saved, delta, snapshot);
                if (saved && !delta && input.row?.text === saved.row.text) break;
                if (delta && saved?.confirmed && !saved.omitted && !next.inheritedText?.has(partID)) {
                    if (saved.continuous && (!input.row || input.row.text === saved.row.text))
                        receipt = { user: saved.acknowledged || saved.user, runs: saved.runs };
                    parts.delete(partID);
                }
            } else if (saved && !replace) {
                const part = delivery(saved, next.inheritedText?.get(partID));
                next.inheritedText = new Map(next.inheritedText);
                next.inheritedText.set(partID, Object.assign({}, part, { row: undefined, text: saved.row.text, streaming: false }));
            }
            const newPrompt = input.user && (input.archived || input.user === prompt);
            const reused = replace && saved && input.user && input.user !== (saved.acknowledged || saved.user);
            step = {};
            next.messages = textPart(session, input, event.type, { id: partID, delta, finalText, reused,
                saved: replace && newPrompt ? null : saved, receipt }, step, next);
        }
        if (!liveText) endContinuation(next);
        break;
    case "session.tool.input.started":
        next.status = "tool";
        if (metadataOnly) next.unseen = true;
        else next.messages = withTool(session.messages, data, function () {
            return { id: data.id, role: "tool", text: data.name || "", streaming: false, messageID: "" };
        }, function (m) {
            m.tool = { name: data.name || m.text, state: "running", summary: toolSummary(data.name || m.text, null) };
            return m;
        }, next.queuedAfter);
        break;
    case "session.tool.called":
        if (!isObject(data.input)) break;
        if (metadataOnly) next.unseen = true;
        else next.messages = withTool(session.messages, data, null, function (m) {
            const name = m.tool ? m.tool.name : m.text;
            m.tool = Object.assign({ name: name, state: "running" }, m.tool, { summary: toolSummary(name, data.input) });
            return m;
        });
        break;
    case "session.tool.success":
    case "session.tool.failed":
        next.status = "thinking";
        if (metadataOnly) next.unseen = true;
        else next.messages = toolFinished(session.messages, data, event.type === "session.tool.success" ? "done" : "failed");
        break;
    case "session.execution.succeeded":
        next.status = "idle";
        next.doneAt = now;
        if (metadataOnly) next.unseen = true;
        else next.messages = settled(session.messages, "done");
        break;
    case "session.execution.interrupted":
        next.status = "idle";
        next.doneAt = 0;
        if (metadataOnly) {
            next.unseen = true;
            if (session.messages.length) next.interruptedInbox = true;
        } else next.messages = appended(settled(session.messages, "failed"), "note", "stopped", now);
        break;
    case "session.execution.failed":
    case "session.step.failed":
        if (event.type === "session.step.failed" && isObject(data.error) && data.error.type === "aborted") break;
        next.status = "error";
        next.doneAt = 0;
        if (metadataOnly) next.unseen = true;
        else if (settlesAutoFailure(session.autoAttempt, event))
            next.messages = withAutoFailure(settled(session.messages, "failed"), session.autoAttempt, now);
        else {
            const rows = settled(session.messages, "failed");
            let end = rows.length;
            while (end && rows[end - 1].inbox) --end;
            const last = rows[end - 1], text = errorText(data);
            if (end < rows.length && event.type === "session.step.failed")
                next.messages = appendedError(rows.slice(0, end), text, now).concat(rows.slice(end));
            else if (end < rows.length && last?.role === "error" && last.text === text && !last.autoFailure)
                next.messages = rows;
            else next.messages = appendedError(rows, text, now);
        }
        break;
    case "session.compaction.started":
        if (data.reason === "auto") next.autoAttempt = { id: autoStartID(event) };
        else delete next.autoAttempt;
        recordCompaction(next, event.type, now, metadataOnly);
        next.status = "compacting";
        next.doneAt = 0;
        break;
    case "session.compaction.ended":
        delete next.autoAttempt;
        next.status = "idle";
        if (metadataOnly) next.unseen = true;
        if (completion) {
            next.completions = new Set(session.completions).add(completion);
            if (next.completions.size > COMPLETIONS_KEPT) next.completions.delete(next.completions.values().next().value);
        }
        recordCompaction(next, event.type, now, metadataOnly);
        break;
    case "session.compaction.failed": {
        recordCompaction(next, event.type, now, metadataOnly);
        const failure = failedCompaction(data.inputID, data, session.lastDeliveryID, session.autoAttempt?.id);
        if (failure.autoFailure) next.autoAttempt = failure.autoFailure;
        else delete next.autoAttempt;
        next.status = failure.role === "note" ? "idle" : "error";
        if (metadataOnly) next.unseen = true;
        else if (isRawID(failure.id)) {
            if (!session.messages.some(row => row.role === failure.role && row.id === failure.id))
                next.messages = session.messages.concat(failure);
        } else if (failure.autoFailure) next.messages = withAutoFailure(session.messages, failure.autoFailure, now);
        else if (failure.role === "note") next.messages = appended(session.messages, "note", failure.text, now);
        else next.messages = appendedError(session.messages, failure.text, now);
        break;
    }
    case "session.usage.updated":
        if (typeof data.cost === "number") next.cost = data.cost;
        break;
    case "session.model.selected": {
        const formatted = formatModelRef(data.model);
        if (!formatted || formatted === session.model) break;
        next.model = formatted;
        if (metadataOnly) next.unseen = true;
        else if (session.messages.length) next.messages = appended(session.messages, "note", "model: " + formatted, now);
        break;
    }
    case "session.renamed":
        next.title = typeof data.title === "string" ? data.title : "";
        break;
    case "permission.asked": {
        const asks = askedInto(asksOf(session), permissionOf(data, origin, session.key));
        next.asks = asks;
        next.permission = asks.length ? asks[0] : null;
        break;
    }
    case "permission.replied": {
        const queue = asksOf(session);
        const first = queue.find(function (r) { return r.sessionID === origin; });
        const gone = data.requestID === undefined ? (first ? first.id : "") : data.requestID;
        const asks = queue.filter(function (r) { return r.sessionID !== origin || r.id !== gone; });
        if (asks.length === queue.length) break;
        next.asks = asks;
        next.permission = asks.length ? asks[0] : null;
        break;
    }
    case "session.revert.staged":
        next.revert = revertOf(data);
        break;
    case "session.revert.committed":
        if (session.revert && session.revert.messageID !== data.to) break;
        if (!metadataOnly) retireTextGenerations(session);
        next.revert = null;
        break;
    case "session.revert.cleared":
        next.revert = null;
        break;
    case "form.created":
        next.form = formInfo(data.form, origin);
        break;
    case "form.replied":
    case "form.cancelled":
        if (session.form && (data.id === undefined || data.id === session.form.id)) next.form = null;
        break;
    }
    if (event.type === "session.revert.committed") {
        clearTextContinuity(next);
    } else if (event.type === "session.step.failed" || /^session\.(compaction|reasoning)\./.test(event.type)
            || (/^session\.tool\./.test(event.type) && (!next.queuedAfter || !data.assistantMessageID))) {
        const cursor = session.textCursor;
        const open = !metadataOnly && next.textCursor === cursor && !session.skippedText
            && (cursor?.state === "live" || cursor?.open) && /^session\.(tool|reasoning)\./.test(event.type)
            && isServerID(data.assistantMessageID) && targetID(cursor.id) === data.assistantMessageID;
        closeText(next);
        if (open) next.textCursor.open = true;
        endContinuation(next);
    }
    if (!metadataOnly && (event.type === "session.text.started" || event.type === "session.tool.input.started"
            || event.type === "session.reasoning.started") && isServerID(data.assistantMessageID)) {
        const cursor = session.textCursor;
        const followed = cursor?.state === "live" || (cursor?.open && targetID(cursor.id) === data.assistantMessageID) ? cursor.id : "";
        next.messages = closeSuperseded(next.messages, data.assistantMessageID, partID, data.ordinal, [followed]);
    }
    if (next.messages !== session.messages) {
        const continuing = partID && partID === session.pendingTurn?.continuing?.id && event.type !== "session.text.started";
        if (next.pendingTurn && !continuing && (partID || event.type.startsWith("session.tool."))) {
            const last = next.messages[next.messages.length - 1];
            if (last && last !== session.messages[session.messages.length - 1] && next.pendingTurn.observed !== transcriptKey(last))
                next.pendingTurn = Object.assign({}, next.pendingTurn, { observed: transcriptKey(last) });
        }
        if (!step) step = { source: textSource(session) };
        if (step.source) {
            step.messages = next.messages;
            Object.defineProperty(next.messages, textSourceKey(), { value: step });
        }
    }
    return metadataOnly ? markUnseen(session, next, false) : next;
}

function strings(list) {
    return Array.isArray(list) ? list.filter(function (x) { return typeof x === "string"; }) : [];
}

function validPermission(raw, origin) {
    const optionalList = function (v) {
        return v == null || (Array.isArray(v) && v.every(function (x) { return typeof x === "string"; }));
    };
    return isObject(raw) && typeof raw.id === "string" && !!raw.id
        && (raw.sessionID == null || raw.sessionID === origin)
        && typeof raw.action === "string" && !!raw.action
        && (raw.message == null || typeof raw.message === "string")
        && optionalList(raw.resources) && optionalList(raw.save);
}

function permissionOf(raw, sessionID, tabKey) {
    const id = isObject(raw) && typeof raw.id === "string" ? raw.id : "";
    return {
        id: id,
        key: tabKey ? tabKey + ":" + id : id,
        sessionID: sessionID,
        action: isObject(raw) && typeof raw.action === "string" ? raw.action : "",
        resources: isObject(raw) ? strings(raw.resources) : [],
        save: isObject(raw) ? strings(raw.save) : [],
        message: isObject(raw) && typeof raw.message === "string" ? raw.message : "",
    };
}

function asksOf(session) {
    if (Array.isArray(session.asks) && session.asks.length) return session.asks;
    return session.permission ? [session.permission] : [];
}

function sameList(a, b) {
    if (a.length !== b.length) return false;
    for (let i = 0; i < a.length; ++i)
        if (a[i] !== b[i]) return false;
    return true;
}

function sameAsk(a, b) {
    return a.sessionID === b.sessionID && a.action === b.action && a.message === b.message
        && sameList(a.resources, b.resources) && sameList(a.save, b.save);
}

function askedInto(queue, asked) {
    if (!asked.id) return queue;
    for (let i = 0; i < queue.length; ++i) {
        if (queue[i].id !== asked.id) continue;
        if (sameAsk(queue[i], asked)) return queue;
        const out = queue.slice(), rev = (queue[i].rev || 0) + 1;
        out[i] = Object.assign({}, asked, { rev: rev, key: asked.key + "#" + rev });
        return out;
    }
    return queue.concat([asked]);
}

function revertOf(info) {
    const r = isObject(info) ? info.revert : null;
    if (!isObject(r) || typeof r.messageID !== "string" || !r.messageID) return null;
    return Array.isArray(r.files) && !r.files.length ? { messageID: r.messageID } : { messageID: r.messageID, reviewFiles: true };
}

function stage(session, visible, now) {
    if (!session) return "idle";
    if (session.permission || session.form) return "permission";
    if (session.status !== "idle" && session.status !== "draft") return session.status;
    return visible && session.doneAt > 0 && now - session.doneAt < DONE_MS ? "done" : "idle";
}

function ownerOf(sessionID, sessions, parents) {
    const seen = {};
    let id = sessionID;
    while (Array.isArray(sessions) && typeof id === "string" && id && !seen[id]) {
        for (let i = 0; i < sessions.length; ++i)
            if (sessions[i] && sessions[i].sessionID === id) return i;
        seen[id] = true;
        id = parents ? parents[id] : undefined;
    }
    return -1;
}

function isRelayed(type) { return RELAYED.indexOf(type) >= 0; }

function isTurnEnd(type) { return TURN_ENDS.indexOf(type) >= 0; }

function isBusy(status) {
    return status === "thinking" || status === "tool" || status === "responding" || status === "compacting";
}

function canResendQueued(session) {
    if (!session?.sessionID || session.executing || isBusy(session.status) || session.permission || session.form) return false;
    const queued = session.messages.filter(row => row.inbox);
    return queued.length > 0 && queued.every(row => isServerID(row.id));
}

function indexOfKey(sessions, key) {
    for (let i = 0; i < sessions.length; ++i)
        if (sessions[i].key === key) return i;
    return -1;
}

function startingLive(startedAt, now) {
    return typeof startedAt === "number" && now >= startedAt && now - startedAt < STARTING_MS;
}

function expiredStarting(starting, now) {
    return Object.keys(starting).filter(function (id) { return !startingLive(starting[id], now); });
}

function validActivity(info, id) {
    if (!isObject(info) || info.id !== id || !isObject(info.time)) return false;
    if (info.outcome != null && ["succeeded", "failed", "interrupted"].indexOf(info.outcome) < 0) return false;
    const clocks = ["busy", "idle", "updated", "created"];
    return clocks.some(function (field) { return Number.isFinite(info.time[field]); }) && clocks.every(function (field) {
        return info.time[field] == null || Number.isFinite(info.time[field]);
    });
}

function observeRead(s, time) {
    const idle = Number.isSafeInteger(time?.idle) ? time.idle : 0;
    const viewed = Number.isSafeInteger(time?.viewed) ? time.viewed : 0;
    if (idle <= (s.readIdle || 0) && viewed <= (s.viewedAt || 0)) return s;
    return Object.assign({}, s, {
        readIdle: Math.max(s.readIdle || 0, idle),
        viewedAt: Math.max(s.viewedAt || 0, viewed)
    });
}

function isUnread(s) {
    return s.readIdle > (s.viewedAt || 0) || (!!s.unseen &&
        (!s.readIdle || s.unseenAfter >= s.readIdle || !!s.permission || !!s.form || isBusy(s.status)));
}

function observeActivity(s, time) {
    if (!isObject(time)) return s;
    const idleAt = Math.max(s.idleAt || 0, typeof time.idle === "number" ? time.idle : 0);
    const busyAt = Math.max(s.busyAt || 0, typeof time.busy === "number" ? time.busy : 0);
    if (s.idleAt === idleAt && s.busyAt === busyAt) return s;
    return Object.assign({}, s, { idleAt: idleAt, busyAt: busyAt });
}

function terminalClock(info) {
    const t = info && info.time;
    return t && t.idle > 0 && !(t.busy > t.idle) ? t.idle : 0;
}

function confirmedIdle(info) {
    return info && info.outcome ? terminalClock(info) : 0;
}

function activityFloor(clocks) {
    return clocks ? Math.max(clocks.idleAt || 0, clocks.busyAt || 0) : 0;
}

function publication(prior, info, floor) {
    const before = confirmedIdle(prior), after = confirmedIdle(info);
    if (after && after < floor) return prior;
    if (!before || after > before) return info;
    if (before > after) return prior;
    const rank = { failed: 3, interrupted: 2, succeeded: 1 };
    if (prior.outcome !== info.outcome) return rank[prior.outcome] > rank[info.outcome] ? prior : info;
    if (!!prior.waiting !== !!info.waiting) return info.waiting ? prior : info;
    return (prior.time.busy || 0) >= (info.time.busy || 0) ? prior : info;
}

function earlierTerminal(prior, info) {
    if (!prior || info.time.idle < prior.time.idle) return info;
    if (info.time.idle > prior.time.idle) return prior;
    if (!!prior.outcome !== !!info.outcome) return info.outcome ? info : prior;
    return (prior.time.busy || 0) >= (info.time.busy || 0) ? prior : info;
}

function pairedTerminal(turn, info) {
    const start = turn.start || turn.leading, prior = turn.pair;
    if (!start)
        return prior && prior.time.idle > info.time.idle ? prior : info;
    const pairs = t => t && (t.busy ? t.busy === start : turn.start && t.idle >= start);
    if (!pairs(info.time)) return prior;
    return earlierTerminal(pairs(prior?.time) ? prior : null, info);
}

function claimedIdle(owner, info) {
    const idle = confirmedIdle(info), busy = info?.time?.busy;
    if (!owner || !busy || !idle || busy > owner.claimed || info.resume === idle) return 0;
    return busy === owner.claimed && idle === owner.unconfirmedIdle ? 0 : idle;
}

function recordActivity(owner, info, source, matchOnly) {
    if (!matchOnly) {
        owner.idleAt = Math.max(owner.idleAt || 0, info.time.idle || 0);
        owner.busyAt = Math.max(owner.busyAt || 0, info.time.busy || 0);
        owner.result = publication(owner.result, info, activityFloor(owner));
    }
    const turn = owner.turn;
    if (!turn || (turn.retiring && !matchOnly)) return;
    const busy = info.time.busy, idle = terminalClock(info);
    if (busy && busy <= owner.claimed) {
        if (!matchOnly) turn.before = Math.max(turn.before, claimedIdle(owner, info));
        return;
    }
    const active = busy > (info.time.idle || 0);
    if (active && (source === "start" || !turn.outcome || (!turn.start && busy === turn.leading))
            && (busy > turn.before || busy === turn.leading)) {
        turn.start = Math.min(turn.start || busy, busy);
        const held = owner.result;
        if (!turn.retiring && confirmedIdle(held) > turn.before && held.outcome === turn.outcome)
            turn.pair = pairedTerminal(turn, held);
    }
    if (idle <= turn.before || (!busy && !info.outcome)) return;
    if (turn.outcome && info.outcome && info.outcome !== turn.outcome) return;
    if (source === "start") turn.startReply = info;
    else if (source === "end") turn.endReply = info;
    else {
        const kind = info.outcome || "partial";
        turn.first[kind] = earlierTerminal(turn.first[kind], info);
        turn.pair = pairedTerminal(turn, info);
    }
}

function readsPending(turn, generation) {
    return !!turn?.outcome && (turn.startRead === generation || turn.endRead === generation || turn.metadataRead === generation);
}

function matchedTerminal(owner) {
    const turn = owner?.turn;
    if (!turn?.outcome) return null;
    const candidates = [turn.first[turn.outcome], turn.first.partial, turn.pair, turn.startReply, turn.endReply];
    let match = null;
    for (const info of candidates) {
        if (!info || info.time.idle <= turn.before || (info.outcome && info.outcome !== turn.outcome)) continue;
        const busy = info.time.busy, start = turn.start;
        if (start && busy && busy !== start) continue;
        if (start && !busy && (info.time.idle < start || (owner.busyAt > start && owner.busyAt <= info.time.idle))) continue;
        if (!info.outcome && !(busy && (busy === start || busy === turn.leading || info === turn.startReply))) continue;
        match = earlierTerminal(match, info);
    }
    return match;
}

function endOrder(s, owner, info, matched) {
    const idle = terminalClock(info);
    if (!idle || idle < activityFloor(s)) return "old";
    if (idle < activityFloor(owner) && (!info.outcome || info.outcome === "succeeded")) return "old";
    if (idle === s.idleAt && info.resume !== idle) return "old";
    const busy = info.time.busy;
    const turn = owner?.turn;
    if (turn && idle <= turn.before) return "old";
    if (turn?.start && (idle < turn.start || (busy && busy < turn.start))) return "old";
    if (matched && idle <= matched.time.idle) return "reported";
    return info.outcome ? "new" : "unknown";
}

function retireTurn(owner, match) {
    const turn = owner.turn;
    const start = match?.time.busy || turn.start;
    if (turn.outcome && start > owner.claimed) {
        owner.claimed = start;
        owner.unconfirmedIdle = !match && owner.idleAt > start ? owner.idleAt : 0;
    }
    owner.turn = null;
}

function transitionEvidence(s, owner, reason, info, pending) {
    const turn = owner?.turn;
    const match = matchedTerminal(owner);
    if (reason === "settled" && match && !match.time.busy && !turn.start && !turn.retiring && owner.claimed > (s.idleAt || 0))
        return { session: s, order: "unknown" };
    const excluded = claimedIdle(owner, info);
    const order = excluded ? "old" : endOrder(s, owner, info, match);
    const consume = order === "new" || order === "reported";
    const supersede = reason === "replace" || reason === "running";
    const status = reason === "running" || reason === "idle";
    const previous = supersede ? confirmedIdle(owner?.result || info) : consume ? confirmedIdle(info) : excluded;
    const idle = Math.max(terminalClock(match), previous);
    if (turn && pending && reason === "running" && !match) {
        turn.retiring = true;
        turn.deferred = null;
    } else if (turn && (match || consume || reason === "replace" || (supersede && turn.outcome) || turn.retiring)) {
        retireTurn(owner, match);
    }
    if (owner && (supersede || (status && info) || (idle && terminalClock(owner.result) <= idle)))
        owner.result = null;
    const busy = status ? owner?.busyAt || info?.time?.busy
        : Math.max(match?.time.busy || 0, consume ? info.time.busy || 0 : 0);
    const session = idle || busy || (status && (owner || info?.time)) ? observeActivity(s, { idle, busy }) : s;
    if (owner && reason === "running" && (!owner.turn || owner.turn.inferred)
            && owner.busyAt > Math.max(owner.idleAt, owner.claimed, activityFloor(s)))
        owner.turn = { inferred: true, start: owner.busyAt, before: session.idleAt, first: {} };
    return { session, order };
}

function turnEvent(s, owner, started, outcome, generation) {
    if (started || owner.turn?.outcome)
        s = transitionEvidence(s, owner, "replace").session;
    if (started || (outcome && !owner.turn)) {
        const idle = Math.max(s.idleAt || 0, owner.idleAt || 0);
        const busy = Math.max(s.busyAt || 0, owner.busyAt || 0);
        const leading = busy > Math.max(idle, owner.claimed || 0) ? busy : 0;
        const before = started ? Math.max(idle, busy) : Math.max(s.idleAt || 0, leading, owner.claimed);
        owner.turn = { before, leading, first: {}, startRead: started ? generation : null };
    }
    if (outcome) {
        owner.turn.outcome = outcome;
        owner.turn.endRead = generation;
    }
    return s;
}

function reconcile(sessions, active, o) {
    const out = { sessions: sessions, running: [], idle: [], doneUnseen: [], superseded: [], withheld: [] };
    let changed = false;
    const list = sessions.map(function (s, i) {
        const id = s.sessionID;
        if (!id || (o.sending && o.sending[id]) || (o.touched[id] || 0) !== (o.marks[id] || 0)) return s;
        if (o.stamp && (o.stamp.keys[id] !== s.key || (o.accepted[id] || 0) >= o.stamp.order)) return s;
        if (o.recheck) {
            const target = o.recheck[id];
            if (!target || target.key !== s.key) return s;
            const observed = o.stamp && o.accepted[id] > target.accepted;
            if (!observed && (target.executing !== s.executing || (!s.executing && !s.provisional))) return s;
        }
        const running = !!active[id];
        if (!running && startingLive(o.starting[id], o.now)) return s;
        (running ? out.running : out.idle).push(id);
        const info = o.activity && o.activity[id];
        const observed = o.observations && o.observations[id];
        const pending = readsPending(observed?.turn, o.generation);
        const change = pending && !running ? { session: s } : transitionEvidence(s, observed, running ? "running" : "idle", info, pending);
        let next = change.session;
        if (s.provisional || (!running && (s.pausedText || s.inheritedText || (s.textCursor && s.textCursor.state !== "closed")))) {
            next = Object.assign({}, next);
            delete next.provisional;
            if (!running) {
                closeText(next);
                delete next.inheritedText;
            }
        }
        const known = s.busyAt !== undefined || !!s.idleAt;
        const advanced = known && next.idleAt > (s.idleAt || 0);
        const busy = isBusy(s.status);
        const started = known && next.busyAt > Math.max(s.busyAt || 0, s.idleAt || 0);
        const uncertain = o.uncertain && o.uncertain[id];
        const fresh = known && change.order === "new";
        const deliveryError = uncertain && info && s.status === "error" && uncertain.initialIdle === (s.idleAt || 0);
        if (next.terminalRow && (running || s.provisional))
            next = retireTerminal(next, i !== o.shownIndex);
        if (running) {
            if (!busy || !s.executing)
                next = Object.assign({}, next, { executing: true, status: busy ? s.status : "thinking", doneAt: 0 });
            if (i !== o.shownIndex && (advanced || started))
                next = Object.assign({}, next, { unseen: true });
        } else if (busy || s.executing || fresh || deliveryError) {
            const outcome = fresh && info.outcome;
            const eligible = fresh ? !info.rejected : !info && !observed && !known;
            const success = eligible && (!outcome || outcome === "succeeded");
            const done = !uncertain && success;
            if (uncertain && success && advanced) out.withheld.push(id);
            const masked = !!(s.permission || s.form);
            out.superseded.push(id);
            if (done && (i !== o.shownIndex || masked)) out.doneUnseen.push(id);
            next = Object.assign({}, next, {
                executing: false,
                status: outcome === "failed" ? "error" : "idle",
                doneAt: done && !masked ? o.now : 0,
                unseen: s.unseen || (i !== o.shownIndex && eligible && (!uncertain || advanced || started)),
            });
        }
        if (next === s) return s;
        changed = true;
        return next;
    });
    if (changed) out.sessions = list;
    return out;
}

function pendingTargets(sessions, parents, running) {
    const targets = [], seen = {};
    const add = function (owner, id) {
        if (seen[id]) return;
        seen[id] = true;
        targets.push({ owner: owner, id: id });
    };
    sessions.forEach(function (s) { if (s.sessionID) add(s.sessionID, s.sessionID); });
    Object.keys(parents).concat(running).forEach(function (id) {
        const i = ownerOf(id, sessions, parents);
        if (i >= 0) add(sessions[i].sessionID, id);
    });
    return targets;
}

function pendingFor(session, mine, kind) {
    for (let i = 0; i < mine.length; ++i)
        if (mine[i][kind]) return mine[i][kind];
    const shown = session[kind];
    const unknown = shown && mine.some(function (t) { return t[kind + "Failed"] && t.id === shown.sessionID; });
    return unknown ? shown : null;
}

function pendingAsks(session, mine) {
    const listed = Object.create(null), unknown = Object.create(null), fresh = [];
    mine.forEach(function (t) {
        if (t.permissionFailed) unknown[t.id] = true;
        (Array.isArray(t.permissions) ? t.permissions : []).forEach(function (r) {
            if (!r.id || listed[r.id]) return;
            listed[r.id] = r;
            fresh.push(r);
        });
    });
    const queue = asksOf(session), have = Object.create(null);
    let kept = queue.filter(function (r) { return listed[r.id] || unknown[r.sessionID]; });
    kept.forEach(function (r) {
        have[r.id] = true;
        if (listed[r.id] && !sameAsk(r, listed[r.id])) kept = askedInto(kept, listed[r.id]);
    });
    const added = fresh.filter(function (r) { return !have[r.id]; });
    return added.length || kept.length !== queue.length || kept.some(function (r, i) { return r !== queue[i]; })
        ? kept.concat(added) : null;
}

function applyPending(sessions, targets, shownIndex) {
    const same = function (a, b) { return (a ? a.id : "") === (b ? b.id : ""); };
    let changed = false;
    const list = sessions.map(function (s, i) {
        const mine = targets.filter(function (t) { return t.owner === s.sessionID; });
        if (!mine.length) return s;
        const moved = pendingAsks(s, mine);
        const form = pendingFor(s, mine, "form");
        if (!moved && same(form, s.form)) return s;
        const asks = moved || asksOf(s);
        changed = true;
        const next = Object.assign({}, s, { asks: asks, permission: asks.length ? asks[0] : null, form: form });
        return markUnseen(s, next, shownIndex === undefined || shownIndex === i);
    });
    return changed ? list : sessions;
}

function pruneAnswered(answered, sessions) {
    const pending = {}, out = {};
    let dropped = false;
    if (!Object.keys(answered).length) return answered;
    sessions.forEach(function (s) { asksOf(s).forEach(function (r) { pending[r.id] = true; }); });
    Object.keys(answered).forEach(function (id) {
        if (pending[id]) out[id] = answered[id];
        else dropped = true;
    });
    return dropped ? out : answered;
}

function removeEntry(sessions, index, activeKey) {
    const list = sessions.slice();
    const gone = list.splice(index, 1)[0];
    if (gone) retireTextGenerations(gone);
    const wasActive = !!gone && gone.key === activeKey;
    const next = wasActive && list.length ? list[Math.min(index, list.length - 1)].key : activeKey;
    return { sessions: list, activeKey: next, gone: gone || null, wasActive: wasActive };
}

function markUnseen(prev, next, isActive) {
    const news = next.messages !== prev.messages || (next.permission && next.permission !== prev.permission)
        || asksOf(next).length > asksOf(prev).length || (next.form && next.form !== prev.form);
    return !isActive && news && !next.unseen ? Object.assign({}, next, { unseen: true }) : next;
}

function appendUser(session, local, text) {
    if (typeof local !== "string" || !/^local:\d+:\d+$/.test(local) || typeof text !== "string" || !text
            || session.messages.some(m => transcriptKey(m) === local)) return session;
    const messages = session.messages.concat([{ id: local, role: "user", text, streaming: false }]);
    const source = textSource(session);
    if (source) Object.defineProperty(messages, textSourceKey(), { value: { source, messages } });
    return Object.assign({}, session, { messages });
}

function acknowledgeUser(session, local, id) {
    if (typeof local !== "string" || !/^local:\d+:\d+$/.test(local) || !isServerID(id)) return session;
    let at = -1;
    for (let i = 0; i < session.messages.length; ++i) {
        const m = session.messages[i], key = transcriptKey(m);
        if (key === id) return session;
        if (key !== local) continue;
        if (at >= 0 || m.role !== "user") return session;
        at = i;
    }
    if (at < 0) return session;
    const messages = session.messages.slice();
    messages[at] = Object.assign({}, messages[at], { id });
    const source = textSource(session);
    if (source) Object.defineProperty(messages, textSourceKey(), { value: { source, messages } });
    return Object.assign({}, session, { messages });
}

function errorMessages(session, text, now, deduplicate, local) {
    const messages = deduplicate ? appendedError(session.messages, text, now) : appended(session.messages, "error", text, now, local);
    const source = textSource(session);
    if (source && messages !== session.messages)
        Object.defineProperty(messages, textSourceKey(), { value: { source, messages } });
    return messages;
}

function sendFailed(session, started, text, now, metadataOnly, local) {
    if (metadataOnly) retireTextGenerations(session);
    const next = Object.assign({}, session, {
        status: !session.sessionID ? "draft" : started && session.status === "thinking" ? "error" : session.status,
        messages: metadataOnly ? session.messages : errorMessages(session, text, now, false, local),
    });
    if (!session.sessionID && local) {
        settlePrompt(next, local, "", true);
        if (next.actionTurn?.id === local) delete next.actionTurn;
        const at = session.messages.findIndex(m => m.id === local && m.role === "user");
        if (at >= 0) {
            const user = session.messages[at];
            if (!metadataOnly) next.messages[at] = failedDraftUser(local, user.text);
            next.draftFailures = (session.draftFailures || []).concat({ local, text: user.text, reason: text });
        }
    }
    return next;
}

function validCreation(info, directory) {
    return isObject(info) && typeof info.id === "string" && !!info.id
        && (info.agent === undefined || info.agent === NEW_SESSION_AGENT)
        && !info.parentID && !info.revert && !info.outcome
        && isObject(info.location) && info.location.directory === directory
        && isObject(info.time) && typeof info.time.updated === "number" && !info.time.busy && !info.time.idle;
}

function unchangedCreation(created, current, directory) {
    return validCreation(created, directory) && validCreation(current, directory)
        && created.id === current.id && current.title === created.title
        && formatModelRef(created.model) === formatModelRef(current.model)
        && current.time.updated === created.time.updated && current.time.created === created.time.created;
}

function freshCreation(created, current, directory, active, messages) {
    return unchangedCreation(created, current, directory)
        && isObject(active) && !(current.id in active) && Array.isArray(messages) && messages.length === 0;
}

function loadFailed(session, text, now) {
    return Object.assign({}, session, { messages: errorMessages(session, text, now, true), refreshFailed: true });
}

function rejectHistory(failed, before, parts) {
    retireTextGenerations(failed);
    const keys = new Set(failed.confirmed || []), staleRows = new Set(failed.staleRows);
    const pending = new Map(parts), displayed = new Set();
    const cursor = failed.textCursor, archived = new Set();
    for (let i = 0; i < failed.messages.length; ++i) {
        const row = failed.messages[i], prior = before[i];
        if (keys.has(historyKey(row)) && !row.streaming) staleRows.add(row);
        if (row.role !== "assistant") continue;
        const sameSlot = prior?.role === "assistant" && !prior.archiveKey && prior.id === row.id;
        if (row.archiveKey) {
            if (sameSlot) archived.add(row.id);
            continue;
        }
        if (pending.get(row.id)?.row.text === row.text) displayed.add(row.id);
        if (!pending.has(row.id)) {
            const snapshot = failed.inheritedText?.get(row.id) || (failed.pausedText?.id === row.id ? failed.pausedText : null);
            if (snapshot) {
                pending.set(row.id, Object.assign({}, snapshot, { row }));
                displayed.add(row.id);
            } else if (archived.has(row.id) || (row.reused && row.turnUser && !row.streaming)) {
                const part = cutPart(failed.messages, i);
                if (row.turnUser) part.user = row.turnUser;
                part.text = "";
                appendRun(part.runs, 0, row.text.length);
                pending.set(row.id, part);
                displayed.add(row.id);
            } else if (sameSlot && row.id === cursor?.id && cursor.state !== "closed") {
                const part = cutPart(before, i);
                if (!matchesBoundary(part, textBoundary(failed.messages, i), failed.acknowledged)) continue;
                if (row.streaming && row.text.startsWith(part.text)) {
                    appendRun(part.runs, part.position, row.text.length - part.position);
                    part.position = row.text.length;
                    if (failed.confirmed?.rows?.includes(part.row) || (row.reused && row.text === part.text)) displayed.add(row.id);
                }
                part.row = row;
                pending.set(row.id, part);
            }
        }
        if (pending.has(row.id)) staleRows.add(row);
    }
    pending.forEach((part, id) => {
        if (part.hiddenTurn) return;
        const source = delivery(part, failed.inheritedText?.get(id));
        const retry = Object.assign({}, source, {
            id, continuous: false, position: source.position ?? source.text.length
        });
        if (displayed.has(id)) {
            retry.runs = source.runs?.slice() || [];
            if (source.continuous && part.row.streaming && retry.position < part.row.text.length)
                retry.retryBody = part.row.text;
        } else {
            delete retry.retryBody;
            retry.row = Object.assign({}, part.row, { text: receivedText(source.runs, part.row.text) });
            retry.runs = [];
            let offset = 0;
            for (const run of source.runs || []) {
                appendRun(retry.runs, run.start, run.length, offset, run.gap);
                offset += run.length;
            }
        }
        pending.set(id, retry);
    });
    const predecessor = failed.queuedAfter;
    clearTextContinuity(failed);
    if (predecessor && failed.messages.some(row => row.inbox))
        failed.queuedAfter = predecessor;
    Object.assign(failed, { walk: null, cutRange: null, confirmed: [], staleRows, refreshFailed: true });
    return pending;
}

function longerReply(local, server) {
    return local.reused && server && local.text.length > server.text.length && local.text.startsWith(server.text);
}

function mergeHistory(local, history, busy, before, confirmedIdle, outstanding, slots) {
    if (confirmedIdle && local === before) return history;
    const mine = Object.create(null), theirs = Object.create(null), snapshot = Object.create(null);
    if (before) before.forEach(function (m) { snapshot[transcriptKey(m)] = m; });
    const changed = function (m) { return outstanding?.has(m) || (before && snapshot[transcriptKey(m)] !== m); };
    local.forEach(function (m) { mine[transcriptKey(m)] = m; });
    history.forEach(function (m, i) { theirs[transcriptKey(m)] = i + 1; });
    const inserts = Object.create(null);
    let tail = [], limit;
    function insertBefore(key) {
        if (!tail.length) return;
        if (inserts[key]) {
            for (const row of tail) inserts[key].push(row);
        } else inserts[key] = tail;
        tail = [];
    }
    local.forEach(function (m) {
        const key = transcriptKey(m);
        if (limit && (m.role === "user" || (m.turnUser && m.turnUser !== limit.user) || theirs[key] >= theirs[userKey(limit.before)])) {
            insertBefore(userKey(limit.before));
            limit = null;
        }
        const slot = m.role === "assistant" && slots?.get(m.id);
        if (slot?.returning && matchesSlot(m, slot) && !theirs[key]) {
            const boundary = userKey(slot.before);
            if (!inserts[boundary]) inserts[boundary] = [];
            inserts[boundary].push(m);
            return;
        }
        if (slot?.before && matchesSlot(m, slot)) limit = slot;
        if (theirs[key]) {
            insertBefore(key);
        } else if (changed(m) || (!confirmedIdle && m.streaming)
                || (!confirmedIdle && busy && (m.role === "user" || m.role === "assistant" || m.role === "tool"))) {
            tail.push(m);
        }
    });
    if (limit) insertBefore(userKey(limit.before));
    const out = [];
    history.forEach(function (m) {
        const key = transcriptKey(m);
        if (inserts[key]) inserts[key].forEach(function (item) { out.push(item); });
        const current = mine[key];
        if (current && m.role === "shell") {
            out.push(mergeShell(current, m));
        } else if (current && (changed(current) || (!confirmedIdle && longerReply(current, m)))) {
            out.push(current);
        } else if (current && current.streaming && !current.reused && !confirmedIdle) {
            const longer = before && m.text.length > current.text.length && m.text.startsWith(current.text);
            out.push(longer ? copyRow(current, { text: m.text }) : current);
        } else {
            out.push(m);
        }
    });
    return historyRows(out.concat(inserts[""] || [], tail));
}

function stopTargets(session) {
    const ids = [];
    [session.sessionID].concat(asksOf(session).map(function (r) { return r.sessionID; }), [session.form && session.form.sessionID]).forEach(function (id) {
        if (id && ids.indexOf(id) < 0) ids.push(id);
    });
    return ids;
}

function pruneParents(parents, sessionID) {
    const out = Object.assign({}, parents);
    const drop = function (id) {
        delete out[id];
        Object.keys(out).forEach(function (child) { if (out[child] === id) drop(child); });
    };
    drop(sessionID);
    return out;
}

function hasVariant(groups, modelRef, variant) {
    const ref = typeof modelRef === "string" ? parseModelRef(modelRef) : modelRef;
    if (!ref) return false;
    const key = ref.providerID + "/" + ref.id;
    return (Array.isArray(groups) ? groups : []).some(function (g) {
        return g.models.some(function (m) { return m.ref === key && m.variants.indexOf(variant) >= 0; });
    });
}

function toolState(part) {
    const status = isObject(part.state) ? part.state.status : "";
    return status === "completed" ? "done" : status === "error" ? "failed" : "running";
}

function thought(messageID, ordinal, text, start, end, previous) {
    const body = typeof text === "string" ? text.replace(/\[REDACTED\]/g, "").trim() : "";
    if (!body || !Number.isFinite(end)) return null;
    const ms = Number.isFinite(start) ? Math.max(0, end - start) : 0;
    const duration = ms < 1000 ? ms + "ms" : ms < 60000 ? Number((ms / 1000).toFixed(1)) + "s" : elapsedLabel(ms);
    return { role:"thought", id:"thought:" + messageID + ":" + ordinal, messageID, text:body, duration,
        after:previous ? transcriptKey(previous) : "" };
}

function thoughtHistory(session, page, earlier, dispatched) {
    const received = page.thoughts || [];
    const first = page.messages[0] || session.messages[0];
    for (const t of received)
        if (!t.after && !t.before && first)
            t.before = transcriptKey(first);
    if (!session.thoughts?.length) return received;
    const ids = new Set(received.map(t => t.id));
    const keys = new Set(session.messages.map(transcriptKey));
    const retained = session.thoughts.filter(t => {
        if (ids.has(t.id) || page.evidence?.hidden?.has(t.messageID)) return false;
        if ((t.after && !keys.has(t.after)) || (t.before && !keys.has(t.before))) return false;
        if (earlier || (t.live && !dispatched?.includes(t))) return true;
        return !page.rawIDs?.has(t.messageID) && (page.earlier || (t.live && session.executing));
    });
    if (earlier && page.messages.length) {
        const last = transcriptKey(page.messages[page.messages.length - 1]);
        for (let i = 0; i < retained.length; ++i)
            if (!retained[i].before && !retained[i].after)
                retained[i] = Object.assign({}, retained[i], { after:last });
    }
    return earlier ? received.concat(retained) : retained.concat(received);
}

function withThoughts(rows, thoughts) {
    if (!thoughts?.length) return rows;
    const slots = new Map();
    rows.forEach((row, i) => {
        slots.set(transcriptKey(row), i);
        if (row.localID) slots.set(row.localID, i);
    });
    const groups = new Map();
    for (const t of thoughts) {
        const at = t.before ? slots.get(t.before) : t.after ? slots.get(t.after) + 1 : 0;
        if (!Number.isInteger(at)) continue;
        if (!groups.has(at)) groups.set(at, []);
        groups.get(at).push(t);
    }
    const result = [];
    for (let i = 0; i <= rows.length; ++i) {
        if (groups.has(i)) result.push(...groups.get(i));
        if (i < rows.length) result.push(rows[i]);
    }
    return result;
}

function fromHistory(apiMessages, include, page) {
    const out = historyRows([]);
    if (!Array.isArray(apiMessages)) return out;
    const ids = new Set(), duplicate = new Set();
    for (const msg of apiMessages) {
        if (ids.has(msg?.id)) duplicate.add(msg?.id);
        else ids.add(msg?.id);
    }
    let starter = page?.earlier ? "earlier" : null;
    let open = false, run = null, runningAutoID;
    apiMessages.forEach(function (msg) {
        const visible = isObject(msg) && (!include || include(msg));
        const valid = visible && hasMessageID(msg) && !duplicate.has(msg.id);
        if (runningAutoID && (!valid || !isSessionSwitch(msg.type))) runningAutoID = undefined;
        const delivery = starter?.id;
        if (!valid || !continuesReply(msg.type)) {
            if (run) run.closed = true;
            starter = valid ? rawStarter(msg) : null;
            open = !!starter;
            run = null;
        } else {
            if (starter) {
                if (!run) run = { ids: [], closed: false };
                run.ids.push(msg.id);
            }
            if (msg.type === "assistant") open = false;
        }
        if (!visible) return;
        if (page && valid && msg.type === "idle" && msg.outcome === "interrupted")
            page.lastInterruption = msg.id;
        if (msg.type === "user") {
            const m = { id: msg.id, role: "user", text: msg.text || "", streaming: false };
            if (attachmentCount(msg)) m.attachments = attachmentCount(msg);
            if (Array.isArray(msg.files) && msg.files.length) m.fileTags = fileTags(msg.files);
            out.push(m);
        } else if (valid && msg.type === "shell") {
            const row = shellRow(msg.id, msg.shellID, msg, msg.output);
            if (row) out.push(row);
        } else if (msg.type === "synthetic") {
            const row = valid && reportRow(msg.id, msg);
            if (row) out.push(row);
        } else if (msg.type === "compaction" && msg.status === "completed") {
            out.push({ id: msg.id, role: "note", text: "compacted", streaming: false });
        } else if (msg.type === "compaction" && (msg.status === "failed" || msg.error?.type === "compaction.unavailable")) {
            out.push(failedCompaction(msg.id, msg, delivery));
        } else if (page && valid && msg.type === "compaction" && msg.reason === "auto" && msg.status === "running") {
            runningAutoID = msg.id;
        } else if (msg.type === "assistant" && Array.isArray(msg.content)) {
            const model = formatModelRef(msg.model);
            let texts = 0, reasoning = 0;
            const pending = [];
            msg.content.forEach(function (part) {
                if (!isObject(part)) return;
                if (part.type === "reasoning" && page && valid) {
                    const ordinal = reasoning++;
                    const row = thought(msg.id, ordinal, part.text, part.time?.created ?? msg.time?.created,
                        part.time?.completed ?? msg.time?.completed, out[out.length - 1]);
                    if (row) {
                        if (!page.thoughts) page.thoughts = [];
                        page.thoughts.push(row);
                        pending.push(row);
                    }
                    return;
                }
                if (part.type === "text") {
                    const text = part.text;
                    const row = { id: msg.id + ":" + texts++, role: "assistant", text: typeof text === "string" ? text : "", streaming: false, model: model };
                    out.push(bindAnswer(row, typeof text === "string" && starter, true, run));
                } else if (part.type === "tool") {
                    const child = part.name === "subagent" && part.state?.metadata?.sessionID;
                    out.push({
                        id: part.id, role: "tool", text: part.name || "", streaming: false, messageID: msg.id,
                        tool: Object.assign(isSessionID(child) ? { childID: child } : {}, {
                            name: part.name || "", state: toolState(part),
                            summary: toolSummary(part.name || "", isObject(part.state) ? part.state.input : null),
                        }),
                    });
                } else return;
                for (const t of pending) {
                    t.before = transcriptKey(out[out.length - 1]);
                    t.after = "";
                }
                pending.length = 0;
            });
        }
    });
    if (page) {
        if (runningAutoID) Object.defineProperty(page, "runningAutoID", { value: runningAutoID });
        Object.defineProperty(page, "rawIDs", { value: ids });
        Object.defineProperty(page, "tailRun", { value: run });
        Object.defineProperty(page, "tailStarter", { value: starter });
        if (open) page.actionTurn = starter;
    }
    return out;
}

function historyPage(data, cursor, include) {
    const earlier = cursor && typeof cursor.next === "string" ? cursor.next : "";
    const page = { earlier };
    const rows = fromHistory(data.slice().reverse(), include, page);
    const keys = ownedKeys(rows), seen = new Set();
    const messages = rows.filter((row, i) => {
        const key = keys[i];
        if (seen.has(key)) return false;
        seen.add(key);
        return true;
    });
    page.messages = historyRows(messages);
    const tail = messages[beforeShells(messages) - 1];
    const latest = data.find(m => m?.type !== "shell");
    if (latest?.type === "assistant" && !Number.isFinite(latest.time?.completed)
            && tail?.role === "assistant" && serverMessageID(tail) === latest.id)
        page.unfinished = tail.id;
    return page;
}

function ownedKey(row, owner) {
    return row.role === "assistant" && owner ? JSON.stringify([owner, row.id]) : historyKey(row);
}

function ownedKeys(rows, owner = "") {
    return rows.map(row => {
        if (isTurnUser(row)) owner = row.id;
        return ownedKey(row, owner);
    });
}

function confirmedRange(rows) {
    const keys = rows.map(historyKey);
    Object.defineProperty(keys, "rows", { value: rows });
    return keys;
}

function truncateRange(confirmed, messages, boundary) {
    if (!confirmed?.rows) {
        const visible = new Set(messages.map(historyKey));
        return (confirmed || []).filter(key => visible.has(key));
    }
    const retained = new Set(ownedKeys(messages));
    const rows = confirmed.rows, keys = ownedKeys(rows);
    const kept = rows.filter((row, i) => retained.has(keys[i]));
    const range = confirmedRange(kept);
    if (boundary && rows[kept.length]?.role === "user" && rows[kept.length].id === boundary && kept.every((row, i) => row === rows[i]))
        Object.defineProperty(range, "cutAfter", { value: boundary });
    return range;
}

function filterRange(confirmed, visible, messages) {
    if (!confirmed?.rows) return truncateRange(confirmed, messages);
    let missing = false, unbound = false;
    const rows = confirmed.rows.filter(row => {
        const keep = visible(row);
        if (row.role === "user") missing = !keep;
        else if (keep && missing && row.role === "assistant") unbound = true;
        return keep;
    });
    if (rows.length === confirmed.length) return confirmed;
    return unbound ? rows.map(historyKey) : confirmedRange(rows);
}

function historySnapshot(session, before) {
    const replacements = new Map();
    const clean = invalidateTextGenerations(session, replacements);
    const local = clean.messages;
    if (session.messages === before) return { clean, before: local };
    for (const m of session.messages)
        if (m.closedFrom) replacements.set(m.closedFrom, replacements.get(m) || m);
    if (replacements.size) before = before.map(m => replacements.get(m) || m);
    return { clean, before };
}

function deferCompletions(next, locals) {
    const events = next.compaction;
    if (!events.notes.length) return;
    let deferred = events.deferred, tail = events.tail;
    for (const entry of events.notes) {
        const after = entry.prior || entry.scoped ? entry.after : locals.has(entry.after) ? deferred.after : "";
        locals.set(entry.local, entry.user);
        if (deferred && deferred.after === after && !entry.hidden)
            deferred = Object.assign({}, deferred, { count: deferred.count + 1 });
        else
            deferred = { user: entry.user, after, hidden: entry.hidden, count: 1, previous: deferred };
    }
    if (tail && locals.has(tail.after))
        tail = Object.assign({}, tail, { after: deferred.after, scoped: !!deferred.after });
    saveCompactions(next, [], tail, deferred);
}

function pageTurn(page, replacement) {
    const rows = page.messages;
    let start = rows.length - 1;
    while (start >= 0 && rows[start].role !== "user") --start;
    const owner = !replacement && !page.walk?.invalid && start >= 0 && isRawID(rows[start].id) ? rows[start].id : "";
    let prior, steps, calls;
    function follows(user) {
        if (!owner || !user || owner === user) return false;
        if (!prior) {
            prior = new Set();
            for (let i = 0; i < start; ++i)
                if (rows[i].role === "user") prior.add(rows[i].id);
        }
        return prior.has(user);
    }
    function placement(user, key) {
        if (user !== owner) return follows(user) ? "retired" : "waiting";
        if (!key || key === userKey(owner)) return "ready";
        if (!steps) {
            steps = new Set();
            calls = new Set();
            for (let i = start + 1; i < rows.length; ++i) {
                const row = rows[i];
                steps.add(historyKey(row));
                if (row.role === "tool") calls.add(row.id);
            }
        }
        if (steps.has(key)) return "ready";
        const call = toolKey(key);
        return call && calls.has(call[1]) ? "retired" : "waiting";
    }
    return { start, owner, follows, placement };
}

function indexCompletions(events, turn, pending, links, index) {
    const runs = [], waiting = new Map();
    let serial = 0;
    for (let run = events.deferred; run; run = run.previous) runs.push(run);
    while (runs.length) {
        const run = runs.pop();
        const user = pending ? turn.owner : run.user;
        const state = turn.placement(user, run.after);
        if (state === "waiting") {
            links.deferred = run.user === user && run.previous === links.deferred ? run
                : Object.assign({}, run, { user, previous: links.deferred });
        } else if (state === "ready") {
            const prefix = "note:deferred:" + user + ":" + (run.after ? run.after + ":" : "");
            for (let i = 0; i < run.count; ++i)
                index({ user, after: run.after || userKey(user), scoped: !!run.after, hidden: i ? 0 : run.hidden,
                    local: prefix + serial++, deferred: true });
        }
    }
    for (const entry of events.notes) {
        const scoped = pending && !pending.prompt && (entry.scoped || entry.prior);
        if (waiting.has(entry.after) || ((scoped || entry.deferred) && !links.locals.has(entry.after))) {
            const user = pending ? turn.owner : entry.user;
            const after = waiting.get(entry.after) ?? entry.after;
            const state = turn.placement(user, after);
            if (state !== "ready") {
                links.locals.set(entry.local, user);
                if (state === "retired") continue;
                waiting.set(entry.local, after);
                const prior = links.deferred;
                links.deferred = prior && prior.after === after && prior.user === user && !entry.hidden
                    ? Object.assign({}, prior, { count: prior.count + 1 })
                    : { user, after, hidden: entry.hidden, count: 1, previous: prior };
                continue;
            }
        }
        index(entry);
    }
    const tail = events.tail;
    if (!tail) return;
    if (waiting.has(tail.after) || (!links.locals.has(tail.after) && (tail.scoped || (tail.prior && pending && !pending.prompt)))) {
        const user = pending ? turn.owner : tail.user, after = waiting.get(tail.after) ?? tail.after;
        const state = turn.placement(user, after);
        if (state === "retired") return;
        if (state === "waiting") {
            links.tail = Object.assign({}, tail, { user, after, scoped: true });
            delete links.tail.prior;
            delete links.tail.path;
            return;
        }
    }
    index(tail);
}

function historyLinks(next, turn, before, known, parts, idle) {
    const owner = turn.owner;
    const aliases = new Map(next.acknowledged), anchors = new Map(), locals = new Map();
    const links = { aliases, anchors, locals, idle, notes: new Map(), validated: new Map() };
    parts?.forEach(part => {
        if (part.acknowledged) aliases.set(part.user, part.acknowledged);
    });
    if (next.inheritedText) {
        for (const m of before) {
            if (m.role === "assistant" && !m.archiveKey && next.inheritedText.get(m.id)?.validated)
                links.validated.set(m.id, m.text.length);
        }
    }
    const pending = next.pendingTurn;
    const alias = key => aliases.get(key) || key;
    if (pending) {
        const prompt = alias(pending.prompt), previous = alias(pending.previous);
        const follows = previous ? turn.follows(previous) : !known.has(userKey(owner));
        if (!pending.continuing && owner && (prompt ? owner === prompt : follows)) delete next.pendingTurn;
        else if (prompt !== pending.prompt || previous !== pending.previous)
            next.pendingTurn = Object.assign({}, pending, prompt ? { prompt } : { previous });
    }
    if (!next.compaction) return links;
    if (next.pendingTurn) {
        deferCompletions(next, locals);
        return links;
    }
    const ends = new Map();
    function index(entry) {
        const user = pending ? owner : alias(entry.user);
        const anchor = alias(entry.after);
        const scoped = entry.scoped || entry.prior || locals.has(anchor);
        const base = pending && !scoped ? userKey(owner) : anchor;
        const after = ends.get(base) || base;
        if (entry.local) locals.set(entry.local, user);
        if (!after || user !== owner) return;
        const prior = alias(entry.user) === owner && !known.has(after) ? entry.prior : null;
        const claim = Object.assign({}, entry, { user, anchor, after, prior });
        if (claim.path && user === alias(entry.user) && after === anchor) {
            if (!links.steps) links.steps = new Map();
            claim.progress = 0;
            for (const key of claim.path.keys) links.steps.set(key, claim);
        } else delete claim.path;
        anchors.set(after, claim);
        if (entry.local) ends.set(base, entry.local);
    }
    indexCompletions(next.compaction, turn, pending, links, index);
    return links;
}

function consumeCompletion(links, entry, id) {
    const { anchors, aliases, notes } = links;
    const { local, anchor, after } = entry;
    anchors.delete(after);
    if (entry.hidden) {
        entry.after = id;
        if (--entry.hidden || local || entry.started) anchors.set(id, entry);
    } else if (local) {
        aliases.set(local, id);
        notes.set(local, { anchor, after });
        const following = anchors.get(local);
        if (following) {
            anchors.delete(local);
            following.after = following.anchor = id;
            anchors.set(id, following);
        }
    } else if (entry.started || entry.id) {
        links.reserved = { user: entry.user, after, hidden: 0, started: !!entry.started, id };
    }
}

function compatibleText(part, body) {
    return part.continuous && typeof body === "string" && (body.startsWith(part.text) || part.text.startsWith(body));
}

function textMatch(part, server, edge, links, earlier) {
    const same = matchesBoundary(part, edge, links.aliases, links.notes);
    const body = server ? server.text : "";
    const partial = !!earlier && !edge.user && !!part.user && !edge.compaction && !edge.note
        && (!edge.after || edge.after === (links.aliases.get(part.after) || part.after));
    const compatible = (same || partial) && (!!server || !!edge.after) && compatibleText(part, body);
    return { same, body, compatible, partial };
}

function deliveryMatch(body, start, received, offset, length) {
    let n = 0;
    while (n < length && body[start + n] === received[offset + n]) ++n;
    return safeTextEnd(received, offset + n) - offset;
}

function shorterGap(runs, body, displayed) {
    for (let i = 0; i < runs?.length; ++i) {
        const run = runs[i];
        if (body.length >= run.start) continue;
        const at = i ? runs[i - 1].start + runs[i - 1].length : run.gap?.at;
        if (at < body.length && safeTextEnd(body, at) === at) {
            const updated = runs.slice();
            const text = run.gap?.text ?? displayed.slice(at, run.offset);
            updated[i] = Object.assign({}, run, { gap: { at, text, shorter: body.slice(at) } });
            return updated;
        }
        break;
    }
    return runs;
}

function rebaseDelivery(row, part, match, prior) {
    const { body, same, partial } = match;
    const runs = [], received = receivedText(part.runs, row.text);
    let covered = 0;
    const first = part.runs?.[0], prefix = first?.gap?.at ?? first?.start;
    if (received && (same || partial) && body.startsWith(part.text.slice(0, prefix))) {
        let previous, end = body.length;
        for (const run of part.runs) {
            const last = runs[runs.length - 1];
            const adjacent = last ? last.start + last.length : prefix;
            const from = previous ? previous.offset + previous.length : prefix;
            const current = from < run.offset ? row.text.slice(from, run.offset) : "";
            let gap = run.gap || (current ? { at: adjacent, text: current } : undefined);
            const candidates = [];
            if (gap) {
                for (const text of [gap.text, gap.shorter, current])
                    if (text && body.startsWith(text, adjacent)) candidates.push(adjacent + text.length);
            } else if (previous && run.start > adjacent) candidates.push(run.start);
            candidates.push(adjacent);
            let start = adjacent, n = 0;
            for (const candidate of candidates) {
                const length = deliveryMatch(body, candidate, received, covered, run.length);
                if (length > n) {
                    start = candidate;
                    n = length;
                    if (n === run.length) break;
                }
            }
            appendRun(runs, start, n, start, gap);
            covered += n;
            if (n < run.length) {
                if (!n && !gap && adjacent < body.length && safeTextEnd(body, adjacent) === adjacent)
                    gap = { at: adjacent, text: body.slice(adjacent) };
                appendRun(runs, end, run.length - n, end, n ? undefined : gap);
                end += run.length - n;
            }
            previous = run;
        }
    }
    const suffix = prior === undefined ? "" : body.endsWith(received) ? received : ipcCut(received, prior);
    if (suffix.length > covered && body.endsWith(suffix)) {
        runs.length = 0;
        appendRun(runs, body.length - suffix.length, received.length);
        covered = suffix.length;
    }
    const rest = received.slice(covered);
    if (!runs.length) appendRun(runs, body.length, rest.length);
    return { text: body + rest, runs };
}

function resolveText(row, part, match, prior) {
    const { body, compatible } = match;
    let text = body, position = part.position, runs = part.runs;
    if ((part.continuous && body.startsWith(row.text)) || (compatible && row.text.startsWith(body))) {
        if (row.text.length > body.length) {
            text = row.text;
            runs = shorterGap(runs, body, row.text);
        }
        position = position ?? row.text.length;
    } else if (body !== row.text) {
        const rebased = rebaseDelivery(row, part, match, prior);
        text = rebased.text;
        runs = rebased.runs;
        position = text.length;
    }
    return { row: prior === undefined && text === row.text ? row : streamPrefix(row, text, position), position, runs };
}

function matchesSlot(row, slot) {
    return slot?.archive ? row.beforeUser === slot.before : !slot?.missing && !row.archiveKey;
}

function prepareCuts(page, history, offset, links, options, splits, busy) {
    const { parts, receipts, replacement } = options;
    links.slots?.forEach((slot, id) => {
        if (!busy || !slot.missing || !parts || slot.returning) return;
        const row = Object.assign({}, slot.row, { turnUser: slot.user, reused: true });
        parts.set(id, { id, user: slot.user, row, hiddenTurn: {} });
    });
    if (!parts?.size) return;
    const cuts = new Map(), end = textBoundary([], 0);
    parts.forEach((part, id) => {
        if (links.heldParts?.has(id) && (links.aliases.get(part.user) || part.user) === links.heldUser) return;
        if (page.evidence?.hidden?.has(targetID(id))) return;
        const slot = links.slots?.get(id);
        if (slot?.missing || (part.hiddenTurn && (!slot || !busy))) {
            if (!busy) parts.delete(id);
            return;
        }
        const local = slot?.returning ? slot.row : part.row;
        const row = slot?.archive ? archivedPart(local, slot.before) : local;
        cuts.set(id, { part, row, slot, source: delivery(part, splits?.get(id)), prior: part.confirmed ? undefined : receipts?.get(id) || 0 });
    });
    if (!cuts.size) return;
    for (let i = 0; i < history.length; ++i) {
        const m = history[i];
        const cut = m.role === "assistant" && cuts.get(m.id);
        if (cut && !matchesSlot(m, cut.slot)) cut.archived = true;
        else if (cut && i >= offset) cut.edge = Object.assign({}, end);
        advanceBoundary(end, m);
    }
    links.cuts = cuts;
    links.saved = { parts, end, replacement, busy, persisted: new Map() };
}

function resolveCut(next, cut, server, links, current) {
    const { aliases, saved } = links;
    const { part, row, source, prior } = cut, { id, compaction } = part;
    if (!server && cut.local?.reused && !part.confirmed && current.user === (part.acknowledged || part.user)
            && current.user === (aliases.get(cut.local.turnUser) || cut.local.turnUser)) {
        saved.parts.delete(id);
        return cut.slot?.archive ? archivedPart(cut.local, cut.slot.before) : cut.local;
    }
    if (part.hiddenTurn) {
        saved.parts.delete(id);
        if (!server || longerReply(row, server) || (prior && prior.turn !== part.hiddenTurn)) return row;
        if (!prior || prior.length === row.text.length || server.text.startsWith(row.text)) return server;
        const runs = [];
        appendRun(runs, prior.length, row.text.length - prior.length);
        const split = { text: row.text.slice(0, prior.length), runs };
        return resolveText(row, split, { same: true, body: server.text }).row;
    }
    const raw = cut.edge || (cut.slot ? current : saved.end), restored = saved.restored;
    const edge = restored && current.compaction === restored.id && raw.user === restored.user
        && raw.after === (current.after === restored.id ? restored.after : current.after) ? current : raw;
    if (compaction?.startsWith("note:") && !links.locals.has(compaction)
            && !aliases.has(compaction)) {
        const step = aliases.get(part.compactionAfter) || part.compactionAfter;
        const note = saved.persisted.get(step);
        if (note && note.user === (aliases.get(part.user) || part.user)) {
            aliases.set(compaction, note.id);
            saved.persisted.delete(step);
        }
    }
    const match = textMatch(source, server, edge, links, !part.confirmed && links.earlier);
    const { same, partial, body, compatible } = match;
    const result = resolveText(row, source, match, prior);
    const { row: resolved, runs } = result;
    const last = runs[runs.length - 1];
    const mapped = Math.max(part.position, last ? last.start + last.length : 0);
    const resume = part.retryBody && (same || partial) && body.startsWith(part.retryBody)
        && body === resolved.text && mapped < body.length && safeTextEnd(body, mapped) === mapped;
    const position = resume ? mapped : result.position;
    delete part.retryBody;
    const pending = partial && (part.continuous || runs.length);
    if (row.archiveKey || !saved.busy || !(resume || compatible || pending)
            || (!server && cut.archived && !saved.replacement && !partial && position === resolved.text.length)) {
        saved.parts.delete(id);
    } else {
        if (resume) part.continuous = true;
        if (same && part.position < row.text.length && row.text.startsWith(body) && body.length < row.text.length) {
            part.regressed = true;
            part.confirmed = false;
        } else if (!partial && !part.regressed && (resolved.text === body || resolved.text.length === position)) {
            part.confirmed = true;
            Object.assign(part, edge);
        }
        if (!resolved.text.startsWith(part.text)) part.text = resolved.text;
        if (part.confirmed && position === body.length && resolved.text === body) part.runs = [];
        else if (source === part) part.runs = runs;
        else if (runs !== source.runs && source.runs.length)
            part.runs = sliceRuns(part.runs, 0, source.runs[0].start).concat(runs);
        part.omitted = !server;
        part.row = resolved;
        part.position = position;
        if (!next.textCursor || next.textCursor.id === id)
            next.textCursor = { id, state: saved.replacement ? "live" : "history" };
    }
    return resolved.text === body ? server : resolved;
}

function omittedSiblings(next, before, covered, known, parts) {
    const cursor = next.textCursor;
    if (next.staleRows || next.pendingTurn || !cursor
            || (cursor.state !== "live" && !next.inheritedText?.has(cursor.id))) return;
    const owner = targetID(cursor.id);
    if (!owner) return;
    let first = before.length;
    while (first) {
        const row = before[first - 1];
        if (row.role !== "assistant" || row.archiveKey || targetID(row.id) !== owner
                || (!row.streaming && !row.completedStep && !next.inheritedText?.get(row.id)?.validated)) break;
        --first;
    }
    if (before.length - first < 2) return;
    const edge = textBoundary(before, first);
    if (!edge.after) return;
    const siblings = new Map();
    for (let i = first; i < before.length; ++i) {
        const row = before[i], current = next.messages[i];
        const closed = row.streaming && current?.completedStep && current.role === "assistant" && !current.archiveKey
            && current.id === row.id && current.turnUser === row.turnUser && current.text === row.text
            && sameStarter(current.answer?.starter, row.answer?.starter);
        if ((current === row || closed) && !covered.has(row.id) && !known.has(row.id)
                && !parts?.has(row.id) && !next.inheritedText?.has(row.id))
            siblings.set(current, Object.assign({}, edge));
        advanceBoundary(edge, row);
    }
    return siblings.size ? siblings : undefined;
}

function restoreInboxPart(next, history, known, links) {
    const { id, inbox: user, inboxParts } = next.textCursor;
    const server = links.context.get(id), answer = server?.answer;
    if (known.has(id) || links.slots?.has(id) || !answer?.persisted || answer.starter?.type !== "user"
            || answer.starter.id !== user) return;
    const local = historyMap(next.messages), row = local.get(id);
    if (local.get(user)?.inbox !== false || !inboxParts.has(id) || row?.role !== "assistant"
            || !row.streaming || row.archiveKey || row.reused || row.turnUser !== user || next.staleRows?.has(row)) return;
    const keys = [];
    for (const key of inboxParts) {
        if (key === id) break;
        if (local.has(key)) keys.length = 0;
        else keys.push(key);
    }
    if (!keys.length) return;
    const start = history.indexOf(server) - keys.length;
    if (start < 1 || keys.some((key, i) => known.has(key) || transcriptKey(history[start + i]) !== key))
        return;
    const part = next.inheritedText?.get(id) || streamPart(next.messages, true, next.messages.indexOf(row));
    if (!part.continuous || !matchesBoundary(part, textBoundary(history, start), links.aliases, links.notes))
        return;
    next.inheritedText = new Map(next.inheritedText);
    next.inheritedText.set(id, Object.assign({}, part, { after: keys[keys.length - 1] }));
    next.textCursor = Object.assign({}, next.textCursor);
    delete next.textCursor.inboxParts;
    if (next.pausedText?.id === id) delete next.pausedText;
}

function reconcileParts(next, tail, covered, known, links) {
    const parts = next.inheritedText, paused = next.pausedText, rows = next.messages;
    delete next.pausedText;
    delete next.inheritedText;
    const edge = textBoundary([], 0), predecessors = [], waiting = new Map(), notes = [];
    const out = [];
    function retainPath() {
        for (const part of predecessors) waiting.set(part.id, part);
        predecessors.length = 0;
    }
    function retainNote(entry, row) {
        links.anchors.delete(entry.after);
        links.notes.set(row.id, { anchor: entry.anchor, after: entry.after });
        const note = { user: entry.user, after: entry.after, hidden: entry.hidden, local: row.id };
        if (entry.prior && !covered.has(entry.after)) note.prior = entry.prior;
        if (entry.path) note.path = entry.path;
        if (entry.deferred) note.deferred = true;
        notes.push(note);
        retainPath();
        advanceBoundary(edge, row);
        out.push(row);
    }
    function restoreCompletions(row) {
        let entry = links.anchors.get(edge.after);
        while (!links.idle && entry?.local && entry.user === edge.user && (!row || entry.deferred)) {
            retainNote(entry, { id: entry.local, role: "note", text: "compacted", streaming: false });
            entry = links.anchors.get(edge.after);
        }
        if (entry?.id && entry.user === edge.user && !covered.has(entry.id)) {
            const note = { id: boundaryID(entry.id), role: "note", text: "compacted", streaming: false };
            consumeCompletion(links, entry, entry.id);
            if (links.saved) links.saved.restored = links.reserved;
            retainPath();
            advanceBoundary(edge, note);
            out.push(note);
        }
        return entry;
    }
    for (const row of rows) {
        const key = transcriptKey(row), server = covered.get(key);
        if (row.role !== "note" || links.locals.has(row.id)) restoreCompletions(row);
        if (row.role === "note" && row.text === "compacted") {
            const entry = links.anchors.get(edge.after);
            if (links.locals.has(row.id)) {
                if (entry?.local === row.id && entry.user === edge.user) {
                    retainNote(entry, row);
                    continue;
                }
                if (!links.idle || links.aliases.has(row.id) || links.locals.get(row.id) !== edge.user) continue;
            }
            if (server && isRawID(row.id) && entry && entry.user === edge.user
                    && (entry.id ? entry.id === key : !known.has(key))) {
                consumeCompletion(links, entry, key);
                advanceBoundary(edge, row);
                out.push(row);
                continue;
            }
            if (links.saved && server && edge.after && isRawID(row.id) && !known.has(key))
                links.saved.persisted.set(edge.after, { user: edge.user, id: key });
        }
        const active = row.role === "assistant" && matchesSlot(row, links.slots?.get(row.id));
        const cut = active && links.cuts?.get(row.id);
        const part = active && parts?.get(row.id);
        const sibling = links.siblings?.get(row);
        const claim = links.steps?.get(key);
        if (claim) {
            const { progress, path } = claim;
            const valid = path.keys[progress] === key && (progress
                ? edge.user === claim.user && edge.after === path.keys[progress - 1]
                : matchesBoundary(path.start, edge, links.aliases, links.notes));
            if (valid) {
                if (!progress) claim.path = { start: Object.assign({}, edge), keys: path.keys };
                ++claim.progress;
            } else {
                links.anchors.delete(claim.after);
                if (!server && !cut && !part && next.staleRows?.has(row)) continue;
            }
        }
        let resolved = row;
        if (sibling) {
            if (!matchesBoundary(sibling, edge, links.aliases, links.notes)) continue;
            advanceBoundary(edge, row);
            out.push(row);
            continue;
        } else if (cut) {
            resolved = resolveCut(next, cut, server, links, edge);
            if (!resolved) continue;
        } else if (part && typeof row.text === "string" && row.text.startsWith(part.text)) {
            const match = textMatch(part, server, edge, links, links.earlier);
            const same = part.continuous && match.same && (!!server || !!edge.after);
            const live = same && part.streaming && row.streaming;
            const offset = same ? undefined : links.validated.get(row.id);
            const source = offset === undefined ? part : Object.assign({}, part, { runs: sliceRuns(part.runs, offset) });
            if (!same && !match.partial && !source.runs?.length) {
                if (!server) continue;
                resolved = server;
            } else if (!live) {
                let prior;
                if (server && !row.streaming && offset === undefined && source.runs?.length)
                    prior = links.unchanged.has(row) ? receivedLength(source.runs) : links.receipts?.get(row.id);
                const result = resolveText(row, source, match, prior);
                resolved = server && !row.streaming && result.row.text === server.text ? server : result.row;
                if (match.partial && result.runs?.length)
                    waiting.set(row.id, Object.assign({}, source, { text: resolved.text, runs: result.runs, position: result.position }));
            }
            if (same) {
                predecessors.push(Object.assign({}, edge, { id: row.id, continuous: true, streaming: row.streaming,
                    text: server ? resolved.text : part.text, runs: server ? [] : part.runs,
                    position: server ? streamPosition(resolved) : part.position, validated: true }));
                if (!server) retainPath();
                advanceBoundary(edge, server || row);
                out.push(resolved);
                continue;
            }
        } else if (active && paused && server && row.id === paused.id
                && (server === tail || (paused.streaming && sameAssistant(tail, row.id)))
                && (matchesBoundary(paused, links.overlap || edge, links.aliases, links.notes)
                    || (paused.streaming && edge.note === "compacted" && edge.user && edge.user === paused.user
                        && paused.text.startsWith(server.text) && server.text.length))
                && paused.continuous && (paused.streaming || compatibleText(paused, server.text))) {
            const text = paused.streaming || paused.text.length > server.text.length ? paused.text : server.text;
            const base = links.pausedRow && longerReply(links.pausedRow, server) ? links.pausedRow : row;
            resolved = streamPrefix(base, text, paused.position ?? paused.text.length, !!paused.streaming);
        }
        predecessors.length = 0;
        const predecessor = server || (parts && links.context.get(key));
        const completion = !predecessor && !part && links.anchors.get(key);
        if (predecessor) advanceBoundary(edge, predecessor);
        else if (row.role === "user" && row.id === links.heldUser) advanceBoundary(edge, row);
        else if (claim && claim.path.keys[claim.progress - 1] === key) advanceBoundary(edge, row);
        else if (completion?.prior && matchesBoundary(completion.prior, edge, links.aliases, links.notes)) {
            completion.prior = Object.assign({}, edge);
            advanceBoundary(edge, row);
        } else if (completion?.prior && next.staleRows?.has(row)) continue;
        else edge.after = "";
        out.push(resolved);
    }
    const last = restoreCompletions(null);
    next.messages = historyRows(out);
    if (!next.pendingTurn)
        saveCompactions(next, notes, links.reserved || links.tail || (last && !last.local && last.user === edge.user ? last : null), links.deferred);
    if (paused && !covered.has(paused.id) && edge.after && matchesBoundary(paused, edge, links.aliases, links.notes)
            && (paused.continuous || !known.has(paused.id))) {
        next.pausedText = Object.assign({}, paused, edge);
        if (links.pausedRow) out.push(links.pausedRow);
        retainPath();
    }
    if (waiting.size) next.inheritedText = waiting;
}

function refreshText(next, history, covered, known, links, allowCursor) {
    const tail = history[history.length - 1];
    if (next.inheritedText || next.pausedText || next.compaction || links.cuts || links.siblings)
        reconcileParts(next, tail, covered, known, links);
    const cursor = next.textCursor;
    const row = next.messages[next.messages.length - 1];
    if (allowCursor && !next.pendingTurn && !next.pausedText
            && tail?.role === "assistant" && !tail.archiveKey && row?.role === "assistant" && !row.archiveKey
            && tail.id === row.id && cursor?.id !== tail.id
            && (cursor?.state !== "live" || (covered.get(cursor.id)?.role === "assistant"
                && !next.messages.some(m => m.streaming && !m.archiveKey && m.id === cursor.id)))) {
        next.textCursor = { id: tail.id, state: "history" };
        delete next.skippedText;
    }
}

function scopeParts(history, active, following, reservations, slots) {
    let rows = history, nextUserIndex = history.length;
    for (let i = history.length - 1; i >= 0; --i) {
        const m = history[i];
        if (m.role === "user") {
            const ids = reservations?.get(m.id);
            if (ids) for (const id of ids) {
                const slot = slots.get(id);
                slot.before = nextUserIndex < history.length ? following : "";
                slot.archive = slot.lastIndex > nextUserIndex;
                slot.missing = false;
                active.add(id);
            }
            nextUserIndex = i;
            following = m.id;
        }
        if (m.role !== "assistant") continue;
        if (following && active.has(m.id)) {
            if (rows === history) rows = historyRows(history.slice());
            rows[i] = archivedPart(m, following);
        } else if (slots?.has(m.id)) slots.get(m.id).lastIndex = i;
        active.add(m.id);
    }
    return rows;
}

function scopeHistory(history, start, next, unchanged, links, parts) {
    const aliases = links.aliases;
    const held = links.heldParts, active = new Set(held), paused = next.pausedText;
    const owner = history[start]?.id || "";
    for (let i = next.messages.length - 1; !held && i >= 0 && next.messages[i].role !== "user"; --i) {
        const m = next.messages[i];
        if (m.role === "assistant" && !m.archiveKey && paused?.id !== m.id
                && (!unchanged.has(m) || next.inheritedText?.has(m.id) || (!next.staleRows && m.turnUser === owner)))
            active.add(m.id);
    }
    if (!held && paused && (aliases.get(paused.user) || paused.user) === owner) active.add(paused.id);
    let reservations;
    function reserve(row, turn, returning) {
        if (!reservations) {
            reservations = new Map();
            links.slots = new Map();
        }
        if (!reservations.has(turn)) reservations.set(turn, []);
        reservations.get(turn).push(row.id);
        links.slots.set(row.id, { user: turn, row, returning, missing: true });
        active.delete(row.id);
    }
    parts?.forEach(part => {
        const turn = aliases.get(part.user) || part.user;
        if (part.hiddenTurn) {
            const row = part.row.turnUser === turn ? part.row : copyRow(part.row, { turnUser: turn });
            reserve(row, turn, true);
        } else if (!held && turn === owner) active.add(part.id);
    });
    const archived = new Set();
    for (const m of next.messages) {
        if (m.role !== "assistant") continue;
        if (m.archiveKey) {
            archived.add(m.id);
            continue;
        }
        if (held?.has(m.id) || links.slots?.has(m.id) || (!m.reused && !archived.has(m.id))) continue;
        const part = parts?.get(m.id) || next.inheritedText?.get(m.id);
        const user = part?.user || ((!next.staleRows || !unchanged.has(m)) && m.turnUser);
        const turn = aliases.get(user) || user;
        if (!turn || (!held && turn === owner)) continue;
        reserve(m, turn, false);
    }
    return scopeParts(history, active, links.heldUser || "", reservations, links.slots);
}

function historyMap(rows) {
    const index = new Map();
    for (const m of rows) index.set(transcriptKey(m), m);
    return index;
}

function cachedStarters(history, prior, overlap, stale, rawIDs) {
    const first = history[0], previous = prior.rows[overlap];
    if (first.role === "assistant" && !first.answer && stale) return null;
    if (first.answer && first.answer.starter !== "earlier"
            && (first.text !== previous.text || checkAnswer(first, previous) !== first)) return null;
    if (!history.some(row => row.answer?.starter === "earlier")) return history;
    const rows = history.slice();
    let starter, priorRun, run, last;
    for (let i = 0; i < rows.length; ++i) {
        const row = rows[i];
        if (row.answer?.starter !== "earlier") continue;
        const old = prior.rows[overlap + i];
        if (!old?.answer?.persisted || old.answer.starter === "earlier" || old.text !== row.text
                || (starter && !sameStarter(starter, old.answer.starter)))
            return null;
        if (stale && overlap + i + 1 === prior.length && !prior.cutAfter) return null;
        starter = old.answer.starter;
        priorRun = old.answer.run?.ids;
        run = row.answer.run?.ids;
        last = serverMessageID(row);
        rows[i] = bindAnswer(Object.assign({}, row), starter, true, row.answer.run);
    }
    if (!priorRun || !run || rawIDs?.has(starter.id)) return null;
    const end = run.indexOf(last), offset = priorRun.indexOf(last) - end;
    if (end < 0 || offset < 0) return null;
    for (let i = 0; i <= end; ++i)
        if (run[i] !== priorRun[offset + i]) return null;
    return rows;
}

function pendingUsers(rows, sessionID, cancelled) {
    if (!Array.isArray(rows)) return null;
    const users = new Map(), seen = new Set();
    for (const row of rows) {
        if (row?.sessionID !== sessionID || !isRawID(row.id) || seen.has(row.id) || !isObject(row.payload))
            return null;
        seen.add(row.id);
        if (row.type === "user") {
            if (typeof row.payload.text !== "string") return null;
            if (!cancelled.has(row.id)) users.set(row.id, row);
        } else if (!["synthetic", "compaction", "move"].includes(row.type)) return null;
    }
    return users;
}

function pendingReports(rows, attempt) {
    for (const item of rows) {
        const row = item.type === "synthetic" && reportRow(item.id, item.payload);
        if (row && !attempt.cancelled.has(row.id) && !attempt.reports.has(row.id)) attempt.reports.set(row.id, row);
        else if (!row && item.type !== "user") attempt.inert?.add(item.id);
    }
}

function unresolvedDeliveries(session, page, attempt) {
    const ids = [];
    for (const [id, event] of attempt.changes) {
        if (event.type !== "session.inbox.delivered" || page.rawIDs?.has(id) || attempt.inert?.has(id)) continue;
        if (attempt.reports?.has(id) || attempt.seen?.has(id) || attempt.inbox?.get(id)?.payload) continue;
        if (!session.messages.some(m => (m.role === "user" || m.role === "report") && m.id === id)) ids.push(id);
    }
    return ids.slice(-DELIVERY_READS);
}

function resolveDelivery(attempt, id, message) {
    if (!isObject(message) || message.id !== id || !attempt.changes.has(id) || attempt.cancelled.has(id)) return;
    if (message.type === "user" && typeof message.text === "string")
        attempt.inbox.set(id, { id, type: "user", payload: { text: message.text, files: message.files } });
    else if (message.type === "synthetic") {
        const row = reportRow(id, message);
        if (row) attempt.reports?.set(id, row);
    }
}

function recordRecovery(attempt, messages, event, part, ended) {
    const { type, data } = event;
    if (ended || type === "session.compaction.ended" || type === "session.compaction.failed")
        attempt.settle = true;
    if (ended) attempt.started = null;
    else if (type === "session.text.started")
        attempt.started = messages.some(row => row.id === part) ? null : { id: part, text: "", event };
    else if (type === "session.text.delta" && attempt.started?.id === part)
        attempt.started.text += data.delta;
    else if (type === "session.text.ended") {
        if (part === attempt.started?.id) attempt.started = null;
        if (typeof data.text === "string") attempt.changes.set(part, event);
    } else if (type === "session.inbox.delivered")
        attempt.changes.set(data.inboxID, event);
    else if (type === "session.inbox.cancelled") {
        attempt.cancelled?.add(data.inboxID);
        attempt.inbox?.delete(data.inboxID);
        attempt.reports?.delete(data.inboxID);
    } else if (type === "session.inbox.enqueued") {
        const row = isObject(data.item) && data.item.type === "synthetic" ? reportRow(data.inboxID, data.item.payload) : null;
        if (row) attempt.reports?.set(row.id, row);
        else if (data.item?.type !== "user") attempt.inert?.add(data.inboxID);
    } else if (type.startsWith("session.shell.")) {
        if (attempt.started && !attempt.changes.has(attempt.started.id))
            attempt.changes.set(attempt.started.id, attempt.started.event);
        attempt.changes.set(JSON.stringify([type, data.shell?.id]), event);
    } else if (type.startsWith("session.tool."))
        attempt.changes.set(JSON.stringify([type, data.assistantMessageID, data.id]), event);
    if (type === "session.reasoning.started" && isServerID(data.assistantMessageID))
        attempt.boundary = { owner: data.assistantMessageID, later: [] };
    else if (part && attempt.boundary && type !== "session.text.ended")
        attempt.boundary.later.push(part);
}

function inboxMessage(id, payload, prior) {
    const row = { id, text: payload?.text ?? prior.text, role: "user", streaming: false };
    const files = payload?.files;
    if (Array.isArray(files) && files.length) {
        row.attachments = files.length;
        row.fileTags = fileTags(files);
    } else if (prior?.fileTags?.length) {
        row.attachments = prior.attachments;
        row.fileTags = prior.fileTags;
    }
    return row;
}

function recoverTranscript(session, page, attempt) {
    const { inbox, changes, started: part } = attempt;
    const base = Object.assign({}, session);
    clearTextContinuity(base, true);
    base.messages = base.messages.filter(row => !row.inbox);
    let result = refreshHistory(base, page, base.messages, !base.pendingTurn, { terminalRow: base.terminalRow });
    if (result.autoAttempt?.text && page.runningAutoID)
        result.messages = withAutoFailure(result.messages, result.autoAttempt, Date.now());
    if (page.unfinished && (session.executing || isBusy(session.status)) && changes.get(page.unfinished)?.type !== "session.text.ended") {
        const closed = session.textCursor?.state === "closed" && session.textCursor.id === page.unfinished;
        const finished = session.messages.find(m => m.completedStep && !m.archiveKey && m.id === page.unfinished);
        result.messages = result.messages.map(row => {
            if (row.id !== page.unfinished || row.role !== "assistant" || row.archiveKey) return row;
            if (closed || (finished && row.text === finished.text)) return copyRow(row, { streaming: false, completedStep: true });
            const text = row.text || (part?.id === row.id ? part.text : "");
            return copyRow(row, { streaming: true, text });
        });
    }
    const known = new Set(result.messages.filter(row => row.role === "user" || row.role === "report").map(row => row.id));
    if (attempt.reports) {
        const waiting = new Map();
        attempt.reports.forEach((row, id) => {
            if (!changes.has(id) && !attempt.cancelled.has(id) && !known.has(id)) waiting.set(id, row);
        });
        if (waiting.size) result.reports = waiting;
        else delete result.reports;
    }
    let covered = page.earlier ? Array.from(changes.keys()).filter(id => known.has(id)).length : 0;
    for (const [id, event] of changes) {
        if (event.type === "session.text.started") {
            if (part?.event === event) restorePart();
            continue;
        }
        if (event.type.startsWith("session.shell.")) {
            result = shellEvent(result, event);
            continue;
        }
        if (event.type === "session.inbox.delivered") {
            if (known.has(id)) {
                if (covered) --covered;
                continue;
            }
            if (covered) continue;
            delete result.actionTurn;
            const report = attempt.reports?.get(id) || attempt.seen?.get(id);
            if (report) {
                result.messages = result.messages.concat(report);
                continue;
            }
            const payload = inbox.get(id)?.payload;
            const prior = !payload && session.messages.find(m => m.role === "user" && m.id === id);
            if (payload || prior)
                result.messages = result.messages.concat(inboxMessage(id, payload, prior));
            continue;
        }
        if (event.type.startsWith("session.tool.")) {
            const tool = result.messages.find(m => m.role === "tool" && m.messageID === event.data.assistantMessageID && m.id === event.data.id);
            if (tool ? tool.tool.state !== "running" || event.type === "session.tool.input.started" : covered)
                continue;
        } else {
            const at = result.messages.findIndex(row => row.role === "assistant" && row.id === id && !row.archiveKey);
            if (at >= 0) {
                result.messages = result.messages.slice();
                result.messages[at] = copyRow(result.messages[at], { text: event.data.text, streaming: false, completedStep: true });
                continue;
            }
            if (covered) continue;
        }
        const updated = reduceEvent(result, event, Date.now(), false);
        if (updated) result.messages = updated.messages;
    }
    function restorePart() {
        if (result.messages.some(m => m.id === part.id && !m.archiveKey)) return;
        result = reduceEvent(result, part.event, Date.now(), false);
        if (part.text)
            result = reduceEvent(result, { type: "session.text.delta", data: Object.assign({}, part.event.data, { delta: part.text }) }, Date.now(), false);
        const tail = result.messages[result.messages.length - 1];
        if (page.earlier && tail?.id === part.id && !changes.has(tail.turnUser))
            result.messages[result.messages.length - 1] = copyRow(tail, { turnUser: "" });
    }
    if (part && !changes.has(part.id)) restorePart();
    if (attempt.boundary) {
        const { owner, later } = attempt.boundary;
        const raw = Array.from(page.rawIDs || []), at = raw.indexOf(owner);
        const hidden = at >= 0 && !result.messages.some(m => !m.archiveKey && serverMessageID(m) === owner);
        const followed = part && targetID(part.id) === owner ? part.id : "";
        const kept = result.messages.filter(m => m.id === followed || (hidden && !(raw.indexOf(serverMessageID(m)) < at))).map(m => m.id);
        result.messages = closeSuperseded(result.messages, owner, "", 0, later.concat(kept));
    }
    const queued = [];
    for (const item of inbox.values()) {
        if (!known.has(item.id) && !changes.has(item.id)) {
            const row = inboxMessage(item.id, item.payload);
            row.inbox = true;
            queued.push(row);
        }
    }
    if (queued.length) {
        result.queuedAfter = promptPredecessor(result.messages, result.messages.length);
        result.messages = result.messages.concat(queued);
        if (result.terminalRow && queued.some(row => row.id === result.terminalPrompt))
            placeTerminal(result);
    }
    return result;
}

function refreshHistory(session, page, snapshot, confirmedIdle, options = {}) {
    const { live, replacement, parts, placed, terminalRow } = options;
    const settled = confirmedIdle || placed;
    const { clean, before } = historySnapshot(session, snapshot);
    const prior = clean.confirmed || [];
    let history = page.messages, earlier = page.earlier;
    const prompt = clean.pendingTurn?.prompt || clean.sentPrompt;
    const reuse = !replacement && !clean.pendingShellCuts && !page.cutRange && !clean.cutRange && !clean.refreshFailed && !page.walk?.invalid && !clean.walk?.invalid;
    let overlap = reuse && earlier && history.length && prior.rows ? prior.indexOf(historyKey(history[0])) : -1;
    if (overlap >= 0 && (prior.lastIndexOf(prior[overlap]) !== overlap ||
            (prompt && history[0].role === "assistant" && !history.some(row => row.role === "user")) ||
            !prior.slice(overlap).every((key, i) => history[i] && historyKey(history[i]) === key)))
        overlap = -1;
    const rawIDs = overlap >= 0 && page.evidence?.ids ? new Set(page.evidence.ids) : page.rawIDs;
    const bound = overlap >= 0 ? cachedStarters(history, prior, overlap, clean.staleRows, rawIDs) : null;
    if (!bound) overlap = -1;
    let disconnected = !!earlier && prior.length > 0 && overlap !== 0;
    let walk = page.walk;
    if (page.displayPrefix) {
        history = historyRows(page.displayPrefix.concat(history));
        earlier = "";
        walk = null;
        disconnected = false;
    } else if (overlap > 0) {
        const rows = prior.rows.slice(0, overlap);
        if (rows.length === overlap && rows.every((m, i) => historyKey(m) === prior[i]
                && (m.role !== "shell" || m.hasOutput)
                && !rawIDs?.has(serverMessageID(m)) && !rawIDs?.has(m.answer?.starter?.id))
                && serverMessageID(rows[overlap - 1]) !== serverMessageID(history[0])) {
            history = historyRows(rows.concat(bound));
            earlier = clean.earlier;
            walk = null;
            if (earlier && page.walk) {
                const blocked = new Set(clean.walk?.blocked || []);
                for (const id of clean.walk?.ids || []) blocked.add(id);
                for (const id of page.walk.ids) blocked.add(id);
                walk = { ids: [], blocked };
            }
            disconnected = false;
        }
    } else if (overlap === 0 && clean.earlier === "") {
        history = bound;
        earlier = "";
        walk = null;
    }
    const confirmed = confirmedRange(history);
    const next = Object.assign({}, clean, { confirmed, earlier });
    const observed = terminalRow?.autoFailure || clean.autoAttempt;
    let attempt = observed;
    if (page.runningAutoID && !terminalRow && !observed?.id)
        attempt = next.autoAttempt = Object.assign({}, observed, { id: page.runningAutoID });
    const projected = attempt?.text && hasAutoFailure(history, attempt);
    const busy = !confirmedIdle && (clean.executing || clean.provisional || isBusy(clean.status));
    const splits = next.inheritedText;
    if (page.actionTurn && !replacement && (!clean.pendingTurn
            || page.messages.some(m => m.role === "user" && m.id === clean.pendingTurn.prompt)))
        next.actionTurn = page.actionTurn;
    else
        delete next.actionTurn;
    if (confirmedIdle) {
        delete next.pausedText;
        delete next.inheritedText;
        if (next.pendingTurn) delete next.compaction;
        delete next.pendingTurn;
        delete next.queuedAfter;
        delete next.sentPrompt;
    } else if (!replacement && !clean.staleRows && clean.textCursor
            && (clean.messages === before || clean.textCursor.state === "live")
            && clean.textCursor.state !== "closed" && !parts?.has(clean.textCursor.id) && !page.resolved?.has(clean.textCursor.id)) {
        next.pausedText = pauseTranscript(clean, true, before).pausedText;
    }
    if (parts?.size) {
        if (parts.has(next.pausedText?.id)) delete next.pausedText;
        const inherited = filterInherited(next.inheritedText, part => parts.has(part.id));
        if (inherited) next.inheritedText = inherited;
        else delete next.inheritedText;
    }
    if (!settled || clean.messages !== before || clean.compaction || parts?.size || (busy && clean.pausedText)
            || (!replacement && clean.messages.some(m => m.queuedAtStop && m.inbox))) {
        const known = new Set(prior), unchanged = new Set(before), local = [];
        const offset = history.length - page.messages.length;
        const turn = pageTurn(page, replacement), owner = turn.owner;
        const outstanding = new Set(), links = historyLinks(next, turn, before, known, parts, confirmedIdle && !replacement);
        if (!confirmedIdle && prompt === owner && isServerID(prompt)) next.sentPrompt = prompt;
        else if (turn.follows(next.sentPrompt)) delete next.sentPrompt;
        const hold = !replacement && isServerID(next.pendingTurn?.prompt || next.sentPrompt)
            && (!clean.staleRows || clean.executing || next.sentPrompt === prompt || next.pendingTurn?.observed)
            && !history.some(m => m.role === "user" && m.id === prompt);
        if (hold) {
            delete next.actionTurn;
            const active = new Set();
            let inside = false;
            for (const m of clean.messages) {
                if (m.role === "user") inside = m.id === prompt;
                if (!inside || (m.role !== "user" && m.role !== "assistant" && m.role !== "tool")) continue;
                outstanding.add(m);
                if (m.role === "assistant") active.add(m.id);
            }
            links.heldUser = prompt;
            links.heldParts = active;
            if (!owner && earlier) history = history.filter(m => m.role !== "assistant" || !active.has(m.id));
            if (reuse && !owner && earlier && page.messages.length && !history.length && prior.rows) {
                const at = prior.indexOf(prompt);
                for (let i = 0; i < at; ++i) outstanding.add(prior.rows[i]);
            }
        }
        if (next.queuedAfter && !next.queuedAfter.assistant && (hold || (prompt && prompt === owner)))
            next.queuedAfter = promptPredecessor(history, hold ? history.length : turn.start + offset) || next.queuedAfter;
        history = scopeHistory(history, turn.start >= 0 ? turn.start + offset : -1, next, unchanged, links, parts);
        const covered = historyMap(history);
        retireQueued(next, id => known.has(id) || covered.has(id));
        const current = offset ? history.slice(offset) : history;
        links.earlier = page.earlier;
        links.context = covered;
        links.unchanged = unchanged;
        links.receipts = options.receipts;
        const cursor = next.textCursor;
        if (busy && reuse && cursor?.state === "live" && cursor.inboxParts
                && !parts?.has(cursor.id) && !page.resolved?.has(cursor.id))
            restoreInboxPart(next, current, known, links);
        if (busy && !replacement && !disconnected) {
            links.siblings = omittedSiblings(next, before, covered, known, parts);
            const tail = next.messages[next.messages.length - 1];
            if (next.pausedText && next.pausedText.id === tail?.id && links.siblings?.has(tail)) delete next.pausedText;
        }
        if (offset && next.pausedText?.streaming && current[0]?.role === "assistant"
                && next.pausedText.id === current[0].id && !current[0].archiveKey)
            links.overlap = textBoundary(history, offset);
        prepareCuts(page, history, offset, links, options, splits, busy);
        function stage(cut) {
            if (outstanding.has(cut.row)) return;
            outstanding.add(cut.row);
            local.push(cut.row);
        }
        let priorOwners;
        function previouslyCovered(m) {
            if (!known.has(historyKey(m))) return false;
            if (!m.turnUser || !prior.rows || (!m.reused && m.turnUser !== owner && !links.slots?.has(m.id))) return true;
            if (!priorOwners) {
                priorOwners = new Map();
                ownedKeys(prior.rows).forEach((key, i) => priorOwners.set(key, prior.rows[i]));
            }
            const server = priorOwners.get(ownedKey(m, m.turnUser));
            return !!server && !longerReply(m, server);
        }
        const holdInbox = hold || (busy && clean.executing), stopped = [];
        let needsUserAnchor = false;
        for (let m of clean.messages) {
            const diagnostic = observed && m.autoFailure === observed;
            if (m === terminalRow || (projected && diagnostic)) continue;
            if (diagnostic && !replacement) {
                if (attempt !== observed) m = Object.assign({}, m, { autoFailure: attempt });
                outstanding.add(m);
            }
            if (m.archiveKey && !covered.has(m.archiveKey) && known.has(m.id) && !m.turnUser) continue;
            if (m.archiveKey && m.reused && !covered.has(userKey(m.turnUser))) continue;
            const slot = m.role === "assistant" && !m.archiveKey && links.slots?.get(m.id);
            if (slot?.missing) continue;
            const cut = m.role === "assistant" && !m.archiveKey && links.cuts?.get(m.id);
            if (cut) {
                if (m.turnUser && !cut.part.hiddenTurn) cut.local = m;
                stage(cut);
                continue;
            }
            const key = transcriptKey(m);
            if (m.role === "user" && !replacement && (needsUserAnchor || (m.inbox && (holdInbox || m.queuedAtStop)))) {
                if (covered.has(key)) {
                    local.push(covered.get(key));
                    needsUserAnchor = false;
                    continue;
                }
                if (m.inbox && !known.has(key)) {
                    if (confirmedIdle && m.queuedAtStop && earlier && !owner && m.id === clean.terminalPrompt) continue;
                    outstanding.add(m);
                    if (confirmedIdle && m.queuedAtStop) {
                        stopped.push(m);
                        continue;
                    }
                    needsUserAnchor = true;
                }
            }
            if (!confirmedIdle && (m.role === "assistant" && !m.archiveKey && (next.inheritedText?.has(m.id)
                    || (m.streaming && next.pendingTurn?.continuing?.id === m.id)
                    || (m.streaming && next.queuedAfter?.assistant && serverMessageID(m) === next.queuedAfter.assistant))
                    || m.role === "note" && links.locals.has(m.id)
                    || !covered.has(key) && (links.anchors.get(key)?.prior || links.steps?.has(key)))) outstanding.add(m);
            const paused = !slot && m === clean.messages[clean.messages.length - 1] && m.role === "assistant"
                && !m.archiveKey && next.pausedText?.id === m.id;
            if (paused && m.reused) links.pausedRow = m;
            const keep = !paused && (clean.staleRows ? !clean.staleRows.has(m)
                : (replacement && !settled && m.streaming) || covered.has(key) || !unchanged.has(m) || (!disconnected && !previouslyCovered(m)));
            if (keep || outstanding.has(m)) {
                if (slot?.archive) {
                    const row = archivedPart(m, slot.before);
                    if (outstanding.has(m)) outstanding.add(row);
                    local.push(row);
                } else local.push(m);
            } else if ((next.inheritedText || next.compaction) && covered.has(key))
                local.push(covered.get(key));
        }
        links.cuts?.forEach(stage);
        for (const m of stopped) local.push(m);
        next.messages = mergeHistory(local, history, !replacement && (live || clean.executing || isBusy(clean.status)), before, settled, outstanding, links.slots);
        refreshText(next, current, offset ? historyMap(current) : covered, known, links, !confirmedIdle && !replacement);
        for (let i = 0; i < next.messages.length; ++i) {
            const row = next.messages[i];
            if (!row.answer && !row.reused) continue;
            const server = covered.get(transcriptKey(row));
            const checked = row.reused && server?.text === row.text ? server : checkAnswer(row, server);
            if (checked !== row) next.messages[i] = checked;
        }
    } else next.messages = scopeParts(history, new Set(), "");
    if (busy && !clean.refreshFailed && page.unfinished && (!replacement || clean.skippedText)) {
        const index = beforeShells(next.messages) - 1;
        const tail = next.messages[index];
        const previous = clean.messages.find(row => row.id === page.unfinished && !row.archiveKey);
        const server = page.messages[beforeShells(page.messages) - 1];
        const frozen = previous?.streaming && (!clean.textCursor || clean.skippedText);
        const corrected = frozen && (!previous.text.startsWith(server.text)
            || (previous.answer?.starter && server.answer?.starter && !sameStarter(previous.answer.starter, server.answer.starter)));
        const resumed = (clean.skippedText && clean.textCursor?.id === page.unfinished)
            || (clean.staleRows && (previous || (!clean.textCursor && !clean.pausedText)));
        if (tail?.id === page.unfinished && !tail.completedStep && !previous?.completedStep
                && (corrected || ((frozen || resumed) && !tail.streaming))) {
            next.messages = next.messages.slice();
            next.messages[index] = copyRow(corrected ? server : tail, { streaming: true });
        }
    }
    if (confirmedIdle && !replacement && clean.messages.some(row => row.inbox)) {
        const known = new Set(next.messages.filter(row => row.role === "user").map(row => row.id));
        const queued = clean.messages.filter(row => row.inbox && !known.has(row.id));
        if (queued.length)
            next.messages = next.messages.concat(queued);
    }
    if (earlier && walk) next.walk = walk;
    else delete next.walk;
    if (earlier && page.cutRange)
        next.cutRange = page.cutRange;
    else
        delete next.cutRange;
    delete next.acknowledged;
    delete next.deferredInbox;
    delete next.staleRows;
    delete next.refreshFailed;
    if (projected && terminalRow?.autoFailure) return retireTerminal(next, true);
    const idleID = next.terminalIdleID || page.lastInterruption;
    if (confirmedIdle && !replacement && terminalRow?.role === "note" && idleID && page.evidence?.seen) {
        const order = page.evidence.seen, at = order.get(idleID);
        const user = textBoundary(page.messages, page.messages.length).user;
        const beforeWindow = next.terminalIdleID && at === undefined && page.earlier && !page.cutRange;
        if (user && (beforeWindow || (at !== undefined && order.get(user) > at)))
            return retireTerminal(next, true);
        if (!user && at !== undefined) next.terminalIdleID = idleID;
    }
    return terminalRow ? placeTerminal(next, options.deliveries) : next;
}

function olderRows(session, page) {
    const confirmed = new Set(session.confirmed || []);
    const edge = textBoundary(page.messages, page.messages.length).user;
    const known = new Set(ownedKeys(session.confirmed?.rows || [], edge));
    const keys = ownedKeys(page.messages);
    return page.messages.filter((row, i) => !confirmed.has(historyKey(row)) ||
        (row.role === "assistant" && session.confirmed?.rows && !known.has(row.id) && !known.has(keys[i])));
}

function prependPage(session, page, snapshot, starter = page.tailStarter, parts, receipts) {
    if (!page.evidence && page.messages.length && page.messages.every((row, i) =>
            historyKey(row) === session.confirmed?.[i] && row.text === session.confirmed.rows?.[i]?.text))
        return Object.assign({}, session, { loadingEarlier: false, earlier: page.earlier, walk: page.walk });
    const bindings = new Map();
    const loaded = session.confirmed?.rows?.map(row => {
        if (row.answer?.starter !== "earlier" || starter === "earlier") return row;
        const bound = bindAnswer(Object.assign({}, row), starter, row.answer.persisted, row.answer.run);
        bindings.set(row.id, bound);
        return bound;
    });
    let returning = false;
    if (loaded && parts?.size) {
        const users = new Set(page.messages.filter(m => m.role === "user").map(m => m.id));
        parts.forEach(part => {
            if (part.hiddenTurn && users.has(part.acknowledged || part.user)) returning = true;
        });
    }
    const held = (session.pendingTurn?.prompt || session.sentPrompt) && loaded?.some(m => m.role === "assistant")
        && !loaded.some(m => m.role === "user");
    if (returning || held) {
        const messages = historyRows(olderRows(session, page).concat(loaded));
        const next = refreshHistory(session, Object.assign({}, page, { messages, actionTurn: null }), snapshot, false,
            { parts, receipts, terminalRow: session.terminalRow });
        next.loadingEarlier = false;
        return next;
    }
    const { clean, before } = historySnapshot(session, snapshot);
    const rows = olderRows(clean, page);
    const keys = new Set(rows.map(historyKey)), active = new Set(), known = new Set(clean.confirmed);
    if (!page.evidence && loaded) {
        for (let i = 0; i < rows.length; ++i) {
            const row = rows[i], owner = row.answer?.starter;
            if (row.role === "assistant" && known.has(row.id) && owner?.type === "user")
                rows[i] = bindAnswer(Object.assign({}, row), { id: owner.id, displayOnly: true });
        }
    }
    const owners = new Set(ownedKeys(rows));
    const unchanged = new Set(before);
    const changes = new Map();
    let following = "";
    const tail = clean.messages.filter(m => {
        if (!following && m.role === "user") following = m.id;
        const key = transcriptKey(m);
        if (!keys.has(key)) return true;
        if (m.role === "assistant" && (known.has(key) || m.turnUser && !owners.has(ownedKey(m, m.turnUser)))) {
            active.add(key);
            return true;
        }
        if (!unchanged.has(m)) changes.set(key, m);
        return false;
    });
    const older = scopeParts(rows, active, following);
    let joined = false;
    for (let i = 0; i < tail.length; ++i) {
        const row = tail[i], bound = bindings.get(row.id);
        if (row.answer?.starter !== "earlier" || !bound || row.text !== bound.text) continue;
        if (!starter && !page.evidence && active.has(row.id) && page.tailStarter?.type === "user")
            tail[i] = bindAnswer(Object.assign({}, row), { id: page.tailStarter.id, displayOnly: true });
        else
            tail[i] = row.answer.persisted ? bound : bindAnswer(Object.assign({}, row), starter, false, row.answer.run);
        joined = true;
    }
    const messages = rows.length ? historyRows(older.map(m => checkAnswer(changes.get(transcriptKey(m)) || m, m)).concat(tail))
        : joined ? historyRows(tail) : clean.messages;
    const confirmed = !loaded && clean.confirmed?.length ? rows.map(historyKey).concat(clean.confirmed) : confirmedRange(rows.concat(loaded || []));
    const next = Object.assign({}, clean, { messages, confirmed, earlier: page.earlier, loadingEarlier: false });
    retireQueued(next, id => keys.has(id));
    if (page.earlier && page.walk) next.walk = page.walk;
    else delete next.walk;
    if (page.earlier && page.cutRange)
        next.cutRange = page.cutRange;
    else
        delete next.cutRange;
    if (next.terminalRow?.role === "note" && !loaded?.length && page.lastInterruption && page.evidence?.seen) {
        const order = page.evidence.seen;
        const user = textBoundary(rows, rows.length).user;
        if (order.get(user) > order.get(next.terminalIdleID || page.lastInterruption))
            return retireTerminal(next, false);
    }
    return next.terminalRow ? placeTerminal(next) : next;
}

function prependHistory(local, earlier) {
    if (!earlier.length) return local;
    const seen = Object.create(null);
    local.forEach(function (m) { seen[transcriptKey(m)] = true; });
    const added = earlier.filter(function (m) {
        const key = transcriptKey(m);
        if (seen[key]) return false;
        seen[key] = true;
        return true;
    });
    return added.length ? historyRows(added.concat(local)) : local;
}

function forgetTranscript(session) {
    const next = Object.assign({}, session, { messages: [] });
    delete next.thoughts;
    delete next.thoughtFinished;
    delete next.interruptedInbox;
    delete next.terminalRow;
    delete next.terminalPrompt;
    delete next.terminalIdleID;
    delete next.earlier;
    delete next.loadingEarlier;
    delete next.confirmed;
    delete next.cutRange;
    delete next.walk;
    delete next.staleRows;
    delete next.refreshFailed;
    clearTextContinuity(next);
    delete next.rewound;
    return next;
}

function evictTranscripts(sessions, activeKey, sending) {
    let room = 3;
    const candidates = [];
    sessions.forEach(function (s, i) {
        if (s.key === activeKey) room--;
        else if (s.messages.length) {
            retireTextGenerations(s);
            if ((!s.sessionID && isBusy(s.status)) || sending?.[s.sessionID]) room--;
            else candidates.push(i);
        }
    });
    if (room < 1 && sessions.some(s => !s.sessionID && isBusy(s.status) && s.messages.length))
        room = 1;
    if (candidates.length <= Math.max(0, room)) return sessions;
    const busy = s => Number(!!(s.executing || s.provisional || isBusy(s.status)));
    candidates.sort((a, b) => busy(sessions[b]) - busy(sessions[a]) || (sessions[b].lastViewed || 0) - (sessions[a].lastViewed || 0));
    const out = sessions.slice();
    for (let j = Math.max(0, room); j < candidates.length; ++j) {
        const i = candidates[j];
        out[i] = forgetTranscript(sessions[i]);
    }
    return out;
}

function usableModel(m) {
    return isObject(m) && (m.type === undefined || m.type === "chat") && m.enabled !== false;
}

function variantIDs(m) {
    return Array.isArray(m.variants) ? m.variants.map(function (v) { return v.id; }) : [];
}

function groupModels(apiModels, providers) {
    const names = {};
    (Array.isArray(providers) ? providers : []).forEach(function (p) { names[p.id] = p.name; });
    const groups = [], byProvider = {};
    (Array.isArray(apiModels) ? apiModels : []).filter(usableModel).forEach(function (m) {
        if (m.status === "deprecated") return;
        let group = byProvider[m.providerID];
        if (!group) {
            group = byProvider[m.providerID] = { providerID: m.providerID, name: names[m.providerID] || m.providerID, models: [] };
            groups.push(group);
        }
        group.models.push({
            ref: m.providerID + "/" + m.id,
            name: m.name || m.id,
            context: isObject(m.limit) && m.limit.context ? m.limit.context : 0,
            variants: variantIDs(m),
        });
    });
    return groups;
}

function resolveModel(wanted, apiModels, serverDefault) {
    const ref = parseModelRef(wanted);
    const models = Array.isArray(apiModels) ? apiModels.filter(usableModel) : [];
    for (let i = 0; ref && i < models.length; ++i) {
        const m = models[i];
        if (m.providerID !== ref.providerID || m.id !== ref.id) continue;
        if (ref.variant && variantIDs(m).indexOf(ref.variant) < 0) delete ref.variant;
        return formatModelRef(ref);
    }
    return formatModelRef(serverDefault);
}

function recentDirs(projects, limit) {
    if (!Array.isArray(projects)) return [];
    return projects.filter(function (p) {
        return isObject(p) && typeof p.canonical === "string" && p.canonical !== "/tmp" && p.canonical.indexOf("/tmp/") !== 0;
    }).map(function (p) {
        return { directory: p.canonical, vcs: !!p.vcs, active: isObject(p.time) && p.time.active ? p.time.active : 0 };
    }).sort(function (a, b) { return b.active - a.active; }).slice(0, limit);
}

function groupSessions(sessions, home) {
    const groups = [], byDir = {};
    (Array.isArray(sessions) ? sessions : []).forEach(function (s, i) {
        const dir = s && typeof s.directory === "string" ? s.directory : "";
        let group = byDir[dir];
        if (!group) {
            const label = !dir ? "…" : dir === home ? "~" : dir.slice(dir.lastIndexOf("/") + 1) || "/";
            group = byDir[dir] = { directory: dir, label: label, indexes: [] };
            groups.push(group);
        }
        group.indexes.push(i);
    });
    return groups;
}

function normalizeDir(input, home) {
    let path = typeof input === "string" ? input.trim() : "";
    if (!path) return { ok: false, error: "Enter a directory" };
    if (path === "~" || path.indexOf("~/") === 0) path = home + path.slice(1);
    if (path.charAt(0) !== "/") return { ok: false, error: "Use an absolute path or ~" };
    path = path.replace(/\/{2,}/g, "/").replace(/\/+$/, "");
    return { ok: true, path: path || "/" };
}

function shortDir(path, home) {
    if (!home || typeof path !== "string") return path || "";
    if (path === home) return "~";
    return path.indexOf(home + "/") === 0 ? "~" + path.slice(home.length) : path;
}

function sessionLabel(session) {
    return session && session.title ? session.title : "New session";
}

function tokenLabel(n) {
    if (n < 1000) return String(Math.round(n));
    const mega = n >= 999950;
    const text = (n / (mega ? 1e6 : 1e3)).toFixed(1).replace(/\.0$/, "");
    return text + (mega ? "M" : "k");
}

function contextSummary(usage) {
    const used = usage && usage.measured > 0 ? usage.measured : 0;
    const limit = usage && usage.limit > 0 ? usage.limit : 0;
    const trigger = usage && usage.trigger > 0 ? usage.trigger : 0;
    const fraction = limit ? Math.min(1, used / limit) : 0;
    return {
        used: used,
        limit: limit,
        fraction: fraction,
        level: !limit ? "ok" : trigger && used >= trigger ? "hot" : fraction >= 0.6 ? "warn" : "ok",
        segments: limit && used > 0 ? Math.max(1, Math.round(fraction * METER_SEGMENTS)) : 0,
        label: !usage ? "" : limit ? tokenLabel(used) + " / " + tokenLabel(limit) : tokenLabel(used),
    };
}

function parseTab(entry, seen) {
    if (!isObject(entry)) return null;
    if (typeof entry.sessionID === "string" && entry.sessionID) {
        if (seen[entry.sessionID] || entry.sessionID.indexOf("ses") !== 0) return null;
        seen[entry.sessionID] = true;
        return { sessionID: entry.sessionID };
    }
    const draft = entry.draft;
    if (!isObject(draft) || !validCwd(draft.directory)) return null;
    return { draft: { directory: draft.directory, model: typeof draft.model === "string" ? draft.model : "" } };
}

function validCwd(path) {
    return typeof path === "string" && path.startsWith("/") && !path.includes("\0");
}

function parseState(text, strictLegacy) {
    let raw;
    try {
        raw = JSON.parse(text);
    } catch (e) {
        return null;
    }
    if (!isObject(raw)) return null;
    if (raw.version === 2) {
        if (!isObject(raw.cwd) || !Object.keys(raw.cwd).every(path =>
            validCwd(path) && Number.isSafeInteger(raw.cwd[path]) && raw.cwd[path] >= 0)) return null;
        return { version: 2, cwd: raw.cwd };
    }
    if (raw.version !== 1 || !Array.isArray(raw.tabs)) return null;
    const seen = {}, tabs = [];
    let active = 0;
    raw.tabs.forEach(function (entry, i) {
        const tab = parseTab(entry, seen);
        if (!tab) return;
        if (i === raw.active) active = tabs.length;
        tabs.push(tab);
    });
    if (strictLegacy && tabs.length !== raw.tabs.length) return null;
    return { active: active, detached: raw.detached === true, pinned: raw.pinned !== false, tabs: tabs };
}

function migrateCwds(legacy, metadata, now) {
    const cwd = {};
    legacy.tabs.forEach((tab, index) => {
        const info = metadata[tab.sessionID];
        if (tab.sessionID && (!validActivity(info, tab.sessionID) || info.parentID != null)) return;
        const path = tab.draft ? tab.draft.directory : info.location?.directory;
        if (validCwd(path)) cwd[path] = index === legacy.active ? now : cwd[path] || 0;
    });
    return cwd;
}

function serializeState(cwd) {
    return JSON.stringify({ version: 2, cwd });
}

function stateCommand(path, next, expected) {
    return ["sh", "-ec", `
        umask 077
        mkdir -p "$(dirname "$1")"
        exec 9>>"$1.lock"
        flock -x 9
        test ! -L "$1"
        if test -n "$3"; then
            test -f "$1"
            printf %s "$3" | cmp -s - "$1"
            if test "$4" = legacy; then
                ln "$1" "$1.v1.bak" || cmp -s "$1" "$1.v1.bak"
            fi
        else
            test ! -e "$1"
        fi
        tmp=$(mktemp "$1.XXXXXX")
        trap 'rm -f "$tmp"' EXIT
        printf %s "$2" > "$tmp"
        mv -f "$tmp" "$1"
    `, "sh", path, next, expected, parseState(expected)?.tabs ? "legacy" : "current"];
}

function isRawID(id) {
    return typeof id === "string" && id.startsWith("msg_");
}

function isServerID(id) {
    return isRawID(id) && !id.includes(":");
}

function hasMessageID(record) {
    return ["user", "synthetic", "shell", "compaction"].includes(record?.type) ? isRawID(record.id) : isServerID(record?.id);
}

function serverMessageID(message) {
    if (!isObject(message) || typeof message.id !== "string") return "";
    if (message.role === "tool") return isServerID(message.messageID) ? message.messageID : "";
    if (["user", "note", "error", "report", "shell"].includes(message.role)) return isRawID(message.id) ? message.id : "";
    return message.role === "assistant" ? targetID(message.id) : "";
}

function messageIndex(messages, id) {
    if (!Array.isArray(messages) || typeof id !== "string" || !id) return -1;
    let raw = -1, matches = 0;
    for (let i = 0; i < messages.length; ++i) {
        if (transcriptKey(messages[i]) === id) return i;
        if (messages[i].role !== "user" && messages[i].role !== "note" && messages[i].role !== "error" && messages[i].id === id) {
            raw = i;
            matches++;
        }
    }
    return matches === 1 ? raw : -1;
}

function copySource(message) {
    if (!isObject(message)) return "";
    if (message.role !== "tool") return typeof message.text === "string" ? message.text : "";
    const name = message.tool && message.tool.name ? message.tool.name : message.text || "";
    const summary = message.tool && message.tool.summary ? message.tool.summary : "";
    return !summary || summary === name ? name : summary.indexOf(name) === 0 ? summary : name + " \u00b7 " + summary;
}

function targetID(renderedID) {
    if (!isRawID(renderedID)) return "";
    const cut = renderedID.indexOf(":");
    if (cut < 0) return renderedID;
    const ordinal = renderedID.slice(cut + 1);
    return /^(0|[1-9]\d*)$/.test(ordinal) && Number.isSafeInteger(Number(ordinal)) ? renderedID.slice(0, cut) : "";
}

function menuSelection(messages, key) {
    if (!Array.isArray(messages) || !key) return null;
    let context = null, selected = null;
    for (const message of messages) {
        if (message.role === "user") context = message;
        if (transcriptKey(message) !== key) continue;
        if (selected) return null;
        const starter = message.answer?.starter;
        const prompt = message.role !== "assistant" ? message
            : starter?.type === "user" && context?.id === starter.id ? context : null;
        selected = { message, prompt, context: message.role === "assistant" ? context : null };
    }
    return selected;
}

function actionSelection(messages, key, selected = menuSelection(messages, key)) {
    if (!selected) return null;
    const { message, prompt } = selected;
    if (message.streaming || message.inbox || !serverMessageID(message) || typeof message.text !== "string") return null;
    const starter = message.role === "user"
        ? { type: "user", id: message.id, text: message.text, attachments: message.attachments || 0 }
        : message.answer?.starter;
    if (starter?.displayOnly || !hasMessageID(starter) || typeof starter.text !== "string") return null;
    if (starter.type === "user") {
        if (prompt?.role !== "user" || prompt.id !== starter.id || typeof prompt.text !== "string"
                || prompt.text !== starter.text || (prompt.attachments || 0) !== starter.attachments) return null;
    } else if (starter.type !== "synthetic" || message.role !== "assistant") return null;
    let owners = 0;
    for (const row of messages) {
        if (row.role === "user" && row.id === starter.id && (starter.type !== "user" || ++owners > 1)) return null;
        if (row !== message && row.role === message.role && row.id === message.id
                && (row.answer?.starter?.displayOnly || !hasMessageID(row.answer?.starter) || row.answer.starter.id === starter.id)) return null;
    }
    return { key, role: message.role, id: message.id, text: message.text, promptType: starter.type,
        promptID: starter.id, promptText: starter.text, attachments: starter.attachments };
}

function sameAction(messages, selected) {
    const now = actionSelection(messages, selected.key);
    return !!now && Object.keys(selected).every(key => now[key] === selected[key]);
}

function matchesPrompt(selected, prompt) {
    const starter = rawStarter(prompt);
    return !!starter && starter.type === selected.promptType && starter.id === selected.promptID
        && starter.text === selected.promptText && starter.attachments === selected.attachments;
}

function matchesSelection(selected, message, prompt) {
    if (message.type !== selected.role || !matchesPrompt(selected, prompt)) return false;
    if (message.type === "user") return message.id === selected.id;
    if (message.type !== "assistant" || !Array.isArray(message.content)) return false;
    let ordinal = 0;
    for (const part of message.content) {
        if (part?.type === "text" && message.id + ":" + ordinal++ === selected.id)
            return part.text === selected.text;
    }
    return false;
}

function isSessionSwitch(type) {
    return type === "model-switched" || type === "agent-switched" || type === "location-switched";
}

function continuesReply(type) {
    return type === "assistant" || isSessionSwitch(type);
}

function replyStart(history, at) {
    if (history[at]?.type === "assistant")
        while (at >= 0 && continuesReply(history[at]?.type)) --at;
    return at;
}

function conflictsWithRead(load, selected, seen) {
    const target = serverMessageID(selected);
    if (load.unverified || load.skipped?.has(target) || load.skipped?.has(selected.promptID)) return true;
    if (!load.prefix) return false;
    for (let i = seen.size; i < load.prefix.length; ++i) {
        const record = load.prefix[i], id = record?.id;
        if (!hasMessageID(record) || seen.has(id) || typeof record.type !== "string" || !record.type.trim()) return true;
        seen.add(id);
        if (id === selected.promptID && !matchesPrompt(selected, record)) return true;
        if (id === target && !matchesSelection(selected, record, load.prefix[replyStart(load.prefix, i)])) return true;
    }
    return false;
}

function fileTags(files) {
    let image = 0, file = 0;
    return files.map(f => {
        const name = typeof f?.name === "string" ? f.name : "";
        const picture = f?.mime ? /^image\//.test(f.mime) : /^data:image\//i.test(f?.uri)
            || /\.(png|jpe?g|gif|webp|bmp|avif|svg|tiff?|heic)$/i.test(name);
        const label = picture ? "[Image " + (++image) + "]" : "[File " + (++file) + "]";
        const m = f?.mention;
        return {name, label, start:m?.start, end:m?.end, token:m?.text};
    });
}

function formInfo(form, origin) {
    const info = { id: form.id, sessionID: origin, title: form.title || "" };
    if (Array.isArray(form.fields)) info.fields = form.fields;
    return info;
}

function attachmentCount(msg) {
    let n = 0;
    ["files", "agents", "skills"].forEach(function (key) { if (Array.isArray(msg[key])) n += msg[key].length; });
    return n;
}

function actionPlan(history, target, kind, selected) {
    const fail = function (error, gone) { return { ok: false, error: error, gone: !!gone }; };
    if (!isRawID(target)) return fail("The message has not reached the server yet");
    let at = -1;
    const seen = Object.create(null);
    for (let i = 0; Array.isArray(history) && i < history.length; ++i) {
        const msg = history[i];
        if (!isObject(msg) || !hasMessageID(msg) || seen[msg.id])
            return fail("The conversation changed; try again");
        seen[msg.id] = true;
        if (msg.id === target) at = i;
    }
    if (at < 0) return fail("That message is no longer in the conversation", true);
    const type = function (i) { return isObject(history[i]) && typeof history[i].type === "string" ? history[i].type : ""; };
    const start = replyStart(history, at);
    const confirm = function (plan) {
        if (!selected || matchesSelection(selected, history[at], history[start])) return plan;
        return fail("Could not confirm the selected message and its prompt. Check the conversation and try again.");
    };
    if (kind === "fork") {
        if (type(at) !== "user" && type(at) !== "assistant") return fail("This message cannot be forked from");
        return confirm({ ok: true, before: at + 1 < history.length ? history[at + 1].id : "" });
    }
    if (kind !== "edit" && kind !== "retry") return fail("Unknown action");
    if (kind === "edit") {
        if (type(at) !== "user") return fail("Only your own messages can be edited");
    } else {
        if (type(at) !== "assistant") return fail("Only a reply can be retried");
        if (start < 0) return fail("There is no message of yours before that reply to send again");
        if (type(start) === "synthetic")
            return fail("That reply answers a background result, not a message of yours, so there is nothing to send again");
        if (type(start) !== "user") return fail("That reply was not started by a message of yours, so it cannot be retried");
    }
    const starter = history[start];
    if (attachmentCount(starter))
        return fail("That message has attachments, which the panel cannot send again. Use the OpenCode TUI for it.");
    if (typeof starter.text !== "string" || !starter.text.trim())
        return fail("There is no text to send again");
    for (let i = start + 1; i < history.length; ++i)
        if (type(i) === "compaction" && history[i].status !== "failed")
            return fail("The conversation was compacted after that message, so it cannot be " + (kind === "edit" ? "edited" : "retried") + " from the panel");
    return confirm({ ok: true, revertTo: starter.id, text: starter.text });
}

function revertNext(step, ok, data, status, messageID, clears) {
    if (step === "begin") {
        if (!ok || !isObject(data)) return { step: "failed", status: status };
        const staged = revertOf(data);
        if (data.revert && !staged) return { step: "staged" };
        return staged ? { step: "refused", messageID: staged.messageID } : { step: "stage" };
    }
    if (step === "stage") {
        const exact = ok && isObject(data) && data.messageID === messageID && Array.isArray(data.files) && data.files.length === 0;
        return exact ? { step: "verify" } : { step: "check", status: status };
    }
    if (step === "commit") return ok ? { step: "done" } : { step: "check", status: status };
    if (step === "clear") return ok ? { step: "failed" } : { step: "check" };
    if (!ok || !isObject(data)) return { step: "staged" };
    const existing = revertOf(data);
    if (!existing) return { step: data.revert ? "staged" : "failed" };
    if (existing.messageID !== messageID) return { step: "refused", messageID: existing.messageID };
    if (!Array.isArray(data.revert.files) || data.revert.files.length) return { step: "staged" };
    if (step === "verify") return { step: "commit" };
    return clears < 2 ? { step: "clear" } : { step: "staged" };
}

function statusReason(status) {
    return status === 409 ? "the session is busy"
        : status === 404 ? "the message is no longer on the server"
        : status === 0 ? "the server did not answer"
        : status >= 200 && status < 300 ? "the server answered unexpectedly" : "the server answered " + status;
}

function sendBlock(session, reverting) {
    if (isObject(session) && session.revert && session.revert.reviewFiles)
        return "Sending is blocked. Review the staged revert and its files in the OpenCode TUI.";
    return isObject(session) && session.revert
        ? "A revert is staged for this session. Clear it first: sending now would delete the later messages."
        : reverting ? "An edit is still running for this session" : "";
}

function forkLanding(activeID, sourceID, late) {
    return !late && !!sourceID && activeID === sourceID ? "activate" : "rail";
}

function editInsertion(draft, text) {
    const body = typeof text === "string" ? text : "";
    return { text: typeof draft === "string" && draft.trim() !== "" ? body + "\n\n" : body, cursor: body.length };
}

function menuItems(message, busy, acting, staged, selection, earlier) {
    if (!isObject(message) || message.streaming) return [];
    const role = message.role;
    if (!["user", "assistant", "tool", "error", "report", "shell"].includes(role)) return [];
    const why = busy ? "The session is busy" : acting ? "Another action is still running for this session"
        : message.inbox ? "Wait for this message to be delivered."
        : !serverMessageID(message) ? "The message has not reached the server yet"
        : role === "assistant" && selection === null ? (earlier && message.answer?.starter === "earlier"
            ? "Load earlier messages to verify what started this reply, then select it again."
            : "Could not verify what started this reply. Reload the conversation and try again.") : "";
    const held = why || (staged && staged.reviewFiles ? sendBlock({ revert: staged }, false)
        : staged ? "A revert is staged for this session: clear it first" : "");
    const attached = message.attachments > 0 ? "This message has attachments, which the panel cannot send again. Use the OpenCode TUI for it." : "";
    const item = function (id, icon, label, reason, rule) {
        return { id: id, icon: icon, label: label, enabled: !reason, reason: reason, rule: rule };
    };
    const items = [item("copy", "content_copy", "Copy", "", false)];
    if (role === "user") items.push(item("edit", "edit", "Edit and resend", held || attached, false));
    if (role === "assistant") items.push(item("retry", "refresh", "Retry", held
        || (selection?.promptType === "synthetic" ? "This reply answers a background result. There is no user message to retry." : ""), false));
    if (role === "user" || role === "assistant") items.push(item("fork", "call_split", "Fork from here", why, true));
    return items;
}

function menuStep(items, current, delta) {
    if (!Array.isArray(items) || !items.length) return -1;
    if (delta === 0) return Math.max(0, Math.min(items.length - 1, current));
    return ((current < 0 ? (delta > 0 ? -1 : 0) : current) + delta + items.length) % items.length;
}

function truncateBefore(messages, id) {
    const at = messages.findIndex(m => m.role === "user" && m.id === id);
    return at < 0 ? messages : messages.slice(0, at);
}

function menuPlacement(bubble, menu, area, log, mine) {
    const gap = 6, edge = 8;
    if (menu.height + 8 > log.height || menu.width + 2 * edge > area.width) return null;
    let left = mine ? bubble.x - menu.width - gap : bubble.x + bubble.width + gap;
    if (left < edge) left = bubble.x + edge;
    if (left + menu.width > area.width - edge) left = Math.max(edge, bubble.x + bubble.width - menu.width - edge);
    left = Math.max(edge, Math.min(left, area.width - menu.width - edge));
    let top = bubble.y;
    if (left + menu.width > bubble.x && left < bubble.x + bubble.width) top = bubble.y + bubble.height + 4;
    top = Math.max(log.y + 4, Math.min(top, log.y + log.height - menu.height - 4));
    return { x: Math.round(left), y: Math.round(top) };
}

var hiddenChars = null;

function visible(text) {
    if (!hiddenChars)
        hiddenChars = /[\u0000-\u001f\u007f-\u00a0\u00ad\u034f\u0600-\u0605\u061c\u06dd\u070f\u08e2\u115f\u1160\u1680\u17b4\u17b5\u180b-\u180f\u2000-\u200f\u2028-\u202f\u205f-\u206f\u3000\u3164\ufe00-\ufe0f\ufeff\uffa0\ufff0-\uffff\ud800-\udfff]/g;
    return String(text).replace(hiddenChars, function (ch) {
        return "\\u" + ("000" + ch.charCodeAt(0).toString(16).toUpperCase()).slice(-4);
    });
}

function fitted(text, from, end, room) {
    const raw = text.slice(from, Math.min(end, from + room));
    const shown = visible(raw);
    if (shown.length <= room) return { text: shown, used: raw.length };
    let out = "", used = 0;
    while (used < raw.length) {
        const piece = visible(raw.charAt(used));
        if (out.length + piece.length > room) break;
        out += piece;
        used++;
    }
    return { text: out, used: used };
}

function reviewRows(text, mark, rows, budget) {
    let from = 0, cont = false;
    for (;;) {
        const nl = text.indexOf("\n", from), end = nl < 0 ? text.length : nl;
        if (budget.lines <= 0 || (budget.chars <= 0 && end > from)) {
            budget.hidden += text.length - from + (cont ? 1 : 0);
            budget.exhausted = true;
            return false;
        }
        const piece = fitted(text, from, end, budget.chars);
        rows.push({ mark: cont ? "" : mark, cont: cont, text: piece.text });
        budget.lines--;
        budget.chars -= piece.text.length;
        if (piece.used < end - from) {
            budget.hidden += text.length - from - piece.used;
            return false;
        }
        if (nl < 0) return true;
        from = nl + 1;
        cont = true;
    }
}

function permissionView(permission, maxChars, maxLines) {
    const view = { action: "", resources: [], count: 0, message: [], save: [], always: false, hidden: 0, tooLarge: false };
    if (!isObject(permission)) return view;
    const budget = { chars: maxChars, lines: maxLines, hidden: 0 };
    const whole = function (list, rows, mark) {
        let full = true;
        list.forEach(function (text, i) {
            if (full) full = reviewRows(text, mark(i), rows, budget);
            else budget.hidden += text.length;
        });
        return full;
    };
    const action = typeof permission.action === "string" ? permission.action : "";
    const head = fitted(action, 0, action.length, Math.min(budget.chars, 400));
    view.action = head.text;
    budget.chars -= head.text.length;
    budget.hidden += action.length - head.used;
    const resources = strings(permission.resources);
    view.count = resources.length;
    whole(resources, view.resources, function (i) { return String(i + 1); });
    const message = typeof permission.message === "string" ? permission.message : "";
    if (message) whole([message], view.message, function () { return ""; });
    const unique = Object.create(null), hiddenBeforeScope = budget.hidden;
    let scopeLength = 0;
    strings(permission.save).forEach(function (pattern) {
        if (unique[pattern]) return;
        unique[pattern] = true;
        scopeLength += action.length + 2 + pattern.length;
        if (!budget.hidden && !budget.exhausted)
            reviewRows(action + ": " + pattern, "", view.save, budget);
    });
    view.tooLarge = budget.hidden > 0 || !!budget.exhausted;
    if (view.tooLarge) {
        view.hidden = hiddenBeforeScope + scopeLength;
        view.save = [];
    }
    view.always = view.save.length > 0;
    return view;
}

function askerLabel(permission, sessionID, askers) {
    if (!isObject(permission)) return "";
    if (permission.sessionID === sessionID) return "Asked by this session";
    const about = isObject(askers) && isObject(askers[permission.sessionID]) ? askers[permission.sessionID] : {};
    const agent = typeof about.agent === "string" ? firstLine(about.agent) : "";
    const title = typeof about.title === "string" ? firstLine(about.title) : "";
    return visible(cutText("Asked by a subagent of this session" + (agent ? " (" + agent + ")" : "")
        + ": " + (title || permission.sessionID), 200));
}

function cardButtons(card) {
    const live = !!card.armed && !card.waiting;
    const allow = live && !card.tooLarge && !!card.seenEnd;
    return { once: allow, always: allow && !!card.always, reject: live };
}

function pressCounts(pressedKey, key, usable) {
    return !!pressedKey && pressedKey === key && !!usable;
}

function pad2(n) { return (n < 10 ? "0" : "") + n; }

function exportFileName(title, date) {
    const slug = String(title || "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+/, "")
        .slice(0, 40).replace(/-+$/, "");
    const stamp = date.getFullYear() + pad2(date.getMonth() + 1) + pad2(date.getDate())
        + "-" + pad2(date.getHours()) + pad2(date.getMinutes()) + pad2(date.getSeconds());
    return "opencode-" + (slug || "session") + "-" + stamp + ".json";
}

const IPC_REPLY_MAX = 60000;
const IPC_TEXT_HEAD = 2000;
const IPC_ASK = {
    id: 200, key: 240, rev: 0, sessionID: 200, action: 200, resources: [1024], save: [1024], message: 1024,
};
const IPC_HEADER = {
    directory: 1024, model: 200, title: 1024, cost: 0, unseen: 0, doneAt: 0,
    permission: IPC_ASK, asks: [IPC_ASK], form: { id: 200, sessionID: 200, title: 1024 },
    revert: { messageID: 200 }, usage: { measured: 0, limit: 0, trigger: 0, input: 0, output: 0 },
};
const IPC_ROW = {
    model: 200, messageID: 200, attachments: 0, tool: { name: 1024, state: 40, summary: 200 },
};

function ipcIdentity(session) {
    const messages = session.messages;
    const slot = textStep(messages) || retirementSlot(messages);
    let stamp = slot?.ipc;
    if (stamp?.messages !== messages) {
        stamp = { messages, revision: newTextGeneration() };
        if (slot && !slot.ipc)
            slot.ipc = stamp;
    }
    const out = { key: typeof session.key === "number" ? session.key : 0, revision: stamp.revision };
    ipcLabel(out, "sessionID", session.sessionID, 200);
    return out;
}

function ipcLabel(out, key, value, limit) {
    out[key] = typeof value === "string" ? ipcCut(value, limit) : "";
    if (out[key] !== value)
        out.oversize = true;
}

function ipcMetadata(value, spec, budget) {
    if (value === null)
        return null;
    if (typeof spec === "number") {
        if (typeof value === "number" || typeof value === "boolean")
            return value;
        if (typeof value !== "string" || value.length > spec || value.length > budget.left)
            return undefined;
        budget.left -= value.length;
        return value;
    }
    const list = Array.isArray(spec);
    if (list ? !Array.isArray(value) || value.length > 8 : !isObject(value))
        return undefined;
    const out = list ? [] : {};
    const fields = list ? null : Object.keys(spec);
    const n = list ? value.length : fields.length;
    for (let i = 0; i < n; ++i) {
        const key = list ? i : fields[i];
        if (!list && value[key] === undefined)
            continue;
        const part = ipcMetadata(value[key], list ? spec[0] : spec[key], budget);
        if (part === undefined)
            return undefined;
        out[key] = part;
    }
    return out;
}

function safeTextEnd(text, end) {
    const last = end > 0 && end < text.length ? text.charCodeAt(end - 1) : 0;
    return last >= 0xD800 && last <= 0xDBFF ? end - 1 : end;
}

function ipcCut(text, max) {
    return text.slice(0, safeTextEnd(text, Math.max(0, Math.min(text.length, max))));
}

function ipcFill(shell, all, start, count, step, max) {
    let room = max - JSON.stringify(shell).length - 64;
    for (let i = 0; i < count; ++i) {
        const index = start + step * i;
        const m = all[index];
        const text = typeof m.text === "string" ? m.text : "";
        const head = ipcCut(text, IPC_TEXT_HEAD);
        const entry = { index: index, text: head, length: text.length, cut: head.length < text.length, streaming: !!m.streaming };
        ipcLabel(entry, "id", m.id, 200);
        ipcLabel(entry, "role", m.role, 40);
        const metadata = ipcMetadata(m, IPC_ROW, { left: 2048 });
        Object.assign(entry, metadata || { oversize: true });
        const size = JSON.stringify(entry).length + 1;
        if (size > room)
            break;
        room -= size;
        shell.messages.push(entry);
    }
    if (step < 0)
        shell.messages.reverse();
}

function ipcSession(session, max) {
    if (!isObject(session) || !Array.isArray(session.messages))
        return null;
    const all = session.messages;
    const shell = Object.assign(ipcIdentity(session), { messageCount: all.length, omitted: 0, messages: [] });
    ipcLabel(shell, "status", session.status, 200);
    const metadata = ipcMetadata(session, IPC_HEADER, { left: 3072 });
    Object.assign(shell, metadata || { oversize: true });
    ipcFill(shell, all, all.length - 1, all.length, -1, max);
    shell.omitted = all.length - shell.messages.length;
    return shell;
}

function ipcMessages(session, from, count, max) {
    if (!isObject(session) || !Array.isArray(session.messages))
        return null;
    const all = session.messages;
    const start = Math.max(0, Math.min(all.length, Math.floor(Number(from)) || 0));
    const want = Math.max(0, Math.min(all.length - start, Math.floor(Number(count)) || 0));
    const shell = Object.assign(ipcIdentity(session), { messageCount: all.length, from: start, next: -1, messages: [] });
    ipcFill(shell, all, start, want, 1, max);
    const end = start + shell.messages.length;
    shell.next = end > start && end < all.length ? end : -1;
    return shell;
}

function ipcMessageText(session, index, offset, max) {
    if (!isObject(session) || !Array.isArray(session.messages))
        return null;
    const at = Math.floor(Number(index));
    const message = session.messages[at];
    if (!isObject(message))
        return null;
    const text = typeof message.text === "string" ? message.text : "";
    let start = Math.max(0, Math.min(text.length, Math.floor(Number(offset)) || 0));
    if (start && /[\uDC00-\uDFFF]/.test(text.charAt(start)) && /[\uD800-\uDBFF]/.test(text.charAt(start - 1)))
        --start;
    const out = Object.assign(ipcIdentity(session), { index: at, length: text.length, offset: start, next: -1, text: "" });
    ipcLabel(out, "id", message.id, 200);
    ipcLabel(out, "role", message.role, 40);
    const room = Math.max(0, max - JSON.stringify(out).length - 64);
    const rest = text.slice(start, start + room + 1);
    for (let take = room; ; take = Math.floor(take / 2)) {
        out.text = ipcCut(rest, take);
        if (JSON.stringify(out.text).length - 2 <= room)
            break;
    }
    out.next = start + out.text.length < text.length ? start + out.text.length : -1;
    return out;
}

if (typeof module !== "undefined") {
    const { historyPagePath, sessionPath, permissionPath, revertStageBody } = require("./opencode/Api.js");
    module.exports = {
        EVENT_TYPES, parseSseLine, eventSessionID, readdress, parseModelRef, formatModelRef, newSession, reduce, stage, ownerOf,
        appendGeneration, invalidateTextGenerations, appendUser, acknowledgeUser,
        STARTING_MS, isRelayed, isTurnEnd, isBusy, canResendQueued, indexOfKey, startingLive, expiredStarting, observeActivity, reconcile, pendingTargets,
        applyPending, removeEntry, markUnseen, sendFailed, freshCreation, loadFailed, mergeHistory, stopTargets, pruneParents, hasVariant,
        fromHistory, toolSummary, groupModels, resolveModel, recentDirs, groupSessions, normalizeDir, shortDir,
        sessionLabel, contextSummary, parseState, serializeState, migrateCwds, stateCommand, validCwd, exportFileName, isServerID, serverMessageID, copySource,
        messageIndex, actionPlan, menuItems, truncateBefore, menuPlacement, permissionOf, asksOf, askedInto, revertOf,
        pruneAnswered, targetID, attachmentCount, revertStageBody, revertNext, statusReason, forkLanding, sessionPath,
        permissionPath, editInsertion, menuStep, sendBlock, visible, permissionView, askerLabel, cardButtons, pressCounts,
        historyPagePath, historyPage, transcriptKey, prependHistory, prependPage, refreshHistory, pauseTranscript, resumeTranscript, recoverTranscript, recordRecovery, pendingUsers, pendingReports, unresolvedDeliveries, resolveDelivery, DELIVERY_READS, repeatedCompletion, COMPLETIONS_KEPT, textPartID, evictTranscripts,
        ARM_MS, ACTION_MS, REVIEW_CHARS, REVIEW_LINES,
        IPC_REPLY_MAX, IPC_TEXT_HEAD, ipcCut, ipcSession, ipcMessages, ipcMessageText,
        activeAgents, activeShells, activityLabel, elapsedLabel,
    };
}
