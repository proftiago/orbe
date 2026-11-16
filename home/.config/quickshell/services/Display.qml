// Monitor externo: estender (padrão) ou duplicar a tela do notebook (para
// apresentar/projetar). O layout em si fica no Hyprland (modules/monitors.lua,
// ORBE_DISPLAY). Ao conectar um monitor, a ilha avisa; um toque duplica.
//   qs ipc call display toggle | mirror | extend
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    property bool mirror: false
    property string external: ""          // descrição do monitor externo ("" = nenhum)

    function set(m) {
        if (!external && m) return
        mirror = m
        Quickshell.execDetached(["hyprctl", "dispatch",
            `(function() ORBE_DISPLAY("${m ? "mirror" : "only"}") return hl.dsp.exec_cmd("true") end)()`])
        Island.show("display", { name: external, mirror: m }, 3000)
    }
    function toggle() { set(!mirror) }

    // Quem está ligado (o espelhado some do "hyprctl monitors", por isso "all")
    function probe() { if (!prober.running) prober.running = true }
    Process {
        id: prober
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = []
                try { list = JSON.parse(text) } catch (e) { return }
                const ext = list.find(m => !/^eDP/.test(m.name))
                const before = root.external
                root.external = ext ? (ext.description.replace(/\s+\S*\d\S*$/, "") || ext.name) : ""
                root.mirror = !!ext && ext.mirrorOf !== "none" && ext.mirrorOf !== undefined
                if (root.ready && root.external && !before)
                    Island.show("display", { name: root.external, connected: true }, 6000)
            }
        }
    }
    property bool ready: false
    Component.onCompleted: { probe(); readyLater.start() }
    Timer { id: readyLater; interval: 3000; onTriggered: root.ready = true }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "monitoradded" || event.name === "monitorremoved") probeLater.restart()
        }
    }
    Timer { id: probeLater; interval: 1200; onTriggered: root.probe() }

    IpcHandler {
        target: "display"
        function toggle(): void { root.toggle() }
        function mirror(): void { root.set(true) }
        function extend(): void { root.set(false) }
        // as duas telas ligadas (notebook + externo)
        function both(): void { Quickshell.execDetached(["hyprctl", "dispatch", `(function() ORBE_DISPLAY("extend") return hl.dsp.exec_cmd("true") end)()`]) }
        function only(): void { root.set(false) }
    }
}
