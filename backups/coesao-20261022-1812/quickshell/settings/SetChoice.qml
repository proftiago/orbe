// Escolha em pílulas: model = [[valor, texto], …]
import QtQuick
import "../services"

Flow {
    id: ch
    property var model: []
    property var value
    signal picked(var v)
    spacing: 6
    Repeater {
        model: ch.model
        Rectangle {
            required property var modelData
            readonly property bool sel: String(ch.value) === String(modelData[0])
            width: cT.implicitWidth + 26; height: 32; radius: 16
            color: sel ? ShellState.accent : cA.containsMouse ? ShellState.s3 : ShellState.s2
            Text { id: cT; anchors.centerIn: parent; text: parent.modelData[1]; color: parent.sel ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: parent.sel }
            MouseArea { id: cA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ch.picked(parent.modelData[0]) }
        }
    }
}
