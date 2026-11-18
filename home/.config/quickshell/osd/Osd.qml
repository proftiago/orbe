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
        // Caps Lock / Num Lock: o atalho só avisa que a tecla foi apertada;
        // o estado vem do teclado principal no Hyprland
        function lockKey(which: string): void {
            lockProc.which = which === "num" ? "numLock" : "capsLock"
            lockDelay.restart()
        }
    }

    // O teclado só destrava na SOLTURA da segunda batida, e o atalho dispara ao
    // apertar: espera a tecla ser solta antes de ler o estado
    Timer { id: lockDelay; interval: 350; onTriggered: lockProc.running = true }
    Process {
        id: lockProc
        property string which: "capsLock"
        property var last: ({})
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let kbs = []
                try { kbs = JSON.parse(text).keyboards || [] } catch (e) { return }
                // Com teclado externo o estado muda só nele: vale o que mudou;
                // senão, o teclado principal
                const prop = lockProc.which
                const prev = lockProc.last[prop] || {}
                const now = {}
                for (const k of kbs) now[k.name] = !!k[prop]
                lockProc.last[prop] = now
                const changed = kbs.find(k => k.name in prev && prev[k.name] !== now[k.name])
                const kb = changed || kbs.find(k => k.main) || kbs[0]
                if (kb) Island.show("lockKey", { which: prop, on: now[kb.name] }, 1600)
            }
        }
    }

    // Caps Lock / Num Lock pelas luzes dos teclados (o atalho do Hyprland não
    // dispara em tecla de trava): orbe-lockwatch avisa "caps 1", "num 0"...
    Process {
        id: lockWatch
        command: ["python3", Paths.lib + "/orbe-lockwatch"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim().split(" ")
                if (p.length !== 2) return
                Island.show("lockKey", { which: p[0] === "num" ? "numLock" : "capsLock", on: p[1] === "1" }, 1600)
            }
        }
        // Caiu? volta sozinho
        onRunningChanged: if (!running) lockRestart.restart()
    }
    Timer { id: lockRestart; interval: 3000; onTriggered: lockWatch.running = true }

    // Com o menu rápido aberto os controles já estão na tela
    function popup(kind, value, muted) {
        if (ShellState.quickSettingsOpen) return
        Island.show(kind, { value: value, muted: muted }, 1600)
    }
}
