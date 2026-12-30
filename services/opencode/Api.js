var info = "/api/info";
var models = "/api/model";
var providers = "/api/provider";
var defaultModel = "/api/model/default";
var projects = "/api/project";
var sessions = "/api/session";
var active = sessions + "/active";
var HISTORY_PAGE_SIZE = 25;

function events(types) {
    return "/api/event?types=" + types.join("&types=");
}

function directory(path) {
    return sessions + "?directory=" + encodeURIComponent(path) + "&parentID=null&order=desc&limit=20";
}

function runningJobs(id) {
    return "/api/experimental/job?sessionID=" + encodeURIComponent(id) + "&descendants=true&status=running";
}

function sessionPath(id, rest) {
    return sessions + "/" + encodeURIComponent(id) + (rest || "");
}

function view(client, id, idle, done) {
    client.request("POST", sessionPath(id, "/view"), { idle }, done);
}

function experimental(id, rest) {
    return "/api/experimental/session/" + encodeURIComponent(id) + rest;
}

function usage(id) { return experimental(id, "/context/usage"); }
function exportPath(id) { return experimental(id, "/export"); }
function inbox(id) { return sessionPath(id, "/inbox"); }
function pending(id, kind) { return sessionPath(id, "/" + kind); }

function messages(id, limit, order, cursor) {
    const query = cursor ? "&cursor=" + encodeURIComponent(cursor) : "&order=" + order;
    return sessionPath(id, "/message?limit=" + limit + query);
}

function historyPagePath(id, cursor) { return messages(id, HISTORY_PAGE_SIZE, "desc", cursor); }
function actionPage(id, cursor) { return messages(id, 100, "asc", cursor); }
function latest(id) { return messages(id, 1, "desc"); }

function validActive(data) {
    const record = value => value !== null && typeof value === "object" && !Array.isArray(value);
    return record(data) && Object.keys(data).every(id => id && record(data[id]));
}

function read(link, path, done, current) {
    const reply = path === active ? (ok, data, status) => done(ok && validActive(data), data, status) : done;
    return current ? link.getIf(path, current, reply) : link.request("GET", path, null, reply);
}

function readGroup(link, paths, done, canSend, accept) {
    const names = Object.keys(paths);
    const pending = new Map(names.map(name => [name, null]));
    const result = {};
    function cancel() {
        const cancels = Array.from(pending.values());
        pending.clear();
        for (const abort of cancels) if (abort) abort();
    }
    for (const name of names) {
        if (!pending.size) break;
        const abort = read(link, paths[name], (ok, data) => {
            if (!pending.delete(name)) return;
            if (accept && (!ok || !accept(name, data))) {
                cancel();
                done(null);
                return;
            }
            result[name] = ok ? data : null;
            if (!pending.size) done(result);
        }, canSend);
        if (abort && pending.has(name)) pending.set(name, abort);
    }
    return cancel;
}

function create(client, agent, directory, model, done) {
    const body = { agent, location: { directory } };
    if (model) body.model = model;
    client.request("POST", sessions, body, done);
}

function remove(client, id, done) {
    client.request("DELETE", sessionPath(id), null, done);
}

function skills(directory) {
    return "/api/skill" + (directory ? "?location%5Bdirectory%5D=" + encodeURIComponent(directory) : "");
}

function prompt(client, id, messageID, text, done, skills, files) {
    const body = { id: messageID, text };
    if (skills?.length) body.skills = skills;
    if (files?.length) body.files = files;
    client.request("POST", sessionPath(id, "/prompt"), body, done);
}

function shell(client, id, command, done) {
    client.request("POST", sessionPath(id, "/shell"), { command }, done);
}

function interrupt(client, id, done) {
    client.request("POST", sessionPath(id, "/interrupt"), null, done);
}

function resumeInbox(client, id, done) {
    client.request("POST", sessionPath(id, "/interrupt?resume=true"), null, done);
}

function steer(client, id, inboxID, done) {
    client.request("PATCH", sessionPath(id, "/inbox/" + encodeURIComponent(inboxID)), { delivery: "steer" }, done);
}

function rename(client, id, title, done) {
    client.request("PATCH", sessionPath(id), { title }, done);
}

function selectModel(client, id, model, done) {
    client.request("POST", sessionPath(id, "/model"), { model }, done);
}

function compact(client, id, done) {
    client.request("POST", sessionPath(id, "/compact"), {}, done);
}

function fork(client, id, before, done) {
    client.request("POST", sessionPath(id, "/fork"), before ? { before } : {}, done);
}

function aside(client, id, question, done) {
    const prompt = "The user is asking a quick side question about the conversation so far. Answer directly and concisely in markdown from what you already know. Do not call any tools and do not take any actions.\n\n" + question;
    client.request("POST", sessionPath(id, "/generate"), { prompt }, done);
}

function permissionPath(id, requestID) {
    return sessionPath(id, "/permission/" + encodeURIComponent(requestID) + "/reply");
}

function answerForm(client, form, answer, done) {
    const path = sessionPath(form.sessionID, "/form/" + encodeURIComponent(form.id));
    if (answer === null) client.request("DELETE", path, null, done);
    else client.request("POST", path + "/reply", { answer }, done);
}

function reply(client, id, requestID, decision, done) {
    client.request("POST", permissionPath(id, requestID), { decision }, done);
}

function revertStageBody(messageID) {
    return { messageID, files: false };
}

function revert(client, id, step, messageID, done) {
    switch (step) {
    case "stage": return client.request("POST", sessionPath(id, "/revert/stage"), revertStageBody(messageID), done);
    case "commit": return client.request("POST", sessionPath(id, "/revert/commit"), null, done);
    case "clear": return client.request("DELETE", sessionPath(id, "/revert"), null, done);
    default: throw new Error("Unknown revert mutation: " + step);
    }
}

if (typeof module !== "undefined")
    module.exports = { info, models, providers, defaultModel, projects, sessions, active, events, directory,
        sessionPath, usage, exportPath, inbox, pending, historyPagePath, actionPage, latest, read, readGroup, create,
        remove, skills, prompt, interrupt, resumeInbox, steer, rename, selectModel, compact, fork, aside, permissionPath, reply, revertStageBody, revert };
