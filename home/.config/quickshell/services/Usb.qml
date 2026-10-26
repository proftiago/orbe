// Pendrives e HDs externos (hypr/scripts/orbe-usb, como o plugin Udiskie do
// Noctalia): ao plugar, a ilha mostra o nome e o tamanho (toque abre no
// Arquivos); a seção "Pendrives" do menu rápido abre, ejeta e destranca os
// criptografados. Ao ejetar, a ilha avisa que já pode tirar.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var volumes: []          // [{ id, name, drive, mounted, path, size, free, encrypted, canEject }]
    property string busy: ""          // id com operação em andamento
    property string error: ""         // último erro (mostrado no menu rápido)
    property string needPassword: ""  // id do criptografado esperando a senha
    property bool started: false

    function fmt(bytes) {
        if (!(bytes > 0)) return ""
        const u = ["B", "KB", "MB", "GB", "TB"]
        let i = 0, v = bytes
        while (v >= 1000 && i < u.length - 1) { v /= 1000; i++ }
        return (v >= 100 || i === 0 ? Math.round(v) : v.toFixed(1)).toLocaleString(I18n.locale) + " " + u[i]
    }
    function label(v) { return v.name || v.drive || I18n.t("Pendrive") }

    Process {
        id: watch
        command: [Paths.lib + "/orbe-usb", "watch"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                let d
                try { d = JSON.parse(line) } catch (e) { return }
                root.volumes = d.volumes ?? []
                if (!root.started) { root.started = true; return }   // os que já estavam plugados não avisam
                for (const id of d.added ?? []) {
                    const v = root.volumes.find(x => x.id === id)
                    if (v) Island.show("usb", { id: v.id, name: root.label(v), size: root.fmt(v.size), encrypted: v.encrypted }, 6000)
                }
                for (const n of d.removed ?? [])
                    if (root.ejected !== n) Island.show("usb", { name: n, removed: true }, 2500)
                root.ejected = ""
            }
        }
        onRunningChanged: if (!running) restart.start()
    }
    Timer { id: restart; interval: 5000; onTriggered: watch.running = true }
    property string ejected: ""        // não avisa "removido" de novo depois do "pode tirar"

    // ---------- Ações ----------
    // Abrir: monta se precisar e mostra no Arquivos
    function open(id) {
        const v = volumes.find(x => x.id === id)
        if (v?.mounted && v.path) { Quickshell.execDetached([Paths.lib + "/files-open", v.path]); return }
        if (v?.encrypted) { needPassword = id; return }   // a senha é pedida no menu rápido
        mountJob.openAfter = true
        mount(id, "")
    }
    function mount(id, password) {
        if (busy) return
        busy = id; error = ""
        mountJob.target = id
        mountJob.password = password
        mountJob.command = password ? [Paths.lib + "/orbe-usb", "mount", id, "-"] : [Paths.lib + "/orbe-usb", "mount", id]
        mountJob.running = true
    }
    Process {
        id: mountJob
        property string target: ""
        property string password: ""
        property bool openAfter: false
        stdinEnabled: true
        onStarted: if (password) { write(password + "\n"); password = "" }
        stdout: StdioCollector {
            onStreamFinished: {
                root.busy = ""
                let r = {}
                try { r = JSON.parse(text) } catch (e) { r = { ok: false } }
                if (r.ok) {
                    root.needPassword = ""
                    if (mountJob.openAfter && r.path) Quickshell.execDetached([Paths.lib + "/files-open", r.path])
                } else if (r.error === "password") {
                    root.needPassword = mountJob.target
                } else {
                    root.error = r.error === "wrongpassword" ? I18n.t("Senha incorreta") : I18n.t("Não foi possível abrir")
                }
                mountJob.openAfter = false
            }
        }
    }
    function eject(id) {
        if (busy) return
        busy = id; error = ""
        ejectJob.target = id
        ejectJob.name = label(volumes.find(x => x.id === id) ?? {})
        ejectJob.command = [Paths.lib + "/orbe-usb", "eject", id]
        ejectJob.running = true
    }
    Process {
        id: ejectJob
        property string target: ""
        property string name: ""
        stdout: StdioCollector {
            onStreamFinished: {
                root.busy = ""
                let r = {}
                try { r = JSON.parse(text) } catch (e) { r = { ok: false } }
                if (r.ok) {
                    root.ejected = ejectJob.name
                    Island.show("usb", { name: ejectJob.name, safe: true }, 3500)
                } else {
                    root.error = r.error === "busy" ? I18n.t("Em uso: feche os arquivos abertos nele") : I18n.t("Não foi possível ejetar")
                }
            }
        }
    }
}
