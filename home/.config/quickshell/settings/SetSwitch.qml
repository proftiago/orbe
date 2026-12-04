// Linha com título, explicação e interruptor (usada pelas páginas)
import QtQuick
import QtQuick.Layouts
import "../services"
import "../kit"

RowLayout {
    id: sr
    property string label
    property string sub: ""
    property bool on
    signal toggled()
    Layout.fillWidth: true
    ColumnLayout {
        Layout.fillWidth: true
        Layout.preferredWidth: 1000   // empurra o interruptor para a direita
        spacing: 0
        Text { Layout.fillWidth: true; text: sr.label; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; wrapMode: Text.WordWrap }
        Text { Layout.fillWidth: true; visible: sr.sub !== ""; text: sr.sub; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12; wrapMode: Text.WordWrap }
    }
    OSwitch {
        on: sr.on
        onToggled: sr.toggled()
    }
}
