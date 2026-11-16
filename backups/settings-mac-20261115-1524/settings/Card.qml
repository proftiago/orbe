// Cartão arredondado com título (na cor de destaque) para as páginas
import QtQuick
import QtQuick.Layouts
import "../services"

ColumnLayout {
    id: card
    property string title: ""
    property int padding: 20
    default property alias content: inner.data
    Layout.fillWidth: true
    spacing: 8

    Text {
        visible: card.title !== ""
        Layout.leftMargin: 8
        text: card.title
        color: ShellState.accent
        font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight + card.padding * 2 - 6
        radius: ShellState.rXl
        color: ShellState.s1
        ColumnLayout {
            id: inner
            x: card.padding; y: card.padding - 3
            width: parent.width - card.padding * 2
            spacing: 12
        }
    }
}
