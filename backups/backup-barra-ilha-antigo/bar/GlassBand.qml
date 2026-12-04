// Faixa de vidro da barra do topo (ilha fechada, player e status): fundo do
// painel, luz de cima para baixo, fio claro na borda de cima e pontas redondas.
import QtQuick
import "../services"

Rectangle {
    id: band
    property bool lit: true                // false = some (painel aberto por cima)
    radius: height / 2
    color: ShellState.panel
    border.width: ShellState.panelBorder
    border.color: ShellState.panelEdge
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(ShellState.fg, 0.09) }
            GradientStop { position: 0.5; color: Qt.alpha(ShellState.fg, 0.02) }
            GradientStop { position: 1; color: Qt.alpha("#000000", 0.18) }
        }
        border.width: 1
        border.color: Qt.alpha(ShellState.fg, 0.07)
        Rectangle {
            x: parent.radius; y: 0.5
            width: parent.width - 2 * parent.radius; height: 1
            color: Qt.alpha(ShellState.fg, 0.16)
        }
    }
}
