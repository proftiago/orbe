// Wallpaper que acompanha o dia (os dois ligam/desligam no painel de estilo):
// - dim: à noite o wallpaper escurece aos poucos (uma camada entre o
//   wallpaper e as janelas, seguindo o pôr do sol calculado pela luz noturna)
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
    function setDim(on) { dim = on; save(); tick() }
    function setDaily(on) { daily = on; if (on) lastDaily = today(); save() }

    function today() { return new Date().toLocaleDateString(Qt.locale("C"), "yyyy-MM-dd") }

    // ---------- Escurecer à noite ----------
    property real level: 0      // 0 de dia … maxDim à noite
    function tick() {
        // Reaproveita a rampa da luz noturna (6500 K de dia → 4000 K à noite)
        const t = Night.autoTarget(new Date())
        const night = 1 - (t - Night.warm) / (6500 - Night.warm)
        level = dim ? Math.max(0, Math.min(1, night)) * maxDim : 0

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
