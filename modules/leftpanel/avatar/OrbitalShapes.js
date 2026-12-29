const N = 21;

const STAGES = ["idle", "connecting", "thinking", "tool", "responding", "permission", "compacting", "done", "error"];

const COLORS = {
    idle: { dark: [126, 178, 142], light: [74, 128, 92] },
    connecting: { dark: [221, 193, 150], light: [150, 116, 58] },
    thinking: { dark: [196, 186, 224], light: [116, 98, 164] },
    tool: { dark: [196, 220, 244], light: [70, 96, 134] },
    responding: { dark: [196, 186, 224], light: [116, 98, 164] },
    permission: { dark: [255, 212, 171], light: [150, 81, 25] },
    compacting: { dark: [204, 194, 220], light: [98, 91, 113] },
    done: { dark: [140, 214, 120], light: [51, 120, 8] },
    error: { dark: [242, 184, 181], light: [179, 38, 30] }
};

const TRI = [[0, -0.86], [0.92, 0.7], [-0.92, 0.7]];
const TICK = [[-0.72, 0.02], [-0.22, 0.56], [0.78, -0.56]];

let hexPoints = null;

function hexagon() {
    if (!hexPoints) {
        hexPoints = [];
        for (let i = 0; i < 6; i++)
            hexPoints.push([0.82 * Math.cos(i * Math.PI / 3), 0.82 * Math.sin(i * Math.PI / 3)]);
    }
    return hexPoints;
}

function stageOf(name) {
    return STAGES.indexOf(name) >= 0 ? name : "idle";
}

function color(stage, dark) {
    return COLORS[stageOf(stage)][dark ? "dark" : "light"].slice();
}

function showsCore(stage) {
    const st = stageOf(stage);
    return !(st === "done" || st === "error" || st === "responding" || st === "connecting");
}

function makeParticles() {
    const parts = [];
    for (let k = 0; k < N; k++)
        parts.push({ ring: 0.4 + (k % 3) * 0.22, spd: 0.5 + (k % 5) * 0.14, ph: (k * 2.399) % (Math.PI * 2) });
    return parts;
}

function along(pts, closed, u) {
    const n = closed ? pts.length : pts.length - 1, len = [];
    let total = 0;
    for (let i = 0; i < n; i++) {
        const a = pts[i], b = pts[(i + 1) % pts.length];
        len.push(Math.hypot(b[0] - a[0], b[1] - a[1]));
        total += len[i];
    }
    let d = (closed ? ((u % 1) + 1) % 1 : Math.max(0, Math.min(1, u))) * total;
    for (let i = 0; i < n; i++) {
        if (d <= len[i] || i === n - 1) {
            const a = pts[i], b = pts[(i + 1) % pts.length], f = len[i] ? Math.min(1, d / len[i]) : 0;
            return [a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f];
        }
        d -= len[i];
    }
}

function rot(pts, ang) {
    const cos = Math.cos(ang), sin = Math.sin(ang);
    return pts.map(function (p) {
        return [p[0] * cos - p[1] * sin, p[0] * sin + p[1] * cos];
    });
}

function hash(i, k) {
    const v = Math.sin(i * 12.9898 + k * 78.233) * 43758.5453;
    return (v - Math.floor(v)) * 2 - 1;
}

const TARGET = {
    idle: function (p, i, t, orbit) {
        const a = p.ph + orbit * p.spd;
        return [Math.cos(a) * p.ring, Math.sin(a) * p.ring, 1];
    },
    connecting: function (p, i, t) {
        const X = hash(i, 1) * 1.7, Y = hash(i, 2) * 0.55, zEnd = Math.max(Math.abs(X) / 4.0, Math.abs(Y) / 1.05, 0.1);
        const pr = (t * 0.0008 * (0.7 + p.spd * 0.5) + p.ph) % 1, z = 1 - pr * (1 - zEnd), zt = Math.min(1, z + 0.05 + (1 - z) * 0.12);
        const x = X / z, y = Y / z;
        const edge = Math.max(0, Math.min(1, (1.0 - Math.abs(y)) / 0.4)) * Math.max(0, Math.min(1, (3.9 - Math.abs(x)) / 1.3));
        return [x, y, Math.min(1, pr * 5) * edge, 0.4 + (1 - z) * 1.5, X / zt, Y / zt];
    },
    thinking: function (p, i, t) {
        const u = (i / N) * Math.PI * 4 + t * 0.0012, spin = u + t * 0.0003, r = 1 + 0.42 * Math.cos(u / 2);
        const x = r * Math.cos(spin), y = r * Math.sin(spin), z = 0.42 * Math.sin(u / 2), tilt = 1.13;
        const depth = y * Math.sin(tilt) + z * Math.cos(tilt), near = 0.5 + 0.5 * Math.max(-1, Math.min(1, depth / 1.3));
        return [x * 1.05, (y * Math.cos(tilt) - z * Math.sin(tilt)) * 1.05, 0.35 + 0.65 * near, 0.7 + 0.6 * near];
    },
    tool: function (p, i, t) {
        const q = along(rot(hexagon(), t * 0.0007), true, i / N);
        return [q[0], q[1], 1];
    },
    responding: function (p, i, t) {
        const x = -1.9 + 3.8 * (i / (N - 1)), env = 0.25 + 0.75 * (0.5 + 0.5 * Math.sin(t * 0.0021 + i * 0.9));
        return [x, 0.62 * env * Math.sin(i * 0.9 - t * 0.008), 1];
    },
    permission: function (p, i, t) {
        const q = along(TRI, true, i / N), k = 1 + 0.05 * Math.sin(t * 0.004);
        return [q[0] * k, q[1] * k + 0.06, 0.55 + 0.45 * (0.5 + 0.5 * Math.sin(t * 0.004))];
    },
    compacting: function (p, i, t) {
        const k = 0.18 + 0.82 * Math.pow(0.5 + 0.5 * Math.cos(t * 0.0045), 2), a = p.ph + t * 0.004 * p.spd;
        return [Math.cos(a) * p.ring * k, Math.sin(a) * p.ring * k, 1];
    },
    done: function (p, i, t) {
        const q = along(TICK, false, i / (N - 1));
        return [q[0], q[1], 1];
    },
    error: function (p, i, t) {
        const half = Math.ceil(N / 2), j = i < half ? i / (half - 1) : (i - half) / (N - half - 1), u = -0.78 + 1.56 * j;
        const sh = Math.sin(t * 0.05 + i) * 0.012;
        return i < half ? [u + sh, u, 1] : [u + sh, -u, 1];
    }
};

function target(stage, particle, index, timeMs, orbit) {
    const g = TARGET[stageOf(stage)](particle, index, timeMs, orbit);
    if (g.length < 4)
        g.push(1);
    return g;
}

if (typeof module !== "undefined")
    module.exports = { N, STAGES, color, makeParticles, target, along, showsCore };
