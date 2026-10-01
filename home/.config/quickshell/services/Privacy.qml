// Privacidade e segurança:
// - registro de quem usou a câmera e o microfone (hypr/scripts/orbe-privacy);
//   só confere enquanto a bolinha verde/laranja da ilha está acesa
// - pasta cofre (hypr/scripts/orbe-vault): ~/Cofre criptografada, abre com o
//   rosto ou a senha de login (privacy/VaultDialog.qml) e fecha ao bloquear
// (O bloqueio por proximidade fica em Devices.)
//   qs ipc call vault open | close
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string scripts: Quickshell.env("HOME") + "/.config/hypr/scripts/"

    // ---------- Câmera e microfone ----------
    readonly property bool inUse: Island.camOn || Island.micOn
    // A webcam volta ao padrão ao desligar: reaplica os ajustes (Configurações › Câmera)
    Connections {
        target: Island
        function onCamOnChanged() { if (Island.camOn) Quickshell.execDetached([root.scripts + "orbe-webcam", "apply"]) }
    }
    onInUseChanged: sampler.go()           // começou ou terminou (a última amostra fecha o registro)
    Timer { interval: 5000; repeat: true; running: root.inUse; onTriggered: sampler.go() }
    Process {
        id: sampler
        function go() { if (!running) running = true }
        command: [root.scripts + "orbe-privacy", "sample"]
    }
    property var log: []
    function loadLog() { if (!logProc.running) logProc.running = true }
    Process {
        id: logProc
        command: [root.scripts + "orbe-privacy", "log"]
        stdout: StdioCollector { onStreamFinished: { try { root.log = JSON.parse(text).log } catch (e) {} } }
    }

    // ---------- Cofre ----------
    property bool vaultExists: false
    property bool vaultOpen: false
    readonly property string vaultPath: Quickshell.env("HOME") + "/Cofre"
    property bool dialogShown: false
    property string recovery: ""           // chave de recuperação (só logo depois de criar)
    property string vaultError: ""

    function vaultStatus() { statusProc.running = true }
    Component.onCompleted: vaultStatus()
    Process {
        id: statusProc
        command: [root.scripts + "orbe-vault", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const s = JSON.parse(text); root.vaultExists = s.exists; root.vaultOpen = s.open } catch (e) {}
            }
        }
    }
    function run(args, then) {
        vaultProc.then = then ?? null
        vaultProc.command = [scripts + "orbe-vault"].concat(args)
        vaultProc.running = true
    }
    Process {
        id: vaultProc
        property var then: null
        stdout: StdioCollector {
            onStreamFinished: {
                let r = {}
                try { r = JSON.parse(text) } catch (e) {}
                root.vaultError = r.error ?? ""
                if (vaultProc.then) vaultProc.then(r)
                root.vaultStatus()
            }
        }
    }
    function createVault() { run(["create"], r => { if (r.recovery) recovery = r.recovery }) }
    // Chamado pelo diálogo depois do rosto/senha conferidos
    function unlockVault() {
        run(["open"], r => {
            if (r.open) {
                dialogShown = false
                Quickshell.execDetached(["qs", "ipc", "call", "files", "open", vaultPath])
            }
        })
    }
    function closeVault() { if (vaultOpen) run(["close"]) }
    function openVault() {
        if (vaultOpen) Quickshell.execDetached(["qs", "ipc", "call", "files", "open", vaultPath])
        else dialogShown = true
    }

    IpcHandler {
        target: "vault"
        function open(): void { root.openVault() }
        function close(): void { root.closeVault() }
    }
}
