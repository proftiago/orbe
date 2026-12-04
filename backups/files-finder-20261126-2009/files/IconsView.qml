// Visualização Ícones: grade de ícones/miniaturas com o nome embaixo; o nome
// selecionado ganha uma pílula na cor de destaque (como no Finder). O tamanho
// vem do controle na barra de status (Ctrl +/-).
import QtQuick
import "../services"

GridView {
    id: gv
    property var fm
    property var menu
    property var root

    anchors.fill: parent
    anchors.margins: 10
    readonly property int minCell: fm.iconSize + 44
    readonly property int columns: Math.max(1, Math.floor(width / minCell))
    cellWidth: Math.floor(width / columns)
    cellHeight: fm.iconSize + 62
    model: fm.entries
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    reuseItems: true
    Connections { target: gv.fm; function onEnsureVisible(i) { gv.positionViewAtIndex(i, GridView.Contain) } }
    RubberBand {
        view: gv; fm: gv.fm; menu: gv.menu; root: gv.root
        rectOf: i => Qt.rect((i % gv.columns) * gv.cellWidth + 4, Math.floor(i / gv.columns) * gv.cellHeight + 4, gv.cellWidth - 8, gv.cellHeight - 8)
    }

    delegate: Item {
        id: cell
        required property var modelData
        required property int index
        readonly property var e: modelData
        readonly property bool sel: gv.fm.isSel(e)
        readonly property bool isCut: gv.fm.clip.cut && gv.fm.clip.paths.includes(e.path)
        width: gv.cellWidth
        height: gv.cellHeight

        Rectangle {
            anchors.fill: parent
            anchors.margins: 4
            radius: ShellState.rLg
            color: drop.over ? ShellState.s4 : cell.sel ? Qt.rgba(ShellState.accent.r, ShellState.accent.g, ShellState.accent.b, 0.14)
                 : mouse.containsMouse ? ShellState.s0 : "transparent"
        }
        FileIcon {
            id: cellIcon
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10
            size: gv.fm.iconSize
            e: cell.e
            opacity: cell.isCut || cell.e.hidden ? 0.45 : 1
        }
        TagDots {
            anchors.right: cellIcon.right
            anchors.bottom: cellIcon.bottom
            tags: cell.e.tags ?? []
            size: 11
        }
        // Nome: pílula na cor de destaque quando selecionado
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: gv.fm.iconSize + 18
            width: Math.min(nameText.implicitWidth, parent.width - 16) + 12
            height: nameText.height + 4
            radius: ShellState.rSm
            color: cell.sel ? ShellState.accent : "transparent"
            Text {
                id: nameText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, cell.width - 16)
                horizontalAlignment: Text.AlignHCenter
                text: cell.e.name
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideMiddle
                color: cell.sel ? ShellState.onAccent : ShellState.fg
                font.family: gv.fm.font; font.pixelSize: 12
            }
        }
        ItemMouse { id: mouse; anchors.fill: parent; e: cell.e; fm: gv.fm; menu: gv.menu; root: gv.root }
        FolderDrop { id: drop; anchors.fill: parent; e: cell.e; fm: gv.fm; root: gv.root }
    }
}
