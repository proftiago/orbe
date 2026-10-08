// Wallpaper do dia (liga/desliga no painel de estilo): um wallpaper novo do
// Wallhaven por dia, no primeiro momento do dia depois das 6h em que o
// computador estiver ligado e com internet. Também guarda a preferência do
// efeito profundidade da tela de bloqueio.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool daily: true
    property bool depth: true         // efeito profundidade na tela de bloqueio
    property string lastDaily: ""

    FileView {
        id: prefFile
        path: Quickshell.statePath("wallday.json")
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        try {
            const p = JSON.parse(prefFile.text() || "{}")
            if (p.daily !== undefined) daily = p.daily
            if (p.depth !== undefined) depth = p.depth
            lastDaily = p.lastDaily ?? ""
        } catch (e) {}
        tick()
    }
    function save() { prefFile.setText(JSON.stringify({ daily: daily, depth: depth, lastDaily: lastDaily })) }
    function setDepth(on) { depth = on; save() }

    function setDaily(on) { daily = on; if (on) lastDaily = today(); save() }

    function today() { return new Date().toLocaleDateString(Qt.locale("C"), "yyyy-MM-dd") }

    function tick() {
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
        command: [Paths.lib + "/wallpaper-of-the-day"]
        // Só marca o dia como feito se deu certo (sem internet, tenta de novo depois)
        onExited: code => { if (code === 0) { root.lastDaily = day; root.save() } }
    }
}
