// Campo de texto das páginas (uma linha), com dica quando vazio
import QtQuick
import QtQuick.Layouts
import "../services"

Rectangle {
    id: fd
    property string text: ""
    property string placeholder: ""
    property bool numeric: false
    signal edited(string v)
    Layout.fillWidth: true
    implicitHeight: 32
    radius: 8
    color: Qt.alpha(ShellState.fg, 0.07)
    border.width: inp.activeFocus ? 2 : 0
    border.color: ShellState.accent
    TextInput {
        id: inp
        anchors.fill: parent; anchors.leftMargin: 11; anchors.rightMargin: 11
        verticalAlignment: TextInput.AlignVCenter
        text: fd.text
        onTextEdited: fd.edited(text)
        validator: fd.numeric ? numVal : null
        color: ShellState.fg
        font.family: ShellState.uiFont; font.pixelSize: 13
        clip: true
        Text { anchors.verticalCenter: parent.verticalCenter; visible: !inp.text; text: fd.placeholder; color: ShellState.textFaint; font: inp.font }
    }
    IntValidator { id: numVal; bottom: 1; top: 100 }
}
