// OrbeKit · Anel de foco: aparece em volta do controle quando ele recebe o
// foco pelo teclado (Tab). Coloque dentro do controle: OFocusRing { target: x }
import QtQuick
import "../services"

Rectangle {
    property Item target: parent
    anchors.fill: parent
    anchors.margins: -3
    radius: (target?.radius ?? 8) + 3
    color: "transparent"
    border.width: 2
    border.color: ShellState.mono ? ShellState.fg : ShellState.accent
    visible: target?.activeFocus ?? false
    z: 100
}
