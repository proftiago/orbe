// Página Segurança: firewall, Secure Boot, criptografia do disco, quem pode
// mudar o sistema e atalhos para o cofre e as atualizações. Mostra o estado;
// o que mexe no sistema abre num terminal (pede a senha ou o rosto).
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var info: ({ firewall: {}, secureBoot: null, efi: false, encrypted: false, howdySudo: false })
    readonly property string sys: Paths.lib + "/orbe-sistema"
    function reload() { infoJob.start(["security"], r => { if (r) page.info = r }) }
    Component.onCompleted: reload()
    Job { id: infoJob; app: page.app; script: page.sys }
    function terminal(title, cmd) {
        ShellState.launch(["kitty", "--title", title, "sh", "-c", cmd + "; echo; printf '%s' \"$1\"; read -r _", "sh", I18n.t("Pronto. Enter fecha esta janela.")])
        recheck.restart()
    }
    Timer { id: recheck; interval: 15000; onTriggered: page.reload() }

    readonly property int score: (info.firewall?.active ? 1 : 0) + (info.secureBoot ? 1 : 0) + (info.encrypted ? 1 : 0) + 1   // +1: senha + bloqueio

    Card {
        RowLayout {
            Layout.fillWidth: true
            spacing: 16
            Text { text: "󰒃"; color: page.score >= 3 ? ShellState.green : ShellState.orange; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 34 }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { text: page.score >= 3 ? I18n.t("Bem protegido") : I18n.t("Proteção básica"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 18; font.bold: true }
                Text {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: I18n.t("Senha, tela de bloqueio e firewall já protegem o dia a dia. Criptografia e Secure Boot protegem se o notebook for roubado.")
                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                }
            }
        }
    }

    Card {
        title: I18n.t("Proteções")
        SetRow {
            icon: "󰒙"
            label: I18n.t("Firewall")
            sub: page.info.firewall?.active ? I18n.t("Ligado — bloqueia conexões de fora (o celular continua conectando)")
               : page.info.firewall?.tool ? I18n.t("Desligado") : I18n.t("Não instalado")
            subColor: page.info.firewall?.active ? ShellState.green : ShellState.orange
            PillButton {
                visible: page.info.firewall?.tool === "ufw"
                label: page.info.firewall?.active ? I18n.t("Desativar") : I18n.t("Ativar")
                onActivated: page.terminal(I18n.t("Firewall"), page.info.firewall?.active ? "sudo ufw disable" : "sudo ufw enable && sudo systemctl enable --now ufw")
            }
        }
        SetSep {}
        SetRow {
            icon: "󰋊"
            label: I18n.t("Criptografia do disco")
            sub: page.info.encrypted ? I18n.t("Ligada — sem a senha, ninguém lê o disco")
               : I18n.t("Desligada. Para ligar é preciso reinstalar o sistema (o instalador do Orbe vai oferecer). Use o Cofre para o que é sigiloso.")
            subColor: page.info.encrypted ? ShellState.green : ShellState.textFaint
            PillButton { visible: !page.info.encrypted; label: I18n.t("Abrir o Cofre"); onActivated: page.app.page = "privacy" }
        }
        SetSep {}
        SetRow {
            icon: "󰌆"
            label: "Secure Boot"
            sub: !page.info.efi ? I18n.t("Este computador não usa UEFI")
               : page.info.secureBoot ? I18n.t("Ligado — só sistemas assinados dão boot")
               : I18n.t("Desligado. Ligar exige assinar o kernel e o menu de boot (sbctl) e ativar na BIOS; fica para quando o Orbe estiver no Arch puro.")
            subColor: page.info.secureBoot ? ShellState.green : ShellState.textFaint
        }
    }

    Card {
        title: I18n.t("Acesso")
        SetRow {
            icon: "󰄀"
            label: I18n.t("Rosto para confirmar mudanças no sistema")
            sub: page.info.howdySudo ? I18n.t("Ligado no sudo — olhar para a câmera substitui a senha") : I18n.t("Desligado — o sistema sempre pede a senha")
            PillButton { label: I18n.t("Sua conta"); onActivated: page.app.page = "account" }
        }
        SetSep {}
        SetRow {
            icon: "󰌾"
            label: I18n.t("Bloqueio automático")
            sub: I18n.t("Quando a tela bloqueia sozinha")
            PillButton { label: I18n.t("Ajustar"); onActivated: page.app.page = "power" }
        }
        SetSep {}
        SetRow {
            icon: "󰚰"
            label: I18n.t("Atualizações")
            sub: Updates.count > 0 ? Updates.count + " " + I18n.t("pendentes — correções de segurança chegam por elas") : I18n.t("Em dia")
            subColor: Updates.count > 0 ? ShellState.orange : ShellState.green
            PillButton { label: I18n.t("Ver"); onActivated: page.app.page = "updates" }
        }
    }
}
