// Página Privacidade: bloqueio por proximidade, pasta cofre e o registro de
// quem usou a câmera e o microfone (services/Privacy.qml e Devices.qml)
import QtQuick
import QtQuick.Layouts
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    Component.onCompleted: { Privacy.loadLog(); Privacy.vaultStatus() }

    function day(t) {
        const d = new Date(t * 1000), today = new Date()
        const y = new Date(); y.setDate(today.getDate() - 1)
        if (d.toDateString() === today.toDateString()) return I18n.t("Hoje")
        if (d.toDateString() === y.toDateString()) return I18n.t("Ontem")
        return d.toLocaleDateString(I18n.locale, "d MMM")
    }
    function hm(t) { return new Date(t * 1000).toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP") }
    function dur(a, b) {
        const m = Math.max(1, Math.round(((b || Date.now() / 1000) - a) / 60))
        return m >= 60 ? Math.floor(m / 60) + " h " + (m % 60) + " min" : m + " min"
    }

    component Switch_: Rectangle {
        property bool on: false
        signal toggled()
        implicitWidth: 48; implicitHeight: 28; radius: 14
        color: on ? ShellState.accent : ShellState.s4
        Behavior on color { ColorAnimation { duration: 150 } }
        Rectangle {
            width: 22; height: 22; radius: 11; y: 3
            x: parent.on ? parent.width - width - 3 : 3
            color: parent.on ? ShellState.onAccent : ShellState.fg
            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.toggled() }
    }

    // ---- Pasta cofre ----
    Card {
        title: I18n.t("Pasta cofre")
        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            Text {
                text: Privacy.vaultOpen ? "󰌿" : "󰌾"
                color: Privacy.vaultOpen ? ShellState.green : ShellState.accent
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 26
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: !Privacy.vaultExists ? I18n.t("Ainda não criada") : Privacy.vaultOpen ? I18n.t("Aberta") : I18n.t("Trancada")
                    color: ShellState.fg
                    font.family: ShellState.uiFont; font.pixelSize: 14
                }
                Text {
                    Layout.fillWidth: true
                    text: I18n.t("~/Cofre, criptografada. Abre com o rosto ou a senha e tranca sozinha ao bloquear a tela.")
                    color: ShellState.textDim
                    wrapMode: Text.WordWrap
                    font.family: ShellState.uiFont; font.pixelSize: 12
                }
            }
            PillButton {
                visible: Privacy.vaultOpen
                label: I18n.t("Trancar")
                icon: "󰌾"
                onActivated: Privacy.closeVault()
            }
            PillButton {
                primary: true
                label: !Privacy.vaultExists ? I18n.t("Criar") : I18n.t("Abrir")
                onActivated: Privacy.openVault()
            }
        }
    }

    // ---- Bloqueio por proximidade ----
    Card {
        title: I18n.t("Bloqueio por proximidade")
        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: Devices.phone ? Devices.phone.name + " · " + (Devices.connected ? I18n.t("por perto") : I18n.t("longe ou desconectado"))
                                        : I18n.t("Nenhum celular pareado")
                    color: ShellState.fg
                    font.family: ShellState.uiFont; font.pixelSize: 14
                }
                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Bloqueia a tela quando o celular se afasta e você está há 1 minuto sem mexer no computador.")
                    color: ShellState.textDim
                    wrapMode: Text.WordWrap
                    font.family: ShellState.uiFont; font.pixelSize: 12
                }
            }
            Switch_ {
                on: Devices.proximityLock
                opacity: Devices.phone ? 1 : 0.4
                onToggled: if (Devices.phone) Devices.setProximityLock(!Devices.proximityLock)
            }
        }
    }

    // ---- Câmera e microfone ----
    Card {
        title: I18n.t("Câmera e microfone")
        Text {
            Layout.fillWidth: true
            text: I18n.t("Quem usou nos últimos 30 dias. A bolinha verde (câmera) e a laranja (microfone) ao lado da hora mostram quando estão em uso.")
            color: ShellState.textDim
            wrapMode: Text.WordWrap
            font.family: ShellState.uiFont; font.pixelSize: 12
        }
        Text {
            visible: Privacy.log.length === 0
            text: I18n.t("Nenhum uso registrado ainda")
            color: ShellState.textFaint
            font.family: ShellState.uiFont; font.pixelSize: 13
        }
        Repeater {
            model: Privacy.log.slice(0, 40)
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 12
                Rectangle {
                    implicitWidth: 8; implicitHeight: 8; radius: 4
                    color: modelData.kind === "camera" ? ShellState.green : ShellState.orange
                }
                Text {
                    Layout.preferredWidth: 150
                    text: modelData.app
                    color: ShellState.fg
                    elide: Text.ElideRight
                    font.family: ShellState.uiFont; font.pixelSize: 13
                }
                Text {
                    Layout.preferredWidth: 90
                    text: modelData.kind === "camera" ? I18n.t("Câmera") : I18n.t("Microfone")
                    color: ShellState.textDim
                    font.family: ShellState.uiFont; font.pixelSize: 12
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    text: page.day(modelData.start) + ", " + page.hm(modelData.start)
                          + " · " + (modelData.end ? page.dur(modelData.start, modelData.end) : I18n.t("agora"))
                    color: modelData.end ? ShellState.fgSoft : ShellState.green
                    font.family: ShellState.uiFont; font.pixelSize: 12
                    font.features: { "tnum": 1 }
                }
            }
        }
    }
}
