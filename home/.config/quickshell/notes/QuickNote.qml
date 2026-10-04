// Nota rápida pela ilha (SUPER + SHIFT + N): um campo logo abaixo da ilha.
// Digite (ou dite pelo microfone) e Enter salva uma nota nova sem abrir a
// janela das Notas. Esc fecha.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../services"

Scope {
    id: q
    property var n                        // o Notes.qml
    property bool shown: false

    function toggle() {
        if (shown) { shown = false; return }
        input.text = ""
        shown = true
        focusLater.restart()
    }
    Timer { id: focusLater; interval: 80; onTriggered: input.forceActiveFocus() }
    function save() {
        const t = input.text.trim()
        if (!t) { shown = false; return }
        shown = false
        n.run(["quick", t], p => {
            n.relist()
            Island.show("noteSaved", { text: t, path: p }, 3000)
        })
    }

    PanelWindow {
        visible: q.shown
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: true }
        margins.top: 54
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "orbe-quicknote"
        WlrLayershell.keyboardFocus: q.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"
        implicitWidth: 560
        implicitHeight: 56

        Rectangle {
            anchors.fill: parent
            radius: 28
            color: ShellState.panel

            Text {
                x: 20; anchors.verticalCenter: parent.verticalCenter
                text: "󰎚"
                color: ShellState.accent
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18
            }
            TextInput {
                id: input
                anchors.left: parent.left; anchors.leftMargin: 52
                anchors.right: mic.left; anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                color: ShellState.fg
                selectionColor: ShellState.s5
                font.family: ShellState.uiFont; font.pixelSize: 15
                clip: true
                onAccepted: q.save()
                Keys.onEscapePressed: q.shown = false
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !input.text
                    text: q.n.dictating ? I18n.t("Ouvindo… clique no microfone para parar")
                        : q.n.transcribing ? I18n.t("Escrevendo o que você disse…")
                        : I18n.t("Anote algo e aperte Enter")
                    color: ShellState.textFaint
                    font: input.font
                }
            }
            // Ditado
            Rectangle {
                id: mic
                anchors.right: parent.right; anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 36; height: 36; radius: 18
                color: q.n.dictating ? ShellState.red : micArea.containsMouse ? ShellState.s4 : ShellState.s2
                Text {
                    anchors.centerIn: parent
                    text: q.n.transcribing ? "󰔟" : "󰍬"
                    color: ShellState.fg
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                }
                MouseArea {
                    id: micArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (q.n.dictating) { q.n.stopDictation(); return }
                        q.n.startDictation(t => { input.text = (input.text ? input.text + " " : "") + t; input.forceActiveFocus() })
                    }
                }
            }
        }
    }
}
