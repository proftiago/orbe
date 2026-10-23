// Próximo jogo do time (Flamengo) e onde assistir, para o widget da área de
// trabalho. Os dados vêm do scripts/orbe-futebol (ESPN + futebolnatv). Busca ao
// iniciar e a cada 30 min; durante o jogo, a cada 2 min (placar ao vivo).
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property var game: null              // ver orbe-futebol (null = sem jogo ou sem internet)
    readonly property bool live: game?.state === "in"

    function refresh() { if (!proc.running) proc.running = true }
    Component.onCompleted: refresh()
    Timer { interval: root.live ? 120000 : 1800000; repeat: true; running: true; onTriggered: root.refresh() }

    Process {
        id: proc
        command: [Paths.lib + "/orbe-futebol"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text)
                    if (r.error) root.game = null
                    else root.game = r
                } catch (e) {}                 // sem internet: mantém o último
            }
        }
    }

    // "Hoje 19:30", "Amanhã 16:00", "Dom, 11/10 · 17:30"
    function when(g) {
        if (!g) return ""
        const d = new Date(g.start), now = new Date()
        const hm = Today.time(g.start)             // 24h ou 12h, como o relógio
        const day0 = new Date(now.getFullYear(), now.getMonth(), now.getDate())
        const diff = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - day0) / 86400000)
        if (diff === 0) return I18n.t("Hoje") + " " + hm
        if (diff === 1) return I18n.t("Amanhã") + " " + hm
        const wd = d.toLocaleDateString(I18n.locale, "ddd")
        return wd.charAt(0).toUpperCase() + wd.slice(1).replace(".", "") + ", " + d.toLocaleDateString(I18n.locale, I18n.isPortuguese ? "dd/MM" : "MM/dd") + " · " + hm
    }
    function match(g) {
        if (!g) return ""
        return g.home ? g.team + " x " + g.opponent : g.opponent + " x " + g.team
    }
    // Canais com a grafia de sempre (SPORTV → SporTV)
    function channelNames(g) {
        const fix = { "SPORTV": "SporTV", "PREMIERE FC": "Premiere", "GLOBO": "Globo", "GE TV": "ge tv", "CAZETV": "CazéTV",
                      "PRIME VIDEO": "Prime Video", "DISNEY+": "Disney+", "PARAMOUNT+": "Paramount+", "YOUTUBE": "YouTube", "RECORD": "Record" }
        return (g?.channels ?? []).map(c => fix[c] ?? c)
    }
}
