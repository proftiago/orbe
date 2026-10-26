// Letra sincronizada da música tocando (hypr/scripts/orbe-lyrics, base LRCLIB).
// Busca ao trocar de música; `pos` estima a posição entre as atualizações do
// MPRIS (que chegam de segundo em segundo) para a troca de verso cair no tempo.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Acompanha só com o player da ilha ou o Orbe Música abertos
    property bool panelActive: false
    property bool appActive: false
    readonly property bool active: panelActive || appActive
    readonly property var player: Media.player
    readonly property string key: (player?.trackArtist ?? "") + "|" + (player?.trackTitle ?? "")
    onKeyChanged: fetchLater.restart()
    Timer { id: fetchLater; interval: 600; onTriggered: root.fetch() }   // metadados chegam aos poucos

    property var lines: []                // [[segundos, verso], ...]
    property bool loading: false
    readonly property bool available: lines.length > 0

    function fetch() {
        lines = []
        if (!player || !player.trackTitle) return
        proc.running = false
        proc.command = [Paths.lib + "/orbe-lyrics",
                        player.trackArtist ?? "", player.trackTitle, String(Math.round(player.length || 0))]
        loading = true
        proc.running = true
    }
    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false
                try { root.lines = JSON.parse(text).lines ?? [] } catch (e) { root.lines = [] }
            }
        }
    }

    // ---------- Posição ----------
    property real basePos: 0
    property real baseAt: Date.now()
    Connections {
        target: root.player
        function onPositionChanged() { root.basePos = root.player.position; root.baseAt = Date.now() }
    }
    property real pos: 0
    Timer {
        interval: 200; repeat: true
        running: root.active && root.available
        onTriggered: root.pos = root.basePos + (Media.playing ? (Date.now() - root.baseAt) / 1000 : 0)
    }
    // Verso atual: o último que já começou (com um pouco de antecedência)
    readonly property int index: {
        let i = -1
        for (let k = 0; k < lines.length; k++) {
            if (lines[k][0] <= pos + 0.3) i = k
            else break
        }
        return i
    }
    // Clique num verso: a música pula para ele (já move o destaque, sem esperar o MPRIS)
    function seekTo(i) {
        if (!player?.canSeek || i < 0 || i >= lines.length) return
        const t = Math.max(0, lines[i][0] - 0.05)
        player.position = t
        basePos = t; baseAt = Date.now(); pos = t
    }
    readonly property string current: index >= 0 ? lines[index][1] : ""
    readonly property string next: lines[index + 1]?.[1] ?? ""
}
