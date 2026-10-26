// Player de mídia em destaque (qualquer app com MPRIS: YouTube Music no
// Chrome, Spotify, navegador...). Prioridade: o que está tocando; senão o
// último que tocou; senão o primeiro disponível.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

Singleton {
    id: root

    readonly property var players: Mpris.players.values
    readonly property var playingNow: players.find(p => p.isPlaying) ?? null
    property var last: null
    onPlayingNowChanged: if (playingNow) last = playingNow

    // Tocando agora › o último que tocou › algum com música carregada › o primeiro
    // (o Chrome com o Meet aberto aparece como player vazio)
    readonly property var player: playingNow
        ?? (last && players.includes(last) ? last : null)
        ?? players.find(p => (p.trackTitle ?? "") !== "")
        ?? players[0] ?? null

    readonly property bool playing: player?.isPlaying ?? false
    readonly property bool hasArt: artOf(player) !== ""
    // Capa da música: a do player; o mpv do YouTube Music (services/YtMusic) não
    // manda capa pelo MPRIS, então vem da faixa que ele está tocando
    function artOf(p) {
        if (!p) return ""
        if (p.trackArtUrl) return p.trackArtUrl
        return YtMusic.artFor(p.metadata?.["xesam:url"] ?? "")
    }

    // O MPRIS não avisa o avanço da posição: pede a cada segundo enquanto toca
    Timer {
        interval: 1000; repeat: true
        running: root.playing
        onTriggered: root.player?.positionChanged()
    }
    readonly property real progress: player && player.length > 0
        ? Math.max(0, Math.min(1, player.position / player.length)) : 0

    function fmt(sec) {
        if (!(sec > 0)) return "0:00"
        const s = Math.floor(sec % 60), m = Math.floor(sec / 60) % 60, h = Math.floor(sec / 3600)
        return (h > 0 ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(s).padStart(2, "0")
    }

    function openYoutubeMusic() {
        ShellState.launch(["google-chrome-stable", "--app=https://music.youtube.com"])
    }
}
