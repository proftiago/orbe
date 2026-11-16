// Menu suspenso da barra no estilo do macOS (logo, app, Janela): lista de
// itens com separadores. items = [{ t: "Texto", k: "atalho", run: () => {} } | { sep: true }]
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../services"

PopupWindow {
    id: m
    property var items: []
    property real at: 0                  // x na barra
    property var win                     // janela da barra
    readonly property bool hasIcons: items.some(i => !!i.g)
    anchor.window: win
    anchor.rect.x: at
    anchor.rect.y: 35
    implicitWidth: 270
    implicitHeight: col.implicitHeight + 12
    color: "transparent"
    visible: false
    HyprlandFocusGrab { windows: [m]; active: m.visible; onCleared: m.visible = false }

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: ShellState.light ? Qt.rgba(1, 1, 1, 0.78) : Qt.rgba(0.10, 0.09, 0.14, 0.6)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12)
        GlassRim { anchors.fill: parent; radius: parent.radius; z: 10 }
        Column {
            id: col
            x: 6; y: 6
            width: parent.width - 12
            Repeater {
                model: m.items
                Item {
                    id: it
                    required property var modelData
                    width: col.width
                    height: modelData.sep ? 11 : 26
                    Rectangle {
                        visible: !!it.modelData.sep
                        anchors.centerIn: parent
                        width: parent.width - 16; height: 1
                        color: Qt.alpha(ShellState.fg, 0.12)
                    }
                    Rectangle {
                        visible: !it.modelData.sep
                        anchors.fill: parent
                        radius: 5
                        color: itA.containsMouse && !it.modelData.off ? "#0a84ff" : "transparent"
                        // ícone à esquerda (os menus do Tahoe têm símbolos)
                        Text {
                            x: 9; width: 16
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            visible: !!it.modelData.g
                            text: it.modelData.g ?? ""
                            color: it.modelData.off ? ShellState.textFaint : itA.containsMouse ? "#ffffff" : ShellState.fg
                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13
                        }
                        Text {
                            x: m.hasIcons ? 32 : 10; anchors.verticalCenter: parent.verticalCenter
                            text: it.modelData.t ?? ""
                            color: it.modelData.off ? ShellState.textFaint : itA.containsMouse ? "#ffffff" : ShellState.fg
                            font.family: "Inter"; font.pixelSize: 14
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: it.modelData.k ?? ""
                            color: itA.containsMouse ? Qt.alpha("#ffffff", 0.8) : ShellState.textFaint
                            font.family: "Inter"; font.pixelSize: 12
                        }
                        MouseArea {
                            id: itA
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !it.modelData.off
                            onClicked: { m.visible = false; if (it.modelData.run) it.modelData.run() }
                        }
                    }
                }
            }
        }
    }
}
