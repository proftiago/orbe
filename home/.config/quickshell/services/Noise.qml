// Microfone sem ruído (hypr/scripts/orbe-noise): botão "Sem ruído" do menu
// rápido. Ligado, os apps recebem o microfone já filtrado; fica ligado de
// um login para o outro.
//   qs ipc call noise toggle
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool on: false
    property bool busy: proc.running
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-noise"

    function run(cmd) { if (!proc.running) { proc.command = [script, cmd]; proc.running = true } }
    function toggle() { run("toggle") }
    Process {
        id: proc
        stdout: StdioCollector { onStreamFinished: { try { root.on = JSON.parse(text).on } catch (e) {} } }
    }
    // Ao entrar: liga de novo se estava ligado (espera o PipeWire)
    Timer { interval: 5000; running: true; onTriggered: root.run("restore") }

    IpcHandler {
        target: "noise"
        function toggle(): void { root.toggle() }
    }
}
