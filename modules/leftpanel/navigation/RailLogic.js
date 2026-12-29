const ARM_MS = 3000;
const GUARD_MS = 400;

function disarmed() {
    return { key: 0, index: -1, at: 0, fire: 0 };
}

function unfired(state) {
    return state.fire ? { key: state.key, index: state.index, at: state.at, fire: 0 } : state;
}

function armNext(state, event) {
    const now = unfired(state);
    switch (event.type) {
    case "click": {
        if (!event.activeKey) return disarmed();
        const age = event.t - now.at;
        if (now.key !== event.activeKey || age >= ARM_MS)
            return { key: event.activeKey, index: event.activeIndex, at: event.t, fire: 0 };
        if (age < GUARD_MS) return now;
        return { key: 0, index: -1, at: 0, fire: now.key };
    }
    case "active":
    case "hidden":
        return now.key ? disarmed() : now;
    case "entries":
        return now.key && event.keys.indexOf(now.key) !== now.index ? disarmed() : now;
    case "tick":
        return now.key && event.t - now.at >= ARM_MS ? disarmed() : now;
    }
    return now;
}

function railOrder(groups, sessions) {
    const out = [];
    groups.forEach(function (g) {
        g.indexes.forEach(function (i) {
            out.push({ key: sessions[i].key, index: i, group: "d:" + g.directory });
        });
    });
    return out;
}

function planSync(currentKeys, wantKeys) {
    const have = currentKeys.slice();
    const ops = [];
    for (let i = 0; i < wantKeys.length; ++i) {
        if (have[i] === wantKeys[i]) continue;
        const at = have.indexOf(wantKeys[i], i + 1);
        if (at < 0) {
            have.splice(i, 0, wantKeys[i]);
            ops.push({ op: "insert", at: i, want: i });
        } else {
            have.splice(i, 0, have.splice(at, 1)[0]);
            ops.push({ op: "move", from: at, to: i });
        }
    }
    if (have.length > wantKeys.length)
        ops.push({ op: "remove", at: wantKeys.length, count: have.length - wantKeys.length });
    return ops;
}

if (typeof module !== "undefined")
    module.exports = { ARM_MS, GUARD_MS, disarmed, armNext, railOrder, planSync };
