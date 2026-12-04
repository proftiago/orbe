// Menu de energia da ilha (SUPER + Esc ou `qs ipc call island power`).
// Sair, reiniciar e desligar pedem um segundo clique (o botão fica vermelho).
import QtQuick
import Quickshell
import "../services"
import "../kit"

Column {
    id: root
    signal closeRequested()
    property bool active: false
    onActiveChanged: { armed = ""; sel = 0; if (active) { forceActiveFocus(); focusLater.restart() } }
    Component.onCompleted: { forceActiveFocus(); focusLater.restart() }
    // A ilha só recebe o teclado um instante depois de abrir: pega o foco de novo.
    Timer { id: focusLater; interval: 60; onTriggered: root.forceActiveFocus() }

    // Teclado: ← → (ou ↑ ↓) escolhem, Enter/Espaço confirmam (os perigosos pedem 2×)
    property int sel: 0
    focus: true
    Keys.onLeftPressed: sel = (sel + actions.length - 1) % actions.length
    Keys.onRightPressed: sel = (sel + 1) % actions.length
    Keys.onUpPressed: sel = (sel + actions.length - 1) % actions.length
    Keys.onDownPressed: sel = (sel + 1) % actions.length
    Keys.onTabPressed: sel = (sel + 1) % actions.length
    Keys.onBacktabPressed: sel = (sel + actions.length - 1) % actions.length
    Keys.onReturnPressed: activate(actions[sel])
    Keys.onEnterPressed: activate(actions[sel])
    Keys.onSpacePressed: activate(actions[sel])
    Keys.onEscapePressed: closeRequested()

    property string armed: ""   // ação esperando o segundo clique
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }

    readonly property string scripts: Paths.lib + "/"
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
                required property int index
                readonly property bool picked: root.sel === index
                readonly property bool isArmed: root.armed === modelData.key
                spacing: 8
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 58; height: 58; radius: 29
                    color: item.isArmed ? ShellState.red : area.containsMouse ? ShellState.s5 : ShellState.s2
                    Behavior on color { ColorAnimation { duration: Kit.durBase } }
                    border.width: item.picked ? 2 : 0
                    border.color: item.isArmed ? "#ffffff" : ShellState.accent
                    scale: area.pressed ? 0.92 : area.containsMouse ? 1.06 : 1
                    Behavior on scale { SpringAnimation { spring: 6; damping: ShellState.reduceMotion ? 1 : 0.3 } }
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
                        onContainsMouseChanged: if (containsMouse) root.sel = item.index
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
