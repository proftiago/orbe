// Botão redondo do player da área de trabalho (today/Widgets.qml)
import QtQuick
import "../services"

Rectangle {
    id: mb
    property string glyph
    property bool big: false
    signal activated()
    implicitWidth: big ? 40 : 32; implicitHeight: implicitWidth
    radius: implicitWidth / 2
    color: big ? "#ffffff" : mbA.containsMouse ? "#26ffffff" : "transparent"
    opacity: enabled ? 1 : 0.4
    scale: mbA.pressed ? 0.9 : 1
    Behavior on scale { SpringAnimation { spring: ShellState.springPop; damping: ShellState.dampPop; epsilon: 0.005 } }
    Text { anchors.centerIn: parent; text: mb.glyph; color: mb.big ? "#000000" : "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: mb.big ? 20 : 18 }
    MouseArea { id: mbA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mb.activated() }
}
