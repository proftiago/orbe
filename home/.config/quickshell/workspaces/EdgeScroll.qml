// Borda esquerda da tela para viajar pelas workspaces só com o mouse:
// encoste o cursor na borda esquerda e role a roda (para baixo = próxima,
// para cima = anterior). Um clique na borda abre a visão geral (Overview),
// onde dá para escolher a workspace com o mouse.
// Faixa invisível de 2 px; some quando a workspace está em tela cheia.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: root
    required property var modelData
    screen: modelData

    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property bool fullscreen: monitor?.activeWorkspace?.hasFullscreen ?? false

    visible: !fullscreen
    anchors { top: true; bottom: true; left: true }
    implicitWidth: 2
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "orbe-ws-edge"
    color: "transparent"

    // Rodas "macias" (alta resolução / touchpad) mandam vários pedacinhos;
    // soma até um "clique" de roda (120) para trocar uma workspace por vez.
    property real acc: 0

    function step(dir) {
        Hyprland.dispatch(dir > 0 ? "hl.dsp.focus({ workspace = 'm+1' })"
                                  : "hl.dsp.focus({ workspace = 'm-1' })")
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        onClicked: Quickshell.execDetached(["qs", "ipc", "call", "overview", "toggle"])
        onExited: root.acc = 0
        onWheel: e => {
            root.acc += (e.angleDelta.y !== 0 ? e.angleDelta.y : e.angleDelta.x)
            while (root.acc <= -120) { root.acc += 120; root.step(1) }
            while (root.acc >= 120)  { root.acc -= 120; root.step(-1) }
        }
    }
}
