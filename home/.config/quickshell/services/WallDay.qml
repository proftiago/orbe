// Wallpaper que acompanha o dia (os dois ligam/desligam no painel de estilo):
// - dim ("Dinâmico"): o wallpaper acompanha o sol, como os dinâmicos do macOS:
//   brilho pêssego no amanhecer, original de dia, laranja/rosa no entardecer e
//   azul-escuro à noite (uma camada de luz entre o wallpaper e as janelas,
//   com os horários do sol calculados pela luz noturna)
// - daily: um wallpaper novo do Wallhaven por dia (no primeiro momento do dia
//   depois das 6h em que o computador estiver ligado e com internet)
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool dim: true
    property bool daily: true
    property bool depth: true         // efeito profundidade na tela de bloqueio
    property string lastDaily: ""
    readonly property real maxDim: 0.32      // o quanto escurece no meio da noite

    FileView {
        id: prefFile
        path: Quickshell.statePath("wallday.json")
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        try {
            const p = JSON.parse(prefFile.text() || "{}")
            if (p.dim !== undefined) dim = p.dim
            if (p.daily !== undefined) daily = p.daily
            if (p.depth !== undefined) depth = p.depth
            lastDaily = p.lastDaily ?? ""
        } catch (e) {}
        tick()
    }
    function save() { prefFile.setText(JSON.stringify({ dim: dim, daily: daily, depth: depth, lastDaily: lastDaily })) }
    function setDepth(on) { depth = on; save() }

    IpcHandler {
        target: "wallday"
        // Teste do dinâmico numa hora qualquer (ex.: 18.5 = 18:30); -1 volta ao normal
        function preview(hour: real): void { root.previewHour = hour; root.tick() }
        function status(): string { return "cima=" + root.tintTop + " baixo=" + root.tintBottom + " nivel=" + root.level.toFixed(2) }
    }
    function setDim(on) { dim = on; save(); tick() }
    function setDaily(on) { daily = on; if (on) lastDaily = today(); save() }

    function today() { return new Date().toLocaleDateString(Qt.locale("C"), "yyyy-MM-dd") }

    // ---------- Luz do dia sobre o wallpaper ----------
    property color tintTop: "transparent"
    property color tintBottom: "transparent"
    readonly property real level: Math.max(tintTop.a, tintBottom.a)
    property real previewHour: -1           // teste: qs ipc call wallday preview 18.5
    // Cores de cada momento (cima, baixo) com a opacidade de cada uma
    readonly property var phases: ({
        dawn:  [Qt.rgba(1.0, 0.62, 0.40, 0.22), Qt.rgba(0.25, 0.12, 0.32, 0.18)],
        dusk:  [Qt.rgba(1.0, 0.45, 0.25, 0.26), Qt.rgba(0.36, 0.12, 0.36, 0.28)],
        night: [Qt.rgba(0.04, 0.07, 0.20, 0.46), Qt.rgba(0.02, 0.03, 0.10, 0.52)]
    })
    function mix(parts) {   // [[cor, peso]…] → cor com a opacidade somada
        let r = 0, g = 0, b = 0, a = 0
        for (const [c, w] of parts) { const k = c.a * w; r += c.r * k; g += c.g * k; b += c.b * k; a += k }
        return a > 0.001 ? Qt.rgba(r / a, g / a, b / a, Math.min(1, a)) : Qt.rgba(0, 0, 0, 0)
    }
    function tick() {
        let now = new Date()
        if (previewHour >= 0) { now = new Date(); now.setHours(Math.floor(previewHour), Math.round((previewHour % 1) * 60), 0) }
        const s = Night.sunTimes(now), t = now.getTime(), min = 60000
        const rise = s.rise.getTime(), set = s.set.getTime()
        const tri = (c, half) => Math.max(0, 1 - Math.abs(t - c) / half)      // pico no centro
        const ramp = (a, b) => Math.max(0, Math.min(1, (t - a) / (b - a)))
        const dawn = tri(rise + 10 * min, 50 * min)
        const dusk = tri(set - 20 * min, 55 * min)
        const night = Math.max(1 - ramp(rise - 40 * min, rise + 10 * min), ramp(set + 5 * min, set + 55 * min))
        if (!dim && previewHour < 0) { tintTop = Qt.rgba(0, 0, 0, 0); tintBottom = Qt.rgba(0, 0, 0, 0) }
        else {
            tintTop = mix([[phases.dawn[0], dawn], [phases.dusk[0], dusk], [phases.night[0], night]])
            tintBottom = mix([[phases.dawn[1], dawn], [phases.dusk[1], dusk], [phases.night[1], night]])
        }

        // ---------- Wallpaper do dia ----------
        const d = today()
        if (daily && lastDaily !== d && new Date().getHours() >= 6 && !fetcher.running && !ShellState.liveActive) {
            fetcher.day = d
            fetcher.running = true
        }
    }
    Timer { interval: 60000; repeat: true; running: true; onTriggered: root.tick() }

    Process {
        id: fetcher
        property string day: ""
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/wallpaper-of-the-day"]
        // Só marca o dia como feito se deu certo (sem internet, tenta de novo depois)
        onExited: code => { if (code === 0) { root.lastDaily = day; root.save() } }
    }
}
