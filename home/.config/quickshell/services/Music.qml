// Música ao vivo na ilha:
// - barrinhas de equalizador ao lado da hora enquanto toca (cava lendo o som
//   de verdade; só roda enquanto há música tocando)
// - quando a música troca, a ilha mostra a capa, o título e o artista
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var levels: [0, 0, 0, 0]      // 0..1 de cada barra
    readonly property bool playing: Media.playing

    Process {
        id: cava
        running: root.playing
        command: ["cava", "-p", Quickshell.env("HOME") + "/.config/quickshell/services/cava.conf"]
        stdout: SplitParser {
            onRead: line => {
                const v = line.split(";").filter(x => x !== "").map(x => Math.min(1, parseInt(x) / 100))
                if (v.length === 4) root.levels = v
            }
        }
        onRunningChanged: if (!running) root.levels = [0, 0, 0, 0]
    }

    // Troca de música: mostra na ilha (não na primeira vez nem com o player aberto)
    readonly property string track: (Media.player?.trackTitle ?? "") + "|" + (Media.player?.trackArtist ?? "")
    property string lastTrack: ""
    property bool ready: false
    Timer { interval: 5000; running: true; onTriggered: { root.ready = true; root.lastTrack = root.track } }
    onTrackChanged: announce.restart()
    // Os metadados chegam em partes (título, depois capa): espera assentar
    Timer {
        id: announce
        interval: 900
        onTriggered: {
            if (!root.ready || root.track === root.lastTrack || !Media.player?.trackTitle) return
            root.lastTrack = root.track
            if (!Media.playing) return
            Island.show("nowplaying", {
                title: Media.player.trackTitle,
                artist: Media.player.trackArtist ?? "",
                art: Media.player.trackArtUrl ?? ""
            }, 3500)
        }
    }
}
