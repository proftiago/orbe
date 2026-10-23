// Página Backup: tudo o que protege seus dados num lugar só — configuração do
// Orbe no GitHub, arquivos no Google Drive, notas no celular e pontos de
// restauração do sistema. Cada um com o estado e um "fazer agora".
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var info: ({ checks: [], lastGit: 0, repo: "" })
    property bool loading: true
    readonly property string sys: Paths.lib + "/orbe-sistema"
    function reload() { loading = true; infoJob.start(["backup"], r => { page.loading = false; if (r) page.info = r }) }
    Component.onCompleted: reload()
    Job { id: infoJob; app: page.app; script: page.sys }

    function check(id) { return info.checks.find(c => c.id === id) ?? null }
    function color(c) { return !c ? ShellState.textFaint : c.level === "ok" ? ShellState.green : c.level === "warn" ? ShellState.orange : ShellState.red }

    // Rodar um backup agora (e recarregar no fim)
    property string running: ""
    Process {
        id: runner
        onExited: code => { page.app.showToast(code === 0 ? I18n.t("Backup feito") : I18n.t("O backup falhou")); page.running = ""; page.reload() }
    }
    function runNow(id, cmd) {
        if (runner.running) return
        running = id
        runner.command = cmd
        runner.running = true
    }

    Card {
        RowLayout {
            Layout.fillWidth: true
            spacing: 16
            Text {
                readonly property bool allOk: page.info.checks.length > 0 && page.info.checks.every(c => c.level === "ok")
                text: page.loading ? "󰔟" : allOk ? "󰄬" : "󰀦"
                color: page.loading ? ShellState.textFaint : allOk ? ShellState.green : ShellState.orange
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 34
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: page.loading ? I18n.t("Conferindo os backups…")
                        : page.info.checks.every(c => c.level === "ok") ? I18n.t("Seus dados estão protegidos") : I18n.t("Algum backup precisa de atenção")
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 18; font.bold: true
                }
                Text {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: I18n.t("Os backups rodam sozinhos todo dia. Aqui você vê quando foi o último e pode fazer um agora.")
                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                }
            }
        }
    }

    Card {
        title: I18n.t("O que é guardado")
        Repeater {
            model: [
                { id: "backup", icon: "󰊤", label: I18n.t("Configuração do Orbe (GitHub)"), now: [Paths.lib + "/orbe-backup"] },
                { id: "files", icon: "󰉋", label: I18n.t("Seus arquivos (Google Drive)"), now: [Paths.lib + "/orbe-files-backup"] },
                { id: "notes-sync", icon: "󰎚", label: I18n.t("Notas no celular (Google Drive)"), now: [Paths.lib + "/orbe-notes-sync"] },
                { id: "drive", icon: "󰊶", label: I18n.t("Conexão com o Google Drive"), now: null },
                { id: "drive-key", icon: "󰌆", label: I18n.t("Chave de acesso ao Drive"), now: null },
                { id: "snapshots", icon: "󰁯", label: I18n.t("Pontos de restauração do sistema"), now: null }
            ].filter(x => page.check(x.id))
            ColumnLayout {
                required property var modelData
                required property int index
                readonly property var c: page.check(modelData.id)
                Layout.fillWidth: true
                spacing: 10
                SetSep { visible: index > 0 }
                SetRow {
                    icon: modelData.icon
                    label: modelData.label
                    sub: c?.detail ?? ""
                    subColor: page.color(c)
                    PillButton {
                        visible: modelData.now !== null
                        label: I18n.t("Fazer agora")
                        busy: page.running === modelData.id
                        enabled: page.running === "" || page.running === modelData.id
                        onActivated: page.runNow(modelData.id, modelData.now)
                    }
                }
            }
        }
    }

    Card {
        title: I18n.t("Voltar no tempo")
        SetRow {
            icon: "󰁯"
            label: I18n.t("Restaurar o sistema")
            sub: I18n.t("Volta o sistema a um ponto de restauração; seus arquivos pessoais não mudam")
            PillButton { label: I18n.t("Escolher ponto"); onActivated: ShellState.launch(["kitty", "--title", I18n.t("Pontos de restauração"), Paths.lib + "/orbe-restore"]) }
        }
        SetSep {}
        SetRow {
            icon: "󰉋"
            label: I18n.t("Arquivo apagado sem querer")
            sub: I18n.t("A lixeira guarda os arquivos apagados pelo Orbe Arquivos")
            PillButton { label: I18n.t("Abrir lixeira"); onActivated: Quickshell.execDetached(["qs", "ipc", "call", "files", "open", "trash:///"]) }
        }
    }
}
