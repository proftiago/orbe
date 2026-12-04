// Canto esquerdo da Lingueta (Bar.qml, barLayout "tab"): as áreas de trabalho
// deste monitor e, quando há música, a capa e o nome dela. Clique na música
// abre o player; clique direito dá play/pause; roda nas bolinhas troca de área.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import "../services"
import "../kit"

Item {
    id: root
    property var screen
    signal mediaClicked()
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property bool hasMedia: Media.player !== null
    implicitWidth: row.implicitWidth + 24
    implicitHeight: 34

    Row {
        id: row
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        Row {
            id: dots
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    readonly property int wsId: index + 1 + (Quickshell.screens.length > 1 && !root.screen.name.startsWith("eDP") ? 5 : 0)
                    readonly property var ws: Hyprland.workspaces.values.find(w => w.id === wsId)
                    readonly property bool focused: root.monitor?.activeWorkspace?.id === wsId
                    readonly property bool occupied: ws !== undefined && ws.toplevels.values.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: focused ? 20 : 8
                    height: 8
                    radius: 4
                    color: focused ? (ShellState.mono ? ShellState.fg : ShellState.accent)
                         : occupied ? ShellState.textDim : ShellState.s4
                    Behavior on width { SpringAnimation { spring: ShellState.springPop; damping: ShellState.dampPop; epsilon: 0.1 } }
                    Behavior on color { ColorAnimation { duration: Kit.durBase } }
                    TapHandler {
                        margin: 5
                        onTapped: Hyprland.dispatch("hl.dsp.focus({ workspace = " + parent.wsId + " })")
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
            WheelHandler {
                onWheel: ev => Hyprland.dispatch(ev.angleDelta.y > 0
                    ? "hl.dsp.focus({ workspace = 'm-1' })"
                    : "hl.dsp.focus({ workspace = 'm+1' })")
            }
        }

        // Separador fininho entre as áreas e a música
        Rectangle {
            visible: root.hasMedia
            anchors.verticalCenter: parent.verticalCenter
            width: 1; height: 14
            color: Qt.alpha(ShellState.fg, 0.14)
        }

        // Música: capa redonda + título (ou só a nota)
        Row {
            id: media
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7
            ClippingRectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 20; height: 20; radius: 10
                color: ShellState.s3
                visible: root.hasMedia
                opacity: Media.playing ? 1 : 0.5
                Image {
                    anchors.fill: parent
                    source: Media.artOf(Media.player)
                    sourceSize: Qt.size(48, 48)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.hasMedia
                text: "󰎆"
                color: ShellState.textFaint
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 15
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.hasMedia
                // Compartilhando a tela, o nome da música fica escondido
                text: ScreenShare.active ? "" : (Media.player?.trackTitle ?? "")
                width: Math.min(implicitWidth, 150)
                elide: Text.ElideRight
                color: Media.playing ? ShellState.fgSoft : ShellState.textDim
                font.family: Theme.font
                font.pixelSize: 12
            }
            TapHandler { onTapped: root.mediaClicked() }
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: Media.player ? Media.player.togglePlaying() : root.mediaClicked()
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }
    }
}
