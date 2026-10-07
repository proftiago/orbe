// Linha com título, explicação e interruptor (usada pelas páginas)
import QtQuick
import QtQuick.Layouts
import "../services"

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
        Text { Layout.fillWidth: true; text: sr.label; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; wrapMode: Text.WordWrap }
        Text { Layout.fillWidth: true; visible: sr.sub !== ""; text: sr.sub; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12; wrapMode: Text.WordWrap }
    }
    Rectangle {
        implicitWidth: 48; implicitHeight: 28; radius: 14
        color: sr.on ? ShellState.accent : ShellState.s4
        Behavior on color { ColorAnimation { duration: 150 } }
        Rectangle {
            width: 22; height: 22; radius: 11
            anchors.verticalCenter: parent.verticalCenter
            x: sr.on ? parent.width - width - 3 : 3
            color: sr.on ? ShellState.onAccent : ShellState.textDim
            Behavior on x { NumberAnimation { duration: 160 } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sr.toggled() }
    }
}
