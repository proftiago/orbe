// Botão em pílula da gaveta do YouTube Music (music/YtPanel)
import QtQuick
import "../services"

Rectangle {
    id: pl
    property string label
    property bool primary: false
    signal activated()
    width: plT.implicitWidth + 24; height: 30; radius: 15
    color: primary ? (plA.containsMouse ? "#e6ffffff" : "#ffffff") : plA.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.1)
    Text { id: plT; anchors.centerIn: parent; text: pl.label; color: pl.primary ? "#000000" : "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: pl.primary }
    MouseArea { id: plA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pl.activated() }
}
