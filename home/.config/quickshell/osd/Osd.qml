// Volume e brilho aparecem dentro da ilha (services/Island, atividade
// "volume"/"brightness"). Volume é detectado pelo Pipewire; brilho é avisado
// pelo atalho via `qs ipc call osd brightness` (o kernel não notifica).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../services"

Scope {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [ root.sink ] }

    Connections {
        target: root.sink?.audio ?? null
        function onVolumeChanged() { root.showVolume() }
        function onMutedChanged()  { root.showVolume() }
    }

    function showVolume() {
        if (!Island.ready || !sink?.audio) return
        popup("volume", sink.audio.volume, sink.audio.muted)
    }

    FileView { id: cur; path: "/sys/class/backlight/intel_backlight/brightness" }
    FileView { id: max; path: "/sys/class/backlight/intel_backlight/max_brightness" }

    IpcHandler {
        target: "osd"
        function brightness(): void {
            cur.reload(); max.reload()
            // Mesma escala perceptiva do `brightnessctl -e4` usado nos atalhos
            root.popup("brightness", Math.pow(parseInt(cur.text()) / parseInt(max.text()), 1 / 4), false)
        }
    }

    // Com o menu rápido aberto os controles já estão na tela
    function popup(kind, value, muted) {
        if (ShellState.quickSettingsOpen) return
        Island.show(kind, { value: value, muted: muted }, 1600)
    }
}
