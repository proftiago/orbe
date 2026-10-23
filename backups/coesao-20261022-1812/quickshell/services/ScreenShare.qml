// Modo compartilhar tela: quando a tela (ou uma janela) está sendo transmitida
// no Meet/Zoom ou gravada, o Orbe esconde o que é pessoal:
// - balões de notificação (vão direto para a central, sem som)
// - notificações na central (um toque em "Mostrar" revela)
// - nomes dos compromissos na ilha e no calendário
// - o nome do Wi-Fi no menu rápido
// O Hyprland avisa "screencast" também numa captura de tela comum (dura um
// instante), então só conta como compartilhamento depois de 3 segundos.
//   qs ipc call share toggle   (liga/desliga à mão, ex.: projetor)
//   qs ipc call share status
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    property bool casting: false        // transmissão durando mais de 3 s
    property bool manual: false         // ligado à mão (botão do menu rápido)
    readonly property bool active: casting || manual
    property int live: 0                // transmissões abertas agora

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "screencast") return
            const on = event.data.split(",")[0] === "1"
            root.live = Math.max(0, root.live + (on ? 1 : -1))
            if (root.live > 0) { stopDelay.stop(); if (!root.casting) startDelay.restart() }
            else { startDelay.stop(); stopDelay.restart() }
        }
    }
    Timer { id: startDelay; interval: 3000; onTriggered: if (root.live > 0) root.casting = true }
    // Pequena folga ao parar (o Meet reinicia a transmissão ao trocar de aba)
    Timer { id: stopDelay; interval: 1500; onTriggered: root.casting = false }

    onActiveChanged: {
        if (active) Notifs.hideAllPopups()      // balões que já estavam na tela somem
        Island.show("sharing", { on: active }, 2500)
    }

    function toggle() { manual = !manual }

    IpcHandler {
        target: "share"
        function toggle(): void { root.toggle() }
        function status(): string { return root.active ? (root.casting ? "transmitindo" : "ligado à mão") : "desligado" }
    }
}
