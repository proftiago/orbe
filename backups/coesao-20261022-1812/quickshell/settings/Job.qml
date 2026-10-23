// Roda um comando do hyprsettings.py e entrega o JSON da saída (ou mostra o
// erro no aviso do app). Espera a saída terminar E o processo sair, porque os
// dois eventos não têm ordem garantida.
import QtQuick
import Quickshell.Io
import "../services"

Process {
    id: job
    property var app
    property string script: ""            // outro script (padrão: o hyprsettings.py do app)
    property var callback: null
    signal ended(bool ok)                // depois de tratar o resultado (sucesso ou erro)
    property int pendingEvents: 0
    property int exitCode: 0

    function start(args, cb) {
        if (running) return false
        command = (script ? [script] : ["python3", app.script]).concat(args)
        callback = cb ?? null
        pendingEvents = 2
        running = true
        return true
    }
    function finish() {
        if (--pendingEvents > 0) return
        if (exitCode === 0) {
            let r = null
            try { r = JSON.parse(out.text) } catch (e) {}
            if (callback) callback(r)
        } else {
            const lines = err.text.trim().split("\n")
            app.showToast(lines[lines.length - 1] || I18n.t("Falhou"))
        }
        ended(exitCode === 0)
    }
    stdout: StdioCollector { id: out; onStreamFinished: job.finish() }
    stderr: StdioCollector { id: err }
    onExited: code => { exitCode = code; finish() }
}
