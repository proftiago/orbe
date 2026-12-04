// Volume (Pipewire): role para ajustar, clique para mutar, botão direito abre o Orbe Mixer
import QtQuick
import Quickshell
import "../services"
import Quickshell.Services.Pipewire

Pill {
    id: root
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool muted: sink?.audio?.muted ?? true
    readonly property int vol: Math.round((sink?.audio?.volume ?? 0) * 100)

    PwObjectTracker { objects: [ root.sink ] }

    onClicked: m => {
        if (m.button === Qt.RightButton) Quickshell.execDetached(["qs", "ipc", "call", "mixer", "toggle"])
        else if (sink?.audio) sink.audio.muted = !sink.audio.muted
    }
    onWheel: w => {
        if (!sink?.audio) return
        sink.audio.volume = Math.max(0, Math.min(1, sink.audio.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05)))
    }

    Text {
        text: root.muted ? "󰝟" : root.vol > 60 ? "󰕾" : root.vol > 20 ? "󰖀" : "󰕿"
        color: root.muted ? Theme.red : Theme.accent
        font.family: Theme.font
        font.pixelSize: Theme.fontSize + 3
    }
    Text {
        text: root.vol + "%"
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
    }
}
