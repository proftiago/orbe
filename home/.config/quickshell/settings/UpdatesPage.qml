// Página Atualizações: o que está para atualizar (sistema e AUR), atualizar
// agora (com ponto de restauração automático antes), histórico do que mudou e
// voltar o sistema a um ponto de restauração.
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var info: ({ pending: [], history: [] })
    property bool loading: true
    readonly property string sys: Paths.lib + "/orbe-sistema"
    function reload() { loading = true; infoJob.start(["updates"], r => { page.loading = false; if (r) page.info = r }) }
    Component.onCompleted: reload()
    Job { id: infoJob; app: page.app; script: page.sys }
    Connections { target: Updates; function onUpdatingChanged() { if (!Updates.updating) page.reload() } }
    property bool showAll: false

    // ---- Estado ----
    Card {
        RowLayout {
            Layout.fillWidth: true
            spacing: 16
            Text {
                text: Updates.updating ? "󰚰" : page.info.pending.length ? "󰏕" : "󰄬"
                color: page.info.pending.length && !Updates.updating ? ShellState.accent : ShellState.green
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 34
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: Updates.updating ? I18n.t("Atualizando…")
                        : page.loading ? I18n.t("Procurando atualizações…")
                        : page.info.pending.length ? page.info.pending.length + " " + I18n.t("atualizações disponíveis")
                        : I18n.t("O sistema está em dia")
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 18; font.bold: true
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: I18n.t("Antes de atualizar, o Orbe cria um ponto de restauração. Se algo der errado, dá para voltar.")
                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                }
            }
            PillButton { icon: "󰑐"; label: I18n.t("Procurar"); enabled: !page.loading && !Updates.updating; onActivated: page.reload() }
            PillButton { visible: page.info.pending.length > 0 && !Updates.updating; primary: true; label: I18n.t("Atualizar"); onActivated: Updates.run() }
        }

        // ---- Progresso (atualização em segundo plano, sem terminal) ----
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: 6
            spacing: 8
            visible: Updates.updating || Updates.lastCode >= 0

            Rectangle {
                Layout.fillWidth: true
                height: 8; radius: 4
                color: Qt.rgba(ShellState.fg.r, ShellState.fg.g, ShellState.fg.b, 0.10)
                Rectangle {
                    height: parent.height; radius: parent.radius
                    width: parent.width * Math.max(0.02, Updates.progress / 100)
                    color: Updates.lastCode > 0 ? ShellState.red : Updates.lastCode === 0 ? ShellState.green : ShellState.accent
                    Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: Updates.updating ? Updates.stage
                        : Updates.lastCode === 0 ? (Updates.needsRestart ? I18n.t("Atualizado. Reinicie o computador quando puder.") : I18n.t("Atualizado."))
                        : Updates.lastCode === 126 ? I18n.t("Cancelado: a senha não foi confirmada. Nada foi mudado.")
                        : Updates.stage || I18n.t("A atualização parou com erro.")
                    color: Updates.lastCode > 0 ? ShellState.red : ShellState.textDim
                    font.family: ShellState.uiFont; font.pixelSize: 12
                }
                Text {
                    visible: Updates.updating
                    text: Updates.progress + "%"
                    color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                }
                Text {
                    text: I18n.t("Ver detalhes")
                    color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 12
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Updates.showLog() }
                }
                Text {
                    visible: Updates.lastCode > 0 && Updates.lastCode !== 126
                    text: I18n.t("Tentar no terminal")
                    color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 12
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Updates.runTerminal() }
                }
            }
            // Notícias do Arch desde a última atualização (o terminal mostrava antes de perguntar)
            Repeater {
                model: Updates.news
                Text {
                    required property var modelData
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: "⚠ " + I18n.t("Notícia do Arch:") + " " + modelData.title
                    color: ShellState.orange; font.family: ShellState.uiFont; font.pixelSize: 12
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.openUrlExternally(modelData.link) }
                }
            }
        }
    }

    // ---- Pendentes ----
    Card {
        visible: page.info.pending.length > 0
        title: I18n.t("O que vai mudar")
        Repeater {
            model: page.showAll ? page.info.pending : page.info.pending.slice(0, 8)
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 10
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text { Layout.fillWidth: true; elide: Text.ElideRight; text: modelData.name + (modelData.aur ? "  · AUR" : ""); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                    Text { Layout.fillWidth: true; visible: !!modelData.desc; elide: Text.ElideRight; text: modelData.desc ?? ""; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                }
                Text { text: modelData.old + "  →  " + modelData.new; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11 }
                // Só o AUR atualiza um a um; os do sistema vão juntos (atualização parcial quebra o Arch)
                PillButton {
                    visible: modelData.aur
                    label: I18n.t("Só este")
                    enabled: !Updates.updating
                    onActivated: Updates.runOne(modelData.name)
                }
            }
        }
        Text {
            visible: page.info.pending.some(p => !p.aur)
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: I18n.t("Os pacotes do sistema atualizam todos juntos: no Arch, atualizar só um deles pode quebrar outros programas. Os do AUR podem ir um a um.")
            color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11
        }
        Text {
            visible: page.info.pending.length > 8
            text: page.showAll ? I18n.t("Mostrar menos") : I18n.t("Mostrar todas") + " (" + page.info.pending.length + ")"
            color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 13
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.showAll = !page.showAll }
        }
    }

    // ---- Histórico ----
    Card {
        visible: page.info.history.length > 0
        title: I18n.t("Últimas mudanças no sistema")
        Repeater {
            model: page.info.history
            ColumnLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 2
                SetSep { visible: index > 0 }
                Text {
                    text: {
                        const p = modelData.date.split("-"), d = new Date(+p[0], +p[1] - 1, +p[2])
                        const s = d.toLocaleDateString(I18n.locale, "dddd, d MMM")
                        return s.charAt(0).toUpperCase() + s.slice(1)
                    }
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: [modelData.upgraded ? modelData.upgraded + " " + I18n.t("atualizados") : "",
                           modelData.installed ? modelData.installed + " " + I18n.t("instalados") : "",
                           modelData.removed ? modelData.removed + " " + I18n.t("removidos") : ""].filter(x => x).join("  ·  ")
                          + "  —  " + modelData.pkgs.join(", ") + (modelData.upgraded + modelData.installed + modelData.removed > modelData.pkgs.length ? "…" : "")
                    color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
                    maximumLineCount: 2; elide: Text.ElideRight
                }
            }
        }
    }

    // ---- Voltar ----
    Card {
        title: I18n.t("Se algo deu errado")
        SetRow {
            icon: "󰁯"
            label: I18n.t("Voltar a um ponto de restauração")
            sub: I18n.t("O sistema volta a como estava; seus arquivos pessoais não mudam. O computador reinicia no fim.")
            PillButton { label: I18n.t("Escolher ponto"); onActivated: ShellState.launch(["kitty", "--title", I18n.t("Pontos de restauração"), Paths.lib + "/orbe-restore"]) }
        }
    }
}
