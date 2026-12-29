pragma ComponentBehavior: Bound

import QtQuick
import qs.common
import "OrbitalShapes.js" as Shapes

Item {
    id: root

    property string state: "idle"
    property bool running: true

    readonly property string stage: Shapes.STAGES.indexOf(root.state) >= 0 ? root.state : "idle"

    property real t: 4000
    property real orbit: 0
    property real lastMs: 0
    property real startMs: 0
    readonly property var targetAccent: Shapes.color(stage, GlobalStates.darkMode)
    readonly property bool steady: stage === "done" || stage === "error" || stage === "permission"
    property var accent: Shapes.color("idle", GlobalStates.darkMode)
    property var particles: []
    property var targets: []

    Component.onCompleted: {
        startMs = Date.now();
        lastMs = startMs;
        const arr = Shapes.makeParticles();
        for (let i = 0; i < arr.length; i++) {
            arr[i].x = 0;
            arr[i].y = 0;
            arr[i].a = 0;
        }
        particles = arr;
    }

    Timer {
        interval: root.stage === "idle" || root.steady ? 33 : 16
        repeat: true
        running: root.running && root.visible
        onTriggered: {
            const now = Date.now(), dt = Math.max(0, Math.min(50, now - root.lastMs)), st = root.stage;
            root.lastMs = now;
            if (now < root.startMs)
                root.startMs = now;
            root.t = now - root.startMs + 4000;
            root.orbit += dt * 0.001 * 0.55;
            const tgt = root.targetAccent, acc = root.accent;
            root.accent = [acc[0] + (tgt[0] - acc[0]) * 0.12, acc[1] + (tgt[1] - acc[1]) * 0.12, acc[2] + (tgt[2] - acc[2]) * 0.12];
            const ease = 1 - Math.pow(st === "connecting" ? 0.02 : 0.86, dt / 16);
            const parts = root.particles, goals = root.targets;
            for (let i = 0; i < parts.length; i++) {
                const p = parts[i], g = Shapes.target(st, p, i, root.t, root.orbit);
                p.x += (g[0] - p.x) * ease;
                p.y += (g[1] - p.y) * ease;
                p.a += (g[2] - p.a) * ease;
                p.s = (p.s || 1) + ((g[3] || 1) - (p.s || 1)) * ease;
                if (!(isFinite(p.x) && isFinite(p.y) && isFinite(p.a) && isFinite(p.s))) {
                    p.x = g[0];
                    p.y = g[1];
                    p.a = g[2];
                    p.s = g[3] || 1;
                }
                goals[i] = g;
            }
            canvas.requestPaint();
        }
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d");
            const w = width, h = height;
            ctx.clearRect(0, 0, w, h);
            const cx = w / 2, cy = h / 2, R = Math.min(w, h) * 0.42;
            const t = root.t, st = root.stage, a = root.accent;
            function AC(al) {
                return "rgba(" + Math.round(a[0]) + "," + Math.round(a[1]) + "," + Math.round(a[2]) + "," + al + ")";
            }

            ctx.fillStyle = AC((Shapes.showsCore(st) ? 1 : 0) * (0.55 + 0.3 * Math.sin(t * 0.003)));
            ctx.beginPath();
            ctx.arc(cx, cy, 3, 0, Math.PI * 2);
            ctx.fill();

            const parts = root.particles, goals = root.targets;
            for (let i = 0; i < goals.length; i++) {
                const p = parts[i], g = goals[i], tailed = g.length > 4;
                const x1 = cx + p.x * R, y1 = cy + p.y * R;
                if (tailed) {
                    const x0 = cx + (p.x + g[4] - g[0]) * R, y0 = cy + (p.y + g[5] - g[1]) * R;
                    const grad = ctx.createLinearGradient(x0, y0, x1, y1);
                    grad.addColorStop(0, AC(0));
                    grad.addColorStop(1, AC(Math.max(0, p.a * 0.7)));
                    ctx.strokeStyle = grad;
                    ctx.lineWidth = 1.6 * p.s;
                    ctx.lineCap = "round";
                    ctx.beginPath();
                    ctx.moveTo(x0, y0);
                    ctx.lineTo(x1, y1);
                    ctx.stroke();
                }
                const tw = root.steady ? 0.85 : 0.45 + 0.4 * Math.sin(t * 0.004 + p.ph);
                ctx.fillStyle = AC(Math.max(0, p.a * (tailed ? 0.9 : tw)));
                ctx.beginPath();
                ctx.arc(x1, y1, 2.2 * p.s, 0, Math.PI * 2);
                ctx.fill();
            }
        }
    }
}
