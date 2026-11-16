// Barra lateral dos apps do Orbe no estilo do macOS Tahoe: painel flutuante
// arredondado, um pouco mais claro que a janela. O conteúdo vai numa coluna.
//   MacSidebar { Layout.preferredWidth: 230; MacNavRow { … } … }
import QtQuick
import QtQuick.Layouts
import "../services"

Rectangle {
    id: ms
    default property alias content: col.data
    property int pad: 10
    property alias spacing: col.spacing
    Layout.fillHeight: true
    Layout.fillWidth: false
    Layout.margins: 8
    Layout.rightMargin: 0
    radius: ShellState.rLg
    color: Qt.alpha(ShellState.fg, ShellState.light ? 0.035 : 0.045)
    border.width: 1
    border.color: Qt.alpha(ShellState.fg, 0.07)
    clip: true
    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: ms.pad
        anchors.topMargin: ms.pad + 2
        spacing: 1
    }
}
