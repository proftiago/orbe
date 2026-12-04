// Painel do celular (botão Celular do menu rápido, como o plugin Phone Connect
// do Noctalia), pelo KDE Connect (services/Devices):
// - bateria, carregando, rede (4G/5G) e sinal
// - tocar para achar, enviar a área de transferência, abrir os arquivos do
//   celular no Arquivos (sftp; oferece instalar o sshfs se faltar)
// - mandar um texto ou link (link abre no navegador do celular)
// - mandar SMS pelo número do celular
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

Rectangle {
    id: root
    signal closeRequested()
    property bool active: false

    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property var phone: Devices.phone
    readonly property bool on: Devices.connected
    property bool smsOpen: false

    width: 320
    implicitHeight: col.implicitHeight + 32
    radius: ShellState.panelRadius
    color: ShellState.panel

    onActiveChanged: if (active) { Devices.refresh(); smsOpen = false }

    ColumnLayout {
        id: col
        x: 16; y: 16
        width: parent.width - 32
        spacing: 10

        // ---- Cabeçalho: nome, bateria e rede ----
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            spacing: 10
            Text { text: "󰄜"; color: root.on ? ShellState.accent : ShellState.textDim; font.family: root.iconFont; font.pixelSize: 26 }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true; elide: Text.ElideRight
                    text: root.phone?.name ?? I18n.t("Nenhum celular pareado")
                    color: ShellState.fg; font.family: root.font; font.pixelSize: 16; font.bold: true
                }
                Text {
                    Layout.fillWidth: true; elide: Text.ElideRight
                    text: {
                        if (!root.phone) return I18n.t("Pareie pelo KDE Connect")
                        if (!root.on) return I18n.t("Fora de alcance · abra o KDE Connect no celular")
                        const p = []
                        if (root.phone.battery >= 0) p.push(root.phone.battery + "%" + (root.phone.charging ? " " + I18n.t("carregando") : ""))
                        if (root.phone.network) p.push(root.phone.network)
                        return p.join(" · ") || I18n.t("Conectado")
                    }
                    color: ShellState.textDim; font.family: root.font; font.pixelSize: 12
                }
            }
            // Sinal do celular (0–4 barrinhas)
            Row {
                visible: root.on && (root.phone?.signal ?? -1) >= 0
                spacing: 2
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: 4
                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        anchors.bottom: parent.bottom
                        width: 4; height: 5 + index * 3; radius: 1
                        color: index < (root.phone?.signal ?? 0) ? ShellState.fg : ShellState.s5
                    }
                }
            }
        }

        // ---- Ações rápidas ----
        GridLayout {
            Layout.fillWidth: true
            columns: 3
            columnSpacing: 6; rowSpacing: 6
            enabled: root.on
            opacity: enabled ? 1 : 0.45
            Repeater {
                model: [
                    { id: "ring",  glyph: "󰂞", label: I18n.t("Tocar") },
                    { id: "clip",  glyph: "󰅌", label: I18n.t("Enviar copiado") },
                    { id: "files", glyph: "󰉋", label: Devices.browsing ? I18n.t("Abrindo…") : I18n.t("Arquivos") }
                ]
                Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 64
                    radius: ShellState.rLg
                    color: actA.containsMouse ? ShellState.s3 : ShellState.s2
                    Column {
                        anchors.centerIn: parent
                        spacing: 4
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.parent.modelData.glyph; color: ShellState.fg; font.family: root.iconFont; font.pixelSize: 20 }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.parent.modelData.label; color: ShellState.fg; font.family: root.font; font.pixelSize: 12 }
                    }
                    MouseArea {
                        id: actA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const id = parent.modelData.id
                            if (id === "ring") { Devices.ring(); Devices.say(I18n.t("Tocando…")) }
                            else if (id === "clip") Devices.sendClipboard()
                            else if (id === "files") Devices.browse()
                        }
                    }
                }
            }
        }

        // Falta o sshfs para abrir os arquivos
        RowLayout {
            visible: Devices.needSshfs
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                text: I18n.t("Para ver os arquivos do celular falta um pacote (sshfs).")
                color: ShellState.textDim; font.family: root.font; font.pixelSize: 12
            }
            Rectangle {
                implicitWidth: instT.implicitWidth + 24; implicitHeight: 30; radius: 15
                color: instA.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent
                Text { id: instT; anchors.centerIn: parent; text: I18n.t("Instalar"); color: ShellState.onAccent; font.family: root.font; font.pixelSize: 12; font.bold: true }
                MouseArea { id: instA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Devices.installSshfs() }
            }
        }

        // ---- Texto ou link ----
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 40
            radius: ShellState.rMd
            color: ShellState.s2
            enabled: root.on
            opacity: enabled ? 1 : 0.45
            TextInput {
                id: textIn
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 40
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: ShellState.fg; font.family: root.font; font.pixelSize: 13
                onAccepted: { Devices.shareText(text); text = "" }
                Text { anchors.verticalCenter: parent.verticalCenter; visible: !textIn.text; text: I18n.t("Mandar texto ou link…"); color: ShellState.textFaint; font: textIn.font }
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                text: "󰒊"
                color: textIn.text ? ShellState.accent : ShellState.textFaint
                font.family: root.iconFont; font.pixelSize: 16
                MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: { Devices.shareText(textIn.text); textIn.text = "" } }
            }
        }

        // ---- SMS ----
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 36
            radius: ShellState.rMd
            color: smsA.containsMouse ? ShellState.s2 : "transparent"
            enabled: root.on
            opacity: enabled ? 1 : 0.45
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                Text { text: "󰍦"; color: ShellState.fg; font.family: root.iconFont; font.pixelSize: 16 }
                Text { Layout.fillWidth: true; text: I18n.t("Enviar SMS"); color: ShellState.fg; font.family: root.font; font.pixelSize: 13 }
                Text { text: root.smsOpen ? "󰅃" : "󰅀"; color: ShellState.textDim; font.family: root.iconFont; font.pixelSize: 14 }
            }
            MouseArea { id: smsA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.smsOpen = !root.smsOpen; if (root.smsOpen) numIn.forceActiveFocus() } }
        }
        ColumnLayout {
            visible: root.smsOpen && root.on
            Layout.fillWidth: true
            spacing: 6
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 38; radius: ShellState.rMd
                color: ShellState.s2
                TextInput {
                    id: numIn
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    inputMethodHints: Qt.ImhDialableCharactersOnly
                    color: ShellState.fg; font.family: root.font; font.pixelSize: 13
                    KeyNavigation.tab: smsIn
                    Text { anchors.verticalCenter: parent.verticalCenter; visible: !numIn.text; text: I18n.t("Número (com DDD)"); color: ShellState.textFaint; font: numIn.font }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Math.max(64, smsIn.contentHeight + 20); radius: ShellState.rMd
                color: ShellState.s2
                TextEdit {
                    id: smsIn
                    anchors.fill: parent; anchors.margins: 10
                    wrapMode: TextEdit.Wrap
                    color: ShellState.fg; font.family: root.font; font.pixelSize: 13
                    Text { visible: !smsIn.text; text: I18n.t("Mensagem"); color: ShellState.textFaint; font: smsIn.font }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: smsIn.text.length ? smsIn.text.length + " / 160" : ""; color: ShellState.textFaint; font.family: root.font; font.pixelSize: 12 }
                Rectangle {
                    readonly property bool ok: numIn.text.replace(/[^0-9]/g, "").length >= 8 && smsIn.text.trim() !== ""
                    implicitWidth: sendT.implicitWidth + 28; implicitHeight: 32; radius: 16
                    color: ok ? (sendA.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent) : ShellState.s4
                    Text { id: sendT; anchors.centerIn: parent; text: I18n.t("Enviar"); color: parent.ok ? ShellState.onAccent : ShellState.textDim; font.family: root.font; font.pixelSize: 12; font.bold: true }
                    MouseArea {
                        id: sendA
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: if (parent.ok && Devices.sendSms(numIn.text, smsIn.text)) { smsIn.text = ""; root.smsOpen = false }
                    }
                }
            }
        }

        // Retorno da última ação
        Text {
            visible: Devices.phoneStatus !== ""
            Layout.fillWidth: true; Layout.leftMargin: 4
            wrapMode: Text.WordWrap
            text: Devices.phoneStatus
            color: ShellState.green; font.family: root.font; font.pixelSize: 12
        }

        // Sem celular / fora de alcance: abre o KDE Connect
        Rectangle {
            visible: !root.on
            Layout.fillWidth: true
            implicitHeight: 36; radius: 18
            color: kdeA.containsMouse ? ShellState.s4 : ShellState.s3
            Text { anchors.centerIn: parent; text: root.phone ? I18n.t("Abrir o KDE Connect") : I18n.t("Parear um celular"); color: ShellState.fg; font.family: root.font; font.pixelSize: 12; font.bold: true }
            MouseArea { id: kdeA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Devices.openPairing(); root.closeRequested() } }
        }
    }
}
