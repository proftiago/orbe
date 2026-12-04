// Botão redondo pequeno dos pendrives no menu rápido (abrir, ejetar)
import QtQuick
import "../services"

Rectangle {
    id: ub
    property string glyph
    property string tip
    signal activated()
    implicitWidth: 34; implicitHeight: 34; radius: 17
    color: ubA.containsMouse ? ShellState.s4 : "transparent"
    Text { anchors.centerIn: parent; text: ub.glyph; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
    MouseArea { id: ubA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ub.activated() }
}
