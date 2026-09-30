// Camada que escurece o wallpaper à noite (services/WallDay). Fica na camada
// de baixo: acima do wallpaper e abaixo de todas as janelas, sem pegar cliques.
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../services"

PanelWindow {
    id: win
    required property var modelData
    screen: modelData

    visible: WallDay.level > 0.005 || shade.opacity > 0.005
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "orbe-wallpaper-dim"
    mask: Region {}
    color: "transparent"

    Rectangle {
        id: shade
        anchors.fill: parent
        color: "#000000"
        opacity: WallDay.level
        Behavior on opacity { NumberAnimation { duration: 4000; easing.type: Easing.InOutSine } }
    }
}
