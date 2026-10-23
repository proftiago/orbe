// Página Conexões: internet (conexões ativas, IP, gateway, DNS), Wi-Fi e
// Bluetooth (os mesmos menus da barra) e impressoras (CUPS).
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../bar"
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var net: ({ connections: [] })
    property var prn: ({ printers: [], default: "", cups: true, hasTool: false })
    function reload() {
        netJob.start(["net-info"], r => { if (r) page.net = r })
        prnJob.start(["printers"], r => { if (r) page.prn = r })
    }
    Component.onCompleted: reload()
    Timer { interval: 5000; repeat: true; running: page.visible; onTriggered: page.reload() }
    Job { id: netJob; app: page.app }
    Job { id: prnJob; app: page.app }
    Job { id: actJob; app: page.app }

    component InfoLine: RowLayout {
        property string k
        property string v
        Layout.fillWidth: true
        visible: v !== ""
        Text { text: parent.k; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13; Layout.preferredWidth: 110 }
        Text { text: parent.v; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; Layout.fillWidth: true; elide: Text.ElideRight }
    }

    // ---- Internet ----
    Card {
        title: "Internet"
        Text {
            visible: page.net.connections.length === 0
            text: I18n.t("Sem conexão")
            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 14
        }
        Repeater {
            model: page.net.connections
            ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 6
                RowLayout {
                    spacing: 10
                    Text {
                        text: modelData.type === "Wi-Fi" ? "󰖩" : "󰈀"
                        color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20
                    }
                    Text { text: modelData.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                    Text { text: modelData.type + " · " + modelData.device; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                }
                InfoLine { k: I18n.t("Endereço IP"); v: modelData.ip }
                InfoLine { k: "Gateway"; v: modelData.gateway }
                InfoLine { k: "DNS"; v: modelData.dns.join(", ") }
                InfoLine { k: "MAC"; v: modelData.mac }
            }
        }
        PillButton {
            icon: "󰏫"
            label: I18n.t("Editar conexões")
            onActivated: ShellState.launch(["kitty", "--class", "nmtui", "-e", "nmtui"])
        }
    }

    // ---- Celular (KDE Connect) ----
    Card {
        title: I18n.t("Celular")
        RowLayout {
            spacing: 12
            Text {
                text: Devices.connected ? "󰄜" : "󰥐"
                color: Devices.connected ? ShellState.accent : ShellState.textFaint
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 26
            }
            ColumnLayout {
                spacing: 2
                Text {
                    text: Devices.phone?.name ?? I18n.t("Nenhum celular pareado")
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true
                }
                Text {
                    text: !Devices.phone ? I18n.t("Instale o KDE Connect no celular, na mesma rede Wi-Fi, e toque em Parear")
                        : !Devices.connected ? I18n.t("Longe ou desconectado")
                        : (Devices.phone.battery >= 0 ? I18n.t("Bateria") + " " + Devices.phone.battery + "%" + (Devices.phone.charging ? " · " + I18n.t("carregando") : "") : I18n.t("Conectado"))
                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                    wrapMode: Text.WordWrap
                    Layout.maximumWidth: 460
                }
            }
        }
        // Bloqueio por proximidade
        RowLayout {
            Layout.fillWidth: true
            visible: Devices.phone !== null
            spacing: 12
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { text: I18n.t("Bloquear quando o celular se afastar"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Se o celular sair da rede e o computador estiver parado há 1 minuto, a tela bloqueia")
                    color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }
            }
            Rectangle {
                implicitWidth: 52; implicitHeight: 30; radius: 15
                color: Devices.proximityLock ? ShellState.accent : ShellState.s4
                Behavior on color { ColorAnimation { duration: 150 } }
                Rectangle {
                    width: 24; height: 24; radius: 12
                    y: 3
                    x: Devices.proximityLock ? parent.width - width - 3 : 3
                    color: Devices.proximityLock ? ShellState.onAccent : ShellState.textDim
                    Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Devices.setProximityLock(!Devices.proximityLock)
                }
            }
        }
        RowLayout {
            spacing: 8
            PillButton {
                visible: Devices.connected
                icon: "󰂞"
                label: I18n.t("Tocar o celular")
                onActivated: Devices.ring()
            }
            PillButton {
                icon: Devices.phone ? "󰒓" : "󰐕"
                primary: !Devices.phone
                label: Devices.phone ? I18n.t("Gerenciar") : I18n.t("Parear um celular")
                onActivated: Devices.openPairing()
            }
        }
    }

    // ---- Wi-Fi e Bluetooth (os mesmos menus da barra) ----
    Card {
        padding: 4
        WifiMenu { Layout.fillWidth: true; width: parent.width; color: "transparent"; active: page.visible }
    }
    Card {
        padding: 4
        BluetoothMenu { Layout.fillWidth: true; width: parent.width; color: "transparent"; active: page.visible }
    }

    // ---- Impressoras ----
    Card {
        title: I18n.t("Impressoras")
        Text {
            visible: !page.prn.cups
            text: I18n.t("O serviço de impressão (CUPS) está desligado")
            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 14
        }
        Text {
            visible: page.prn.cups && page.prn.printers.length === 0
            text: I18n.t("Nenhuma impressora adicionada")
            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 14
        }
        Repeater {
            model: page.prn.printers
            RowLayout {
                id: pr
                required property var modelData
                readonly property bool isDefault: modelData.name === page.prn.default
                Layout.fillWidth: true
                spacing: 10
                Text { text: "󰐪"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20 }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text { text: pr.modelData.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
                    Text {
                        text: pr.modelData.state + (pr.isDefault ? I18n.t(" · padrão") : "")
                        color: pr.isDefault ? ShellState.accent : ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
                    }
                }
                PillButton {
                    visible: !pr.isDefault
                    icon: "󰓒"; label: I18n.t("Padrão")
                    onActivated: actJob.start(["printer-default", pr.modelData.name], () => page.reload())
                }
                PillButton {
                    label: I18n.t("Página de teste")
                    onActivated: actJob.start(["printer-test", pr.modelData.name], () => page.app.showToast(I18n.t("Página de teste enviada")))
                }
                PillButton {
                    danger: true; label: I18n.t("Remover")
                    onActivated: actJob.start(["printer-remove", pr.modelData.name], () => page.reload())
                }
            }
        }
        PillButton {
            visible: page.prn.hasTool
            icon: "󰐕"
            label: I18n.t("Adicionar impressora")
            onActivated: ShellState.launch(["system-config-printer"])
        }
    }
}
