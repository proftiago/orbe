// Página Conta: foto e nome do usuário, senha, rosto (Howdy) e as contas
// ligadas ao Orbe (Google Drive e agenda).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var info: ({ user: "", name: "", admin: false, avatar: "", shell: "", howdy: {}, google: {} })
    readonly property string sys: Paths.lib + "/orbe-sistema"
    function reload() { infoJob.start(["account"], r => { if (r) page.info = r }) }
    Component.onCompleted: reload()
    Job { id: infoJob; app: page.app; script: page.sys }
    property int avatarRev: 0
    Job { id: avatarJob; app: page.app; script: page.sys }

    // Escolher a foto
    Process {
        id: picker
        command: ["zenity", "--file-selection", "--title=" + I18n.t("Foto do usuário"), "--file-filter=" + I18n.t("Imagens") + " | *.png *.jpg *.jpeg *.webp"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim()
                if (f) avatarJob.start(["avatar", f], r => { if (r) { page.info = r; page.avatarRev++ } })
            }
        }
    }
    // Comandos de terminal (senha, rosto): abrem no kitty
    function terminal(title, cmd) {
        ShellState.launch(["kitty", "--title", title, "sh", "-c", cmd + "; echo; printf '%s' \"$1\"; read -r _", "sh", I18n.t("Pronto. Enter fecha esta janela.")])
    }

    // ---- Usuário ----
    Card {
        RowLayout {
            Layout.fillWidth: true
            spacing: 18
            Item {
                implicitWidth: 84; implicitHeight: 84
                Rectangle {
                    anchors.fill: parent; radius: 42
                    color: Qt.hsla((page.info.name.charCodeAt(0) || 0) * 37 % 360 / 360, 0.45, 0.35, 1)
                    visible: !avatar.visible
                    Text { anchors.centerIn: parent; text: (page.info.name || "?").charAt(0).toUpperCase(); color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 36; font.bold: true }
                }
                Image {
                    id: avatar
                    anchors.fill: parent
                    visible: page.info.avatar !== "" && status === Image.Ready
                    source: page.info.avatar ? "file://" + page.info.avatar + "?" + page.avatarRev : ""
                    sourceSize: Qt.size(168, 168)
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                }
                // Recorte redondo (moldura da cor do fundo do cartão)
                Rectangle { anchors.fill: parent; anchors.margins: -12; radius: width / 2; color: "transparent"; border.width: 12; border.color: ShellState.s1; visible: avatar.visible }
                Rectangle {
                    anchors.right: parent.right; anchors.bottom: parent.bottom
                    width: 28; height: 28; radius: 14
                    color: phA.containsMouse ? ShellState.accent : ShellState.s3
                    Text { anchors.centerIn: parent; text: "󰄀"; color: phA.containsMouse ? ShellState.onAccent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13 }
                    MouseArea { id: phA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (!picker.running) picker.running = true }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { text: page.info.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true }
                Text { text: page.info.user + "  ·  " + (page.info.admin ? I18n.t("Administrador") : I18n.t("Usuário padrão")); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13 }
                Text { text: I18n.t("A foto aparece na tela de login e na tela de bloqueio"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
            }
        }
    }

    // ---- Entrar ----
    Card {
        title: I18n.t("Como entrar")
        SetRow {
            icon: "󰌾"
            label: I18n.t("Senha")
            sub: I18n.t("Usada no login, no bloqueio e para mudanças no sistema")
            PillButton { label: I18n.t("Trocar"); onActivated: page.terminal(I18n.t("Trocar senha"), "passwd") }
        }
        SetSep {}
        SetRow {
            icon: "󰄀"
            label: I18n.t("Reconhecimento de rosto")
            sub: !page.info.howdy?.installed ? I18n.t("Não instalado")
               : page.info.howdy?.sudo ? I18n.t("Ativo no login, no bloqueio e no sudo") : I18n.t("Instalado, mas ainda não ativo")
            subColor: page.info.howdy?.sudo ? ShellState.green : ShellState.textFaint
            PillButton {
                visible: page.info.howdy?.installed ?? false
                label: I18n.t("Cadastrar rosto")
                onActivated: page.terminal(I18n.t("Cadastrar rosto"), "sudo howdy add")
            }
            PillButton {
                visible: page.info.howdy?.installed ?? false
                label: I18n.t("Testar")
                onActivated: page.terminal(I18n.t("Testar rosto"), "sudo howdy test")
            }
        }
        SetSep {}
        SetRow {
            icon: "󰒃"
            label: I18n.t("Tela de bloqueio")
            sub: I18n.t("Visual, relógio e widgets")
            PillButton { label: I18n.t("Personalizar"); onActivated: page.app.page = "lockscreen" }
        }
    }

    // ---- Contas ----
    Card {
        title: I18n.t("Contas ligadas")
        SetRow {
            icon: "󰊶"
            label: "Google Drive"
            sub: page.info.google?.drive ? I18n.t("Conectado — backup dos arquivos e notas no celular") : I18n.t("Não conectado")
            subColor: page.info.google?.drive ? ShellState.green : ShellState.textFaint
            PillButton { label: I18n.t("Backup"); onActivated: page.app.page = "backup" }
        }
        SetSep {}
        SetRow {
            icon: "󰃭"
            label: I18n.t("Agenda (Google Agenda)")
            sub: page.info.google?.calendar ? I18n.t("Conectada — compromissos na ilha, no Aulas e na tela de bloqueio") : I18n.t("Não conectada")
            subColor: page.info.google?.calendar ? ShellState.green : ShellState.textFaint
            PillButton { label: page.info.google?.calendar ? I18n.t("Trocar link") : I18n.t("Conectar"); onActivated: { calBox.visible = !calBox.visible; if (calBox.visible) calIn.forceActiveFocus() } }
        }
        ColumnLayout {
            id: calBox
            visible: false
            Layout.fillWidth: true
            spacing: 6
            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: I18n.t("No Google Agenda (computador): Configurações › clique na sua agenda › \"Endereço secreto no formato iCal\". Copie e cole aqui.")
                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 38; radius: 19
                color: ShellState.s0
                TextInput {
                    id: calIn
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                    verticalAlignment: TextInput.AlignVCenter
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                    clip: true
                    echoMode: TextInput.Password          // o link é secreto
                    onAccepted: {
                        const u = text.trim()
                        if (!/^(https|webcal):\/\//.test(u)) { page.app.showToast(I18n.t("Cole o endereço que começa com https://")); return }
                        Quickshell.execDetached([Paths.lib + "/orbe-info", "set-calendar", u])
                        text = ""; calBox.visible = false
                        page.app.showToast(I18n.t("Agenda conectada"))
                        reloadLater.restart()
                    }
                    Text { anchors.verticalCenter: parent.verticalCenter; visible: !calIn.text; text: I18n.t("Colar o endereço secreto e apertar Enter"); color: ShellState.textFaint; font: calIn.font }
                }
            }
        }
        Timer { id: reloadLater; interval: 1500; onTriggered: { page.reload(); Info.refresh() } }
    }
}
