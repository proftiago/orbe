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
        Text { Layout.fillWidth: true; text: sr.label; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; wrapMode: Text.WordWrap }
        Text { Layout.fillWidth: true; visible: sr.sub !== ""; text: sr.sub; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11; wrapMode: Text.WordWrap }
    }
    Rectangle {
        implicitWidth: 42; implicitHeight: 24; radius: 12
        color: sr.on ? ShellState.accent : ShellState.s4
        Behavior on color { ColorAnimation { duration: 150 } }
        Rectangle {
            width: 20; height: 20; radius: 10
            anchors.verticalCenter: parent.verticalCenter
            x: sr.on ? parent.width - width - 2 : 2
            color: sr.on ? ShellState.onAccent : "#ffffff"
            Behavior on x { NumberAnimation { duration: 160 } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sr.toggled() }
    }
}
