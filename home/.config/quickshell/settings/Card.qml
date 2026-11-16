// Grupo das páginas no estilo do macOS: título cinza pequeno acima e um
// bloco arredondado com borda fina (as linhas de dentro usam SetSep).
import QtQuick
import QtQuick.Layouts
import "../services"

ColumnLayout {
    id: card
    property string title: ""
    property int padding: 16
    default property alias content: inner.data
    Layout.fillWidth: true
    spacing: 7

    Text {
        visible: card.title !== ""
        Layout.leftMargin: 12
        text: card.title
        color: ShellState.textDim
        font.family: ShellState.uiFont; font.pixelSize: 13; font.weight: Font.DemiBold
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight + card.padding * 2 - 4
        radius: ShellState.rMd
        color: ShellState.s1
        border.width: 1
        border.color: Qt.alpha(ShellState.fg, 0.07)
        ColumnLayout {
            id: inner
            x: card.padding; y: card.padding - 2
            width: parent.width - card.padding * 2
            spacing: 11
        }
    }
}
