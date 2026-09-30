// Rede via nmcli: mostra Wi-Fi/cabo; clique abre o nmtui no terminal
import QtQuick
import Quickshell
import "../services"
import Quickshell.Io

Pill {
    id: root
    property string kind: "none"   // wifi | ethernet | none
    property string name: ""
    property int signal: 0

    onClicked: ShellState.launch(["kitty", "--class", "nmtui", "-e", "nmtui"])

    Process {
        id: proc
        command: ["sh", "-c",
            "nmcli -t -f TYPE,STATE,CONNECTION dev | grep -E '^(wifi|ethernet):connected:' | head -1; " +
            "nmcli -t -f IN-USE,SIGNAL dev wifi list --rescan no 2>/dev/null | grep '^\\*' | cut -d: -f2"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                const dev = (lines[0] || "").split(":")
                root.kind = dev[0] === "wifi" ? "wifi" : dev[0] === "ethernet" ? "ethernet" : "none"
                root.name = dev.slice(2).join(":")
                root.signal = parseInt(lines[1] || "0")
            }
        }
    }
    Timer { interval: 5000; running: true; repeat: true; triggeredOnStart: true; onTriggered: proc.running = true }

    Text {
        text: root.kind === "ethernet" ? "󰈀"
            : root.kind === "none" ? "󰤮"
            : root.signal > 75 ? "󰤨" : root.signal > 50 ? "󰤥" : root.signal > 25 ? "󰤢" : "󰤟"
        color: root.kind === "none" ? Theme.red : Theme.accent
        font.family: Theme.font
        font.pixelSize: Theme.fontSize + 3
    }
    Text {
        text: root.kind === "none" ? "Offline" : root.name
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        elide: Text.ElideRight
        width: Math.min(implicitWidth, 140)
    }
}
