// Linha de ajuste: ícone opcional, título e explicação à esquerda; o que vier
// dentro (botões, valores) fica à direita.
import QtQuick
import QtQuick.Layouts
import "../services"

RowLayout {
    id: r
    property string icon: ""
    property string label
    property string sub: ""
    property color subColor: ShellState.textFaint
    default property alias trailing: right.data
    Layout.fillWidth: true
    spacing: 12
    Text { visible: r.icon !== ""; text: r.icon; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
    ColumnLayout {
        Layout.fillWidth: true
        Layout.preferredWidth: 1000
        spacing: 0
        Text { Layout.fillWidth: true; text: r.label; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; elide: Text.ElideRight }
        Text { Layout.fillWidth: true; visible: r.sub !== ""; text: r.sub; color: r.subColor; font.family: ShellState.uiFont; font.pixelSize: 11; wrapMode: Text.WordWrap }
    }
    RowLayout { id: right; spacing: 8 }
}
