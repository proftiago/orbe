// Avisa quando o Wi-Fi não consegue conectar (senha errada, rede fora do
// alcance, roteador que não responde…). Vale também para as conexões
// automáticas, que antes falhavam caladas. Lê hypr/scripts/orbe-wifi-watch.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var lastWarned: ({})   // conexão -> hora do último aviso (não repete em 2 min)
    property string current: ""     // rede conectada agora
    signal connected(string name)    // para as Automações (services/Hooks)
    signal disconnected(string name)

    // NMDeviceStateReason -> explicação
    function why(reason) {
        switch (reason) {
        case 7:  return I18n.t("A rede pediu uma senha")
        case 8: case 9: case 10: return I18n.t("Senha incorreta ou a rede recusou a conexão")
        case 11: return I18n.t("O roteador não respondeu")
        case 5: case 6: return I18n.t("Conectou, mas o roteador não entregou um endereço (IP)")
        case 53: return I18n.t("A rede está fora do alcance")
        default: return I18n.t("Não foi possível conectar")
        }
    }

    function failed(reason, conn) {
        const key = conn || "?"
        const now = Date.now()
        if (now - (lastWarned[key] ?? 0) < 120000) return
        const w = Object.assign({}, lastWarned); w[key] = now; lastWarned = w
        Quickshell.execDetached(["notify-send", "-a", "Wi-Fi", "-i", "network-wireless-disconnected",
            conn ? I18n.t("Não conectou em %1").arg(conn) : I18n.t("O Wi-Fi não conectou"), why(reason)])
    }

    Process {
        id: watch
        command: [Paths.lib + "/orbe-wifi-watch"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/^state (\d+) (\d+) (\d+) ?(.*)$/)
                if (!m) return
                const st = parseInt(m[1]), old = parseInt(m[2])
                if (st === 120) root.failed(parseInt(m[3]), m[4])
                else if (st === 100) { root.current = m[4]; root.connected(m[4]) }
                else if ((old === 100 || old === 110) && root.current) { const n = root.current; root.current = ""; root.disconnected(n) }
            }
        }
        // Caiu (NetworkManager reiniciou…): volta em alguns segundos
        onRunningChanged: if (!running) restart.start()
    }
    Timer { id: restart; interval: 5000; onTriggered: watch.running = true }
}
