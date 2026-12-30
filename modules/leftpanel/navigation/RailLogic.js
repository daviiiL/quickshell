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
    module.exports = { railOrder, planSync };
