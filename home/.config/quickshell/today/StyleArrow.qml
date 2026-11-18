// Setinha do seletor de estilo dos widgets (Movable.qml)
import QtQuick
import "../services"

Rectangle {
    property int dir: 1
    property var target                     // o Movable (tem cycleStyle)
    width: 28; height: 28; radius: 14
    color: saA.containsMouse ? ShellState.s3 : "transparent"
    Text { anchors.centerIn: parent; text: parent.dir < 0 ? "󰅁" : "󰅂"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
    MouseArea { id: saA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.target.cycleStyle(parent.dir) }
}
