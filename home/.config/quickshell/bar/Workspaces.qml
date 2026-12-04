// Workspaces do Hyprland: clique para ir, role para navegar
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../services"
import "../kit"

Pill {
    id: root
    property var screen
    readonly property var monitor: Hyprland.monitorFor(screen)

    onWheel: w => Hyprland.dispatch(w.angleDelta.y > 0
        ? "hl.dsp.focus({ workspace = 'm-1' })"
        : "hl.dsp.focus({ workspace = 'm+1' })")

    Repeater {
        model: 5
        Rectangle {
            required property int index
            readonly property int wsId: index + 1 + (Quickshell.screens.length > 1 && !root.screen.name.startsWith("eDP") ? 5 : 0)
            readonly property var ws: Hyprland.workspaces.values.find(w => w.id === wsId)
            readonly property bool focused: root.monitor?.activeWorkspace?.id === wsId
            readonly property bool occupied: ws !== undefined && ws.toplevels.values.length > 0

            visible: true
            width: focused ? 26 : 10
            height: 10
            radius: 5
            anchors.verticalCenter: parent?.verticalCenter
            color: focused ? Theme.accent : occupied ? Theme.accent2 : Theme.overlay
            Behavior on width { SpringAnimation { spring: ShellState.springPop; damping: ShellState.dampPop; epsilon: 0.1 } }
            Behavior on color { ColorAnimation { duration: Kit.durBase } }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                onClicked: Hyprland.dispatch("hl.dsp.focus({ workspace = " + wsId + " })")
            }
        }
    }
}
