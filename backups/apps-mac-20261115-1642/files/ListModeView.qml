// Visualização Lista: nome, tamanho, tipo e data (clique no cabeçalho para
// ordenar; de novo inverte). Linhas alternadas, seleção na cor de destaque.
import QtQuick
import QtQuick.Layouts
import "../services"

Item {
    id: lv
    property var fm
    property var menu
    property var root
    // Larguras: o nome fica com o que sobrar (no mínimo metade)
    readonly property int wSize: 90
    readonly property int wType: Math.max(90, Math.min(170, (width - 24) * 0.18))
    readonly property int wDate: Math.max(110, Math.min(170, (width - 24) * 0.2))
    readonly property int wName: width - 24 - wSize - wType - wDate
    readonly property var cols: [["name", I18n.t("Nome"), wName], ["size", I18n.t("Tamanho"), wSize], ["type", I18n.t("Tipo"), wType], ["mtime", I18n.t("Modificado"), wDate]]

    // Cabeçalho
    Row {
        id: header
        x: 12; y: 4
        width: parent.width - 24
        height: 32
        Repeater {
            model: lv.cols
            Item {
                required property var modelData
                width: modelData[2]
                height: 32
                Text {
                    x: modelData[0] === "name" ? 48 : 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData[1] + (lv.fm.sortKey === modelData[0] ? (lv.fm.sortAsc ? "  ↑" : "  ↓") : "")
                    color: lv.fm.sortKey === modelData[0] ? ShellState.accent : ShellState.textFaint
                    font.family: lv.fm.font; font.pixelSize: 12; font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (lv.fm.sortKey === modelData[0]) lv.fm.sortAsc = !lv.fm.sortAsc
                        else { lv.fm.sortKey = modelData[0]; lv.fm.sortAsc = modelData[0] === "name" || modelData[0] === "type" }
                    }
                }
            }
        }
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.topMargin: 40; anchors.leftMargin: 12; anchors.rightMargin: 12
        model: lv.fm.entries
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        Connections { target: lv.fm; function onEnsureVisible(i) { list.positionViewAtIndex(i, ListView.Contain) } }
        RubberBand { view: list; fm: lv.fm; menu: lv.menu; root: lv.root; rectOf: i => Qt.rect(0, i * 36, list.width, 36) }

        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property var e: modelData
            readonly property bool sel: lv.fm.isSel(e)
            width: list.width
            height: 36
            radius: ShellState.rSm
            color: drop.over ? ShellState.s4 : sel ? ShellState.accent : mouse.containsMouse ? ShellState.s1 : index % 2 ? ShellState.s0 : "transparent"
            readonly property color fg: sel ? ShellState.onAccent : ShellState.fg
            readonly property color fg2: sel ? Qt.rgba(ShellState.onAccent.r, ShellState.onAccent.g, ShellState.onAccent.b, 0.7) : ShellState.textDim
            opacity: (lv.fm.clip.cut && lv.fm.clip.paths.includes(e.path)) || e.hidden ? 0.5 : 1

            FileIcon { x: 14; anchors.verticalCenter: parent.verticalCenter; size: 22; e: row.e; rounded: false }
            Text {
                id: rowName
                x: 48; anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, lv.wName - 56 - (rowTags.visible ? rowTags.width + 8 : 0))
                elide: Text.ElideMiddle
                text: row.e.name
                color: row.fg; font.family: lv.fm.font; font.pixelSize: 13
            }
            TagDots {
                id: rowTags
                anchors.left: rowName.right; anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                tags: row.e.tags ?? []
                ring: "transparent"
            }
            Text {
                x: lv.wName + 8; anchors.verticalCenter: parent.verticalCenter
                text: row.e.dir ? "—" : lv.fm.human(row.e.size)
                color: row.fg2; font.family: lv.fm.font; font.pixelSize: 12
            }
            Text {
                x: lv.wName + lv.wSize + 8; anchors.verticalCenter: parent.verticalCenter
                width: lv.wType - 12; elide: Text.ElideRight
                text: lv.fm.kind(row.e)
                color: row.fg2; font.family: lv.fm.font; font.pixelSize: 12
            }
            Text {
                x: lv.wName + lv.wSize + lv.wType + 8; anchors.verticalCenter: parent.verticalCenter
                width: lv.wDate - 12; elide: Text.ElideRight
                text: lv.fm.listing.trash && row.e.deleted ? I18n.t("Apagado ") + row.e.deleted.slice(0, 10) : lv.fm.when(row.e.mtime)
                color: row.fg2; font.family: lv.fm.font; font.pixelSize: 12
            }
            ItemMouse { id: mouse; anchors.fill: parent; e: row.e; fm: lv.fm; menu: lv.menu; root: lv.root }
            FolderDrop { id: drop; anchors.fill: parent; e: row.e; fm: lv.fm; root: lv.root }
        }
    }
}
