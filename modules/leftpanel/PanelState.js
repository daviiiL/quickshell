.pragma library

var connections = {
    online: { label: "Online", chip: "live", tone: "", stage: "", online: true },
    starting: { label: "Starting", chip: "default", tone: "warn", stage: "connecting", prompt: "Starting OpenCode…" },
    connecting: { label: "Connecting", chip: "default", tone: "warn", stage: "connecting", prompt: "Connecting…" },
    error: { label: "Error", chip: "err", tone: "err", stage: "error", prompt: "Cannot reach the OpenCode server" },
    off: { label: "Disconnected", chip: "default", tone: "", stage: "", prompt: "Connecting…" }
};

function connection(name) {
    return connections[name] ?? connections.off;
}

function statusLabel(name, retry, waiting, syncing, status) {
    if (name === "error") return "offline";
    if (name !== "online") return name === "off" ? "" : name;
    if (retry) return "Sync failed · Retry";
    if (waiting) return "waiting for you";
    if (syncing) return "Syncing history";
    if (status === "tool") return "running tool";
    return status === "idle" ? "online" : status;
}

function queueLabel(waiting, queued) {
    const first = waiting ? waiting + " waiting for sync" : "";
    return queued ? first + (first ? " · " : "") + queued + " queued" : first;
}

function modelIndex(groups) {
    const index = Object.create(null);
    for (const group of groups)
        for (const model of group.models)
            index[model.ref] = model;
    return index;
}

function modelKey(ref) {
    return ref ? ref.providerID + "/" + ref.id : "";
}

function modelLabel(index, ref, effort) {
    if (!ref) return "";
    const info = index[modelKey(ref)];
    const name = info ? info.name : ref.id;
    const variant = effort && (ref.variant || (info?.variants?.length ? "default" : ""));
    return variant ? name + " · " + variant : name;
}

function selection(index, key, variant) {
    const info = index[key];
    if (!info) return "";
    return variant && info.variants.includes(variant) ? key + "#" + variant : key;
}

function status(connection, waiting, status, busy) {
    if (connection !== "online") return connections[connection]?.tone ?? "warn";
    if (waiting) return "warn";
    if (status === "error") return "err";
    if (status === "idle") return "live";
    return busy ? "work" : "";
}

function composer(busy, waiting, draft) {
    return (busy || waiting) && !draft.trim() ? "stop" : "send";
}
