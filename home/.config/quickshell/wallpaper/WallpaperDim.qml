// Camada de luz do wallpaper dinâmico (services/WallDay). Fica na camada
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
    // O Hyprland põe esta camada logo abaixo da área reservada da ilha (~40 px),
    // mesmo com Ignore, e o topo do wallpaper ficava sem a luz (uma faixa). A
    // camada sobe além da borda; o que fica fora da tela não aparece.
    margins.top: -120
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "orbe-wallpaper-dim"
    mask: Region {}
    color: "transparent"

    // Luz do momento do dia: um tom em cima (céu) e outro embaixo
    Rectangle {
        id: shade
        anchors.fill: parent
        opacity: WallDay.level > 0.005 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 3000 } }
        gradient: Gradient {
            GradientStop { position: 0.0; color: WallDay.tintTop; Behavior on color { ColorAnimation { duration: 4000 } } }
            GradientStop { position: 1.0; color: WallDay.tintBottom; Behavior on color { ColorAnimation { duration: 4000 } } }
        }
    }
}
