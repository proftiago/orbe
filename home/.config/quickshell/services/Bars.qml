// Registro das ilhas (uma por monitor). O comando `qs ipc call island …`
// vai para a ilha do monitor em foco (shell.qml); antes cada ilha registrava
// o seu e só a primeira respondia.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
    id: root
    property var list: []
    function add(b) { list = list.concat([b]) }
    function remove(b) { list = list.filter(x => x !== b) }
    function focused() {
        const name = Hyprland.focusedMonitor?.name
        return list.find(b => b.screen?.name === name) ?? list[0] ?? null
    }
}
