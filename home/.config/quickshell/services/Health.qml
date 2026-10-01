// Checagem depois das atualizações (hypr/scripts/orbe-health).
// O gancho do pacman (/etc/pacman.d/hooks/zz-orbe-health.hook) anota em
// /var/lib/orbe/last-upgrade a hora e os pacotes de cada atualização. Quando
// esse arquivo muda (ou mudou com o shell desligado), roda a checagem; se o
// Quickshell ou o Qt foram atualizados, ela reinicia a ilha com a versão nova.
//   qs ipc call health check    confere agora
//
// Também cuida do Orbe Doctor (hypr/scripts/orbe-doctor): confere o sistema 90 s
// depois de entrar e a cada 6 h; um problema novo aparece na ilha (uma vez por
// dia cada um, nunca com a tela compartilhada). A página Configurações ›
// Diagnóstico mostra tudo e tem os botões de consertar.
// E avisa quando a ilha caiu/travou e o orbe-shell a reabriu.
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

    // ---------- Orbe Doctor ----------
    readonly property string doctorScript: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-doctor"
    property var doctor: null               // { checks: [...], problems, time }
    readonly property bool doctorRunning: doctorProc.running
    property string fixing: ""               // id do conserto em andamento
    function runDoctor() { if (!doctorProc.running) doctorProc.running = true }
    function fixDoctor(id) {
        if (fixProc.running) return
        fixing = id
        fixProc.command = [doctorScript, "fix", id]
        fixProc.running = true
    }
    Process {
        id: doctorProc
        command: [root.doctorScript]
        stdout: StdioCollector {
            onStreamFinished: { try { root.doctor = JSON.parse(text); root.warnNew() } catch (e) {} }
        }
    }
    Process {
        id: fixProc
        onExited: { root.fixing = ""; root.runDoctor() }
    }
    Timer { interval: 90000; running: true; onTriggered: root.runDoctor() }
    Timer { interval: 6 * 3600000; repeat: true; running: true; onTriggered: root.runDoctor() }

    FileView {
        id: seenFile
        path: Quickshell.statePath("doctor-seen.json")
        blockLoading: true
        printErrors: false
    }
    function warnNew() {
        if (ScreenShare.active) return
        const today = new Date().toLocaleDateString(Qt.locale("C"), "yyyy-MM-dd")
        let seen = {}
        try { seen = JSON.parse(seenFile.text() || "{}") } catch (e) {}
        const fresh = (doctor?.checks ?? []).filter(c => c.level !== "ok" && seen[c.id] !== today)
        if (!fresh.length) return
        for (const c of fresh) seen[c.id] = today
        seenFile.setText(JSON.stringify(seen))
        Island.show("doctor", { name: fresh[0].name, detail: fresh[0].detail, level: fresh[0].level,
                                more: doctor.problems - 1 }, 9000)
    }

    // ---------- A ilha foi reaberta pelo orbe-shell ----------
    FileView {
        id: recoveredFile
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/orbe-shell.recovered"
        printErrors: false
        onLoaded: recoveredLater.start()
    }
    Timer {
        id: recoveredLater
        interval: 2500
        onTriggered: {
            const reason = recoveredFile.text().trim()
            Island.show("recovered", { hang: reason === "hang" }, 5000)
            Quickshell.execDetached(["rm", "-f", recoveredFile.path])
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
        function doctor(): void { root.runDoctor() }
    }
}
