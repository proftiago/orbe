// Checagem depois das atualizações (hypr/scripts/orbe-health).
// O gancho do pacman (/etc/pacman.d/hooks/zz-orbe-health.hook) anota em
// /var/lib/orbe/last-upgrade a hora e os pacotes de cada atualização. Quando
// esse arquivo muda (ou mudou com o shell desligado), roda a checagem; se o
// Quickshell ou o Qt foram atualizados, ela reinicia a ilha com a versão nova.
//   qs ipc call health check    confere agora
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-health"

    FileView {
        id: upgradeFile
        path: "/var/lib/orbe/last-upgrade"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: debounce.restart()
    }
    // Última atualização já conferida (para não repetir a cada login)
    FileView {
        id: doneFile
        path: Quickshell.statePath("health.json")
        blockLoading: true
        printErrors: false
    }
    Timer {
        id: debounce
        interval: 4000     // espera o pacman terminar de vez
        onTriggered: {
            const lines = upgradeFile.text().trim().split(/\s+/)
            const stamp = lines[0] || ""
            let done = ""
            try { done = JSON.parse(doneFile.text() || "{}").stamp ?? "" } catch (e) {}
            if (!stamp || stamp === done) return
            doneFile.setText(JSON.stringify({ stamp: stamp }))
            const pkgs = lines.slice(1)
            const restart = pkgs.some(p => p === "quickshell" || /^qt6-/.test(p))
            Island.show("health", { running: true }, 0)
            Quickshell.execDetached([root.script].concat(restart ? ["--restart"] : []))
        }
    }

    IpcHandler {
        target: "health"
        function check(): void {
            Island.show("health", { running: true }, 0)
            Quickshell.execDetached([root.script])
        }
        // O script devolve o resultado aqui
        function report(json: string): void {
            let r = {}
            try { r = JSON.parse(json) } catch (e) { return }
            Island.show("health", r, r.ok ? 4500 : 0)
        }
    }
}
