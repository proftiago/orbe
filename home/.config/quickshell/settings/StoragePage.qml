// Página Armazenamento: uso de cada disco, o que mais ocupa na pasta pessoal e
// limpezas (cache de pacotes, órfãos, registros, miniaturas, lixeira). As
// limpezas de sistema pedem a senha (pkexec).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var info: ({ disks: [], dirs: [], cleanups: [] })   // "data" é reservado do Qt
    property string busy: ""
    function reload() { job.start(["storage"], r => { if (r) page.info = r }) }
    Component.onCompleted: reload()
    Job { id: job; app: page.app }
    Job { id: cleanJob; app: page.app; onEnded: page.busy = "" }

    component Bar_: Rectangle {
        property real frac: 0
        property bool warn: true          // vermelho acima de 90% (só para discos)
        Layout.fillWidth: true
        implicitHeight: 12; radius: 6
        color: ShellState.s4
        Rectangle {
            width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, parent.frac)))
            height: parent.height; radius: parent.radius
            color: parent.warn && parent.frac > 0.9 ? ShellState.red : ShellState.accent
            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        }
    }

    Card {
        title: I18n.t("Discos")
        Repeater {
            model: page.info.disks
            ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 6
                RowLayout {
                    Text { text: "󰋊"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
                    Text { Layout.fillWidth: true; text: modelData.mount === "/" ? I18n.t("Sistema (/)") : modelData.mount; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
                    Text { text: modelData.usedH + " de " + modelData.sizeH; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13 }
                }
                Bar_ { frac: modelData.used / modelData.size }
                Text { text: modelData.availH + I18n.t(" livres"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
            }
        }
    }

    Card {
        title: I18n.t("Na sua pasta pessoal")
        Repeater {
            model: page.info.dirs.filter(d => d.bytes > 0)
            ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 4
                RowLayout {
                    Text { text: "󰉋"; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
                    Text { Layout.fillWidth: true; text: modelData.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                    Text { text: modelData.human; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13 }
                }
                Bar_ { implicitHeight: 6; warn: false; frac: page.info.dirs.length ? modelData.bytes / Math.max(1, page.info.dirs[0].bytes) : 0 }
            }
        }
    }

    Card {
        title: I18n.t("Liberar espaço")
        Repeater {
            model: page.info.cleanups
            RowLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 12
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        text: modelData.label + (modelData.size ? "  ·  " + modelData.size : "")
                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14
                    }
                    Text {
                        text: modelData.detail + (modelData.root ? I18n.t("  ·  󰌾 pede a senha") : "")
                        color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
                    }
                }
                PillButton {
                    icon: "󰃢"
                    label: I18n.t("Limpar")
                    enabled: !modelData.empty && modelData.size !== "0 B"
                    busy: page.busy === modelData.id
                    onActivated: {
                        page.busy = modelData.id
                        cleanJob.start(["clean", modelData.id], () => { page.app.showToast(modelData.label + I18n.t(": limpo")); page.reload() })
                    }
                }
            }
        }
    }

    // ---- Backup dos seus arquivos no Google Drive (hypr/scripts/orbe-files-backup) ----
    property var bk: null
    readonly property string bkScript: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-files-backup"
    Process {
        id: bkStatus
        command: [page.bkScript, "status"]
        running: true
        stdout: StdioCollector { onStreamFinished: { try { page.bk = JSON.parse(text) } catch (e) {} } }
    }
    Process {
        id: bkSet
        stdout: StdioCollector { onStreamFinished: { try { page.bk = JSON.parse(text) } catch (e) {} } }
    }
    function bkChange(patch) {
        bkSet.command = [bkScript, "set", JSON.stringify(patch)]
        bkSet.running = true
    }
    Process {
        id: bkRun
        command: ["systemctl", "--user", "start", "orbe-daily.service"]
        onExited: bkStatus.running = true
    }
    function folderLabel(f) {
        return ({ Documents: I18n.t("Documentos"), Desktop: I18n.t("Área de trabalho"), Pictures: I18n.t("Imagens"),
                  Videos: I18n.t("Vídeos"), Music: I18n.t("Músicas"), Projects: I18n.t("Projetos") })[f] ?? f
    }
    function when(t) {
        if (!t) return I18n.t("ainda não feito")
        const d = new Date(t * 1000), today = new Date()
        const time = d.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
        return (d.toDateString() === today.toDateString() ? I18n.t("hoje") : d.toLocaleDateString(I18n.locale, "d MMM")) + ", " + time
    }

    Card {
        title: I18n.t("Backup no Google Drive")
        visible: page.bk !== null
        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: I18n.t("Copiar meus arquivos todo dia")
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14
                }
                Text {
                    Layout.fillWidth: true
                    text: bkRun.running ? I18n.t("Fazendo backup…")
                        : (page.bk?.ok === false ? "󰀦 " + I18n.t("Último backup com erro") : I18n.t("Último backup") + ": " + page.when(page.bk?.last))
                          + "  ·  Drive/" + (page.bk?.dest ?? "")
                    color: page.bk?.ok === false ? ShellState.orange : ShellState.textDim
                    wrapMode: Text.WordWrap
                    font.family: ShellState.uiFont; font.pixelSize: 12
                }
            }
            Toggle_ { on: page.bk?.enabled ?? false; onToggled: page.bkChange({ enabled: !page.bk.enabled }) }
        }
        Flow {
            visible: page.bk?.enabled ?? false
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: (page.bk?.available ?? []).concat(Privacy.vaultExists ? ["__vault"] : [])
                Rectangle {
                    required property string modelData
                    readonly property bool isVault: modelData === "__vault"
                    readonly property bool sel: isVault ? (page.bk?.vault ?? false) : (page.bk?.folders ?? []).includes(modelData)
                    width: fText.implicitWidth + 28; height: 32; radius: 16
                    color: sel ? ShellState.accent : fArea.containsMouse ? ShellState.s3 : ShellState.s2
                    Text {
                        id: fText
                        anchors.centerIn: parent
                        text: (parent.sel ? "󰄬 " : "") + (parent.isVault ? I18n.t("Cofre") : page.folderLabel(parent.modelData))
                        color: parent.sel ? ShellState.onAccent : ShellState.fg
                        font.family: ShellState.uiFont; font.pixelSize: 12
                    }
                    MouseArea {
                        id: fArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (parent.isVault) { page.bkChange({ vault: !page.bk.vault }); return }
                            const f = (page.bk.folders ?? []).slice()
                            const i = f.indexOf(parent.modelData)
                            if (i >= 0) f.splice(i, 1); else f.push(parent.modelData)
                            page.bkChange({ folders: f })
                        }
                    }
                }
            }
        }
        Text {
            Layout.fillWidth: true
            visible: page.bk?.enabled ?? false
            text: I18n.t("O que você apagar ou mudar aqui continua guardado no Drive por 30 dias, na pasta de versões. O cofre vai criptografado.")
            color: ShellState.textFaint
            wrapMode: Text.WordWrap
            font.family: ShellState.uiFont; font.pixelSize: 12
        }
        RowLayout {
            visible: page.bk?.enabled ?? false
            spacing: 8
            PillButton { label: I18n.t("Fazer agora"); icon: "󰁯"; primary: true; busy: bkRun.running; enabled: !bkRun.running; onActivated: bkRun.running = true }
            PillButton {
                label: I18n.t("Abrir no Drive")
                icon: "󰊶"
                onActivated: Quickshell.execDetached(["qs", "ipc", "call", "files", "open", Quickshell.env("HOME") + "/Google Drive/" + (page.bk?.dest ?? "")])
            }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { text: I18n.t("Arrumar a pasta Downloads"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Todo dia, o que tem mais de 1 dia vai para pastas por tipo (Documentos, Imagens, Instaladores…). Instaladores com mais de 30 dias vão para a lixeira.")
                    color: ShellState.textDim
                    wrapMode: Text.WordWrap
                    font.family: ShellState.uiFont; font.pixelSize: 12
                }
            }
            Toggle_ { on: page.bk?.downloads ?? true; onToggled: page.bkChange({ downloads: !(page.bk?.downloads ?? true) }) }
        }
    }

    component Toggle_: Rectangle {
        property bool on: false
        signal toggled()
        implicitWidth: 48; implicitHeight: 28; radius: 14
        color: on ? ShellState.accent : ShellState.s4
        Behavior on color { ColorAnimation { duration: 150 } }
        Rectangle {
            width: 22; height: 22; radius: 11; y: 3
            x: parent.on ? parent.width - width - 3 : 3
            color: parent.on ? ShellState.onAccent : "#ffffff"
            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.toggled() }
    }
}
