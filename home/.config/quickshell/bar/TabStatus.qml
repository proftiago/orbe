// Canto direito da Lingueta (Bar.qml, barLayout "tab"): câmera/microfone em
// uso, Wi-Fi e bateria com a porcentagem. Os dados vêm da bolinha de status
// (StatusBall, passada em `src`), que continua medindo Wi-Fi e bateria.
import QtQuick
import "../services"

Item {
    id: root
    required property var src
    implicitWidth: row.implicitWidth + 26
    implicitHeight: 34

    readonly property color batColor: src.plugged ? ShellState.blue
        : src.level <= 0.2 ? ShellState.red : ShellState.fgSoft

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 10

        // Privacidade: câmera (verde) e microfone (laranja)
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            visible: Island.camShown || Island.micOn
            OrbDot { visible: Island.camShown; width: 7; height: 7; color: ShellState.green; anchors.verticalCenter: parent.verticalCenter }
            OrbDot { visible: Island.micOn; width: 7; height: 7; color: ShellState.orange; anchors.verticalCenter: parent.verticalCenter }
        }
        // Notificações esperando
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: Notifs.count > 0
            width: 7; height: 7; radius: 3.5
            color: ShellState.mono ? ShellState.fg : ShellState.accent
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: !root.src.online ? "󰤮" : ["󰤟", "󰤟", "󰤢", "󰤨"][root.src.bars]
            color: root.src.online ? ShellState.fg : ShellState.textFaint
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 15
        }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.src.hasBattery
            spacing: 4
            Text {
                anchors.verticalCenter: parent.verticalCenter
                readonly property real l: root.src.level
                text: root.src.plugged ? "󰂄" : l > 0.9 ? "󰁹" : l > 0.6 ? "󰂀" : l > 0.3 ? "󰁾" : l > 0.15 ? "󰁼" : "󰂃"
                color: root.batColor
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 15
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round(root.src.level * 100) + "%"
                color: root.batColor
                font.family: Theme.font
                font.pixelSize: 12
                font.features: { "tnum": 1 }
            }
        }
    }
}
