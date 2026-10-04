// Menu de energia da ilha (SUPER + Esc ou `qs ipc call island power`).
// Sair, reiniciar e desligar pedem um segundo clique (o botão fica vermelho).
import QtQuick
import Quickshell
import "../services"

Column {
    id: root
    signal closeRequested()
    property bool active: false
    onActiveChanged: armed = ""

    property string armed: ""   // ação esperando o segundo clique
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }

    readonly property string scripts: Quickshell.env("HOME") + "/.config/hypr/scripts/"
    readonly property var actions: [
        { key: "lock",     glyph: "󰌾", label: I18n.t("Bloquear"),  cmd: [scripts + "lock-screen"] },
        { key: "suspend",  glyph: "󰒲", label: I18n.t("Suspender"), cmd: ["systemctl", "suspend"] },
        { key: "logout",   glyph: "󰍃", label: I18n.t("Sair"),      cmd: ["hyprctl", "dispatch", "hl.dsp.exit()"], confirm: true },
        { key: "reboot",   glyph: "󰜉", label: I18n.t("Reiniciar"), cmd: ["systemctl", "reboot"], confirm: true },
        { key: "poweroff", glyph: "󰐥", label: I18n.t("Desligar"),  cmd: ["systemctl", "poweroff"], confirm: true }
    ]

    function activate(a) {
        if (a.confirm && armed !== a.key) { armed = a.key; disarm.restart(); return }
        root.closeRequested()
        ShellState.launch(a.cmd)
    }

    spacing: 12

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 14
        Repeater {
            model: root.actions
            Column {
                id: item
                required property var modelData
                readonly property bool isArmed: root.armed === modelData.key
                spacing: 8
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 58; height: 58; radius: 29
                    color: item.isArmed ? ShellState.red : area.containsMouse ? ShellState.s5 : ShellState.s2
                    Behavior on color { ColorAnimation { duration: 150 } }
                    scale: area.pressed ? 0.92 : area.containsMouse ? 1.06 : 1
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                    Text {
                        anchors.centerIn: parent
                        text: item.modelData.glyph
                        color: ShellState.fg
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 22
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activate(item.modelData)
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: item.isArmed ? I18n.t("Confirmar") : item.modelData.label
                    color: item.isArmed ? ShellState.red : ShellState.fgSoft
                    font.family: Theme.font
                    font.pixelSize: 12
                }
            }
        }
    }
}
