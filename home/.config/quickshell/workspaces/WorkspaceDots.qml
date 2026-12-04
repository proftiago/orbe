// Barra discreta de workspaces no canto inferior esquerdo de cada monitor.
// Cabe na margem entre as janelas e a borda (não reserva espaço). Clique
// troca de workspace; a roda do mouse navega. Fica meio apagada e acende
// com o mouse em cima.
import QtQuick
import Quickshell
import "../services"
import "../kit"
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: root
    required property var modelData
    screen: modelData

    readonly property var monitor: Hyprland.monitorFor(screen)

    // Mesma divisão do hypr/modules/monitors.lua: notebook 1–5, externo 6–10
    readonly property bool isLaptop: screen.name.startsWith("eDP")
    readonly property var ids: Quickshell.screens.length > 1 && !isLaptop
        ? [6, 7, 8, 9, 10]
        : [1, 2, 3, 4, 5]

    anchors { bottom: true; left: true }
    margins { left: 16; bottom: 3 }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "workspaces"
    color: "transparent"

    implicitWidth: pill.width
    implicitHeight: pill.height

    Rectangle {
        id: pill
        width: row.implicitWidth + 12
        height: 12
        radius: 6
        color: ShellState.bg
        // some com o Launchpad aberto nesta tela
        opacity: LaunchpadState.open && (LaunchpadState.screen?.name ?? "") === root.screen.name ? 0 : hover.hovered ? 1 : 0.55
        Behavior on opacity { NumberAnimation { duration: 180 } }

        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        WheelHandler {
            onWheel: e => Hyprland.dispatch(e.angleDelta.y > 0
                ? "hl.dsp.focus({ workspace = 'm-1' })"
                : "hl.dsp.focus({ workspace = 'm+1' })")
        }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: root.ids
                Rectangle {
                    required property int modelData
                    readonly property var ws: Hyprland.workspaces.values.find(w => w.id === modelData)
                    readonly property bool focused: root.monitor?.activeWorkspace?.id === modelData
                    readonly property bool occupied: ws !== undefined && ws.toplevels.values.length > 0

                    anchors.verticalCenter: parent.verticalCenter
                    width: focused ? 14 : 5
                    height: 5
                    radius: 2.5
                    color: focused ? "#ffffff" : occupied ? ShellState.textDim : ShellState.s5
                    Behavior on width { SpringAnimation { spring: ShellState.springPop; damping: ShellState.dampPop; epsilon: 0.1 } }
                    Behavior on color { ColorAnimation { duration: Kit.durBase } }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -3
                        onClicked: Hyprland.dispatch("hl.dsp.focus({ workspace = " + parent.modelData + " })")
                    }
                }
            }
        }
    }
}
