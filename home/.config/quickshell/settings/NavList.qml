// Lista de páginas no estilo do macOS (Geral › Sobre, Atualizações…): ícone
// colorido, nome e uma seta; clicar abre a página. Usada nas páginas que
// agrupam outras e nos resultados da busca.
import QtQuick
import QtQuick.Layouts
import "../services"

Rectangle {
    id: nl
    property var app
    property var pages: []
    Layout.fillWidth: true
    visible: pages.length > 0
    implicitHeight: col.implicitHeight
    radius: ShellState.rMd
    color: ShellState.s1
    border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
    Column {
        id: col
        width: parent.width
        Repeater {
            model: nl.pages
            Item {
                id: it
                required property string modelData
                required property int index
                width: col.width; height: 44
                Rectangle {
                    anchors.fill: parent; anchors.margins: 4
                    radius: 8
                    color: area.containsMouse ? Qt.alpha(ShellState.fg, 0.05) : "transparent"
                }
                Rectangle {   // separador começa depois do ícone, como no macOS
                    visible: it.index > 0
                    x: 48; width: parent.width - 48 - 14; height: 1
                    color: Qt.alpha(ShellState.fg, 0.08)
                }
                NavIcon {
                    id: ico
                    x: 14; anchors.verticalCenter: parent.verticalCenter
                    size: 24
                    glyph: nl.app.pageIcon(it.modelData)
                    tint: nl.app.pageColor(it.modelData)
                }
                Text {
                    anchors.left: ico.right; anchors.leftMargin: 11
                    anchors.right: chev.left; anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: nl.app.tabTitles[it.modelData] ?? it.modelData
                    color: ShellState.fg
                    font.family: ShellState.uiFont; font.pixelSize: 13
                }
                Text {
                    id: chev
                    anchors.right: parent.right; anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰅂"
                    color: ShellState.textFaint
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15
                }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: nl.app.go(it.modelData) }
            }
        }
    }
}
