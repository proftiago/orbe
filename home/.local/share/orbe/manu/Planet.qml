// Planeta da Manu: holograma 3D de pontos girando (continentes mais brilhantes, meridianos,
// anel inclinado de partículas e uma lua em órbita). Reage ao humor do app:
//   thinking → gira mais rápido + onda de luz · working → dourado · talking → o anel pulsa
//   happy → brilho · concerned → avermelhado · asking → pulsa devagar · lite → versão do cabeçalho
import QtQuick

Item {
    id: p
    property string mood: "neutral"
    property bool gold: false
    property bool lite: false
    property point pointer: Qt.point(-1, -1)
    property real born: 0
    property real t: 0
    property real spin: 0              // ângulo acumulado do planeta
    property real speed: 0.25
    property real glow: 0
    property var pts: []               // [x, y, z, terra(0/1)]
    property var ring: []              // [ângulo, raio, altura]

    function hash(i) { const s = Math.sin(i * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s) }
    // ruído suave para os continentes
    function noise3(x, y, z) {
        return Math.sin(x * 2.1 + Math.sin(y * 1.7) * 1.3) * 0.5 + Math.sin(y * 2.6 + z * 1.9 + 1.2) * 0.35
             + Math.sin(z * 3.1 - x * 1.4 + 0.7) * 0.3 + Math.sin((x + y + z) * 4.3) * 0.15
    }
    function build() {
        const n = lite ? 420 : 1500, out = []
        const ga = Math.PI * (3 - Math.sqrt(5))
        for (let i = 0; i < n; i++) {
            const y = 1 - (i / (n - 1)) * 2, r = Math.sqrt(1 - y * y), a = i * ga
            const x = Math.cos(a) * r, z = Math.sin(a) * r
            out.push([x, y, z, noise3(x * 1.6, y * 1.6, z * 1.6) > 0.12 ? 1 : 0])
        }
        pts = out
        const rg = []
        const m = lite ? 70 : 220
        for (let i = 0; i < m; i++) rg.push([hash(i) * 6.2832, 1.45 + hash(i + 50) * 0.38, (hash(i + 99) - 0.5) * 0.03])
        ring = rg
    }
    Component.onCompleted: { build(); assemble.start() }
    NumberAnimation { id: assemble; target: p; property: "born"; from: 0; to: 1; duration: 1500; easing.type: Easing.OutCubic }
    onMoodChanged: if (mood === "happy") flash.restart()
    SequentialAnimation {
        id: flash
        NumberAnimation { target: p; property: "glow"; to: 1; duration: 180 }
        NumberAnimation { target: p; property: "glow"; to: 0; duration: 1400; easing.type: Easing.OutQuad }
    }

    readonly property var tint: gold ? [255, 201, 77] : mood === "concerned" ? [255, 120, 120] : [95, 245, 255]

    // halo
    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width, parent.height) * 0.92; height: width; radius: width / 2
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(p.tint[0] / 255, p.tint[1] / 255, p.tint[2] / 255, 0.09 + p.glow * 0.15) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    Timer {
        interval: p.lite ? 50 : 33
        running: p.visible
        repeat: true
        onTriggered: {
            const dt = interval / 1000
            p.t += dt
            const target = p.mood === "thinking" ? 1.4 : p.mood === "working" ? 0.9 : p.mood === "talking" ? 0.6 : 0.22
            p.speed += (target - p.speed) * 0.05
            p.spin += p.speed * dt
            cv.requestPaint()
        }
    }

    Canvas {
        id: cv
        anchors.fill: parent
        renderTarget: Canvas.FramebufferObject
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const side = Math.min(width, height), R = side * (p.lite ? 0.3 : 0.27), X0 = width / 2, Y0 = height / 2
            const tc = p.tint.join(","), t = p.t, born = p.born
            const busy = p.mood === "thinking" || p.mood === "working"
            const talking = p.mood === "talking", asking = p.mood === "asking"
            // inclinação do eixo + um pouco do mouse
            let tiltX = 0.38, tiltZ = -0.18
            if (p.pointer.x >= 0) {
                const c = p.mapToItem(null, width / 2, height / 2)
                tiltX += Math.max(-0.25, Math.min(0.25, (p.pointer.y - c.y) / 1400))
                tiltZ += Math.max(-0.25, Math.min(0.25, (p.pointer.x - c.x) / 1600))
            }
            const cs = Math.cos(p.spin), ss = Math.sin(p.spin)
            const cx = Math.cos(tiltX), sx = Math.sin(tiltX), cz = Math.cos(tiltZ), sz = Math.sin(tiltZ)
            const pulse = asking ? 1 + Math.sin(t * 3) * 0.03 : 1
            function rot(x, y, z, spin) {
                // gira em volta do eixo do planeta, depois inclina
                let x1 = x, z1 = z
                if (spin) { x1 = x * cs + z * ss; z1 = -x * ss + z * cs }
                const y2 = y * cx - z1 * sx, z2 = y * sx + z1 * cx
                const x3 = x1 * cz - y2 * sz, y3 = x1 * sz + y2 * cz
                return [x3, y3, z2]
            }
            function scr(v, r) { const k = 3.2 / (3.2 - v[2] * 0.6); return [X0 + v[0] * r * k, Y0 - v[1] * r * k, v[2]] }
            const Rp = R * pulse * (0.4 + 0.6 * born)

            // anel: metade de trás (desenhada antes do planeta)
            const ringPts = []
            const RG = p.ring
            for (let i = 0; i < RG.length; i++) {
                const g = RG[i], a = g[0] + t * (0.12 + 0.05 * (g[1] - 1.45)) * (busy ? 2.5 : 1)
                const v = rot(Math.cos(a) * g[1], g[2], Math.sin(a) * g[1], false)
                ringPts.push([v, g, i])
            }
            function drawRing(front) {
                ctx.fillStyle = "rgb(" + tc + ")"
                for (const [v, g, i] of ringPts) {
                    if ((v[2] > 0) !== front) continue
                    // o planeta tampa o anel de trás
                    if (!front && v[0] * v[0] + v[1] * v[1] < 1) continue
                    const s = scr(v, Rp)
                    let a = (front ? 0.75 : 0.35) * (0.6 + 0.4 * Math.sin(t * 2 + i))
                    if (talking) a = Math.min(1, a + 0.45 * Math.max(0, Math.sin(t * 9 - g[1] * 12)))
                    ctx.globalAlpha = a * born
                    const r = Math.max(0.7, side / (p.lite ? 160 : 300))
                    ctx.fillRect(s[0] - r, s[1] - r, r * 2, r * 2)
                }
                ctx.globalAlpha = 1
            }
            drawRing(false)

            // meridianos e paralelos (só a parte da frente)
            ctx.strokeStyle = "rgba(" + tc + "," + (0.16 * born) + ")"
            ctx.lineWidth = Math.max(0.5, side / 900)
            ctx.beginPath()
            const LM = p.lite ? 6 : 10
            for (let m = 0; m < LM; m++) {
                const lon = m / LM * Math.PI
                let pen = false
                for (let k = 0; k <= 48; k++) {
                    const la = -Math.PI / 2 + k / 48 * Math.PI
                    const v = rot(Math.cos(la) * Math.cos(lon), Math.sin(la), Math.cos(la) * Math.sin(lon), true)
                    if (v[2] < 0) { pen = false; continue }
                    const s = scr(v, Rp)
                    if (!pen) { ctx.moveTo(s[0], s[1]); pen = true } else ctx.lineTo(s[0], s[1])
                }
                pen = false
                for (let k = 0; k <= 48; k++) {   // outra metade do meridiano
                    const la = -Math.PI / 2 + k / 48 * Math.PI
                    const v = rot(-Math.cos(la) * Math.cos(lon), Math.sin(la), -Math.cos(la) * Math.sin(lon), true)
                    if (v[2] < 0) { pen = false; continue }
                    const s = scr(v, Rp)
                    if (!pen) { ctx.moveTo(s[0], s[1]); pen = true } else ctx.lineTo(s[0], s[1])
                }
            }
            for (const la of [-1.0, -0.5, 0, 0.5, 1.0]) {
                let pen = false
                for (let k = 0; k <= 64; k++) {
                    const lo = k / 64 * 6.2832
                    const v = rot(Math.cos(la) * Math.cos(lo), Math.sin(la), Math.cos(la) * Math.sin(lo), true)
                    if (v[2] < 0) { pen = false; continue }
                    const s = scr(v, Rp)
                    if (!pen) { ctx.moveTo(s[0], s[1]); pen = true } else ctx.lineTo(s[0], s[1])
                }
            }
            ctx.stroke()

            // contorno do planeta
            ctx.strokeStyle = "rgba(" + tc + "," + (0.55 * born + p.glow * 0.4) + ")"
            ctx.lineWidth = Math.max(0.8, side / 420)
            ctx.beginPath(); ctx.arc(X0, Y0, Rp, 0, 6.2832); ctx.stroke()

            // pontos da superfície
            ctx.fillStyle = "rgb(" + tc + ")"
            const P = p.pts
            const scanY = busy ? Math.sin(t * 2.2) : 9
            const r0 = Math.max(0.6, side / (p.lite ? 190 : 340))
            for (let i = 0; i < P.length; i++) {
                const q = P[i]
                const v = rot(q[0], q[1], q[2], true)
                if (v[2] < -0.05) continue
                const s = scr(v, Rp)
                const light = 0.35 + 0.65 * Math.max(0, v[2] * 0.8 - v[0] * 0.25 + v[1] * 0.2)
                let a = (q[3] ? 0.95 : 0.28) * light * (0.8 + 0.2 * Math.sin(t * 2.5 + i))
                let r = r0 * (q[3] ? 1.35 : 0.85)
                if (busy) { const d = Math.abs(v[1] - scanY); if (d < 0.12) { const g = 1 - d / 0.12; a = Math.min(1, a + g * 0.7); r *= 1 + g * 0.6 } }
                a = Math.min(1, a + p.glow * 0.4)
                ctx.globalAlpha = a * born
                ctx.fillRect(s[0] - r, s[1] - r, r * 2, r * 2)
            }
            ctx.globalAlpha = 1

            drawRing(true)

            // lua em órbita
            const ma = t * (busy ? 1.1 : 0.45)
            const mv = rot(Math.cos(ma) * 1.95, Math.sin(ma) * 0.35, Math.sin(ma) * 1.95, false)
            const ms = scr(mv, Rp)
            const hidden = mv[2] < 0 && mv[0] * mv[0] + mv[1] * mv[1] < 1
            if (!hidden) {
                ctx.globalAlpha = 0.9 * born
                ctx.beginPath(); ctx.arc(ms[0], ms[1], Math.max(1.5, Rp * 0.07), 0, 6.2832); ctx.fill()
                ctx.globalAlpha = 0.18 * born
                ctx.beginPath(); ctx.arc(ms[0], ms[1], Math.max(3, Rp * 0.15), 0, 6.2832); ctx.fill()
                ctx.globalAlpha = 1
            }
        }
    }
}
