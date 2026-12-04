// Visualização Ícones, como a do Finder: grade de ícones/miniaturas com o nome
// embaixo (ou à direita), pílula azul no nome selecionado, linha de
// informação opcional e renomear no lugar. Com "Usar grupos" cada grupo vira
// uma seção com título (Hoje, Ontem…, Imagens, PDF…). Tamanho na barra de
// status (Ctrl +/-); o resto em Opções de Visualização (Ctrl+J).
import QtQuick
import "../services"

Item {
    id: iv
    property var fm
    property var menu
    property var root

    anchors.fill: parent
    readonly property bool atRight: fm.labelRight
    readonly property int textPx: fm.textSize
    readonly property int infoH: fm.showItemInfo ? textPx + 4 : 0
    readonly property int cellW: atRight ? fm.iconSize + 190 + fm.gridSpacing : Math.max(fm.iconSize + 44, 96) + fm.gridSpacing
    readonly property int cellH: atRight ? Math.max(fm.iconSize + 14, 2 * textPx + infoH + 18) + fm.gridSpacing / 2
                                       : fm.iconSize + 2 * textPx + infoH + 34 + fm.gridSpacing / 2
    readonly property int columns: Math.max(1, Math.floor((width - 20) / cellW))

    // Grupos: [{ name, items: [entradas] }] (as entradas já vêm na ordem dos grupos)
    readonly property var groups: {
        if (!fm.grouped) return []
        const out = []
        for (const e of fm.entries) {
            if (!out.length || out[out.length - 1].name !== e.group) out.push({ name: e.group, items: [] })
            out[out.length - 1].items.push(e)
        }
        return out
    }

    component Cell: Item {
        id: cell
        property var e
        readonly property bool sel: iv.fm.isSel(e)
        readonly property bool isCut: iv.fm.clip.cut && iv.fm.clip.paths.includes(e.path)
        readonly property bool editing: iv.fm.renaming === e.path
        width: iv.cellW
        height: iv.cellH

        // Fundo cinza claro atrás do ícone selecionado (Finder)
        Rectangle {
            x: cellIcon.x - 5; y: cellIcon.y - 5
            width: cellIcon.width + 10; height: cellIcon.height + 10
            radius: 8
            color: drop.over ? Qt.alpha(Finder.accent, 0.3) : cell.sel ? Finder.iconSel
                 : "transparent"
        }
        FileIcon {
            id: cellIcon
            x: iv.atRight ? 10 : (parent.width - width) / 2
            y: iv.atRight ? (parent.height - height) / 2 : 10
            size: iv.fm.iconSize
            e: cell.e
            preview: iv.fm.showIconPreview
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
            id: namePill
            visible: !cell.editing
            x: iv.atRight ? cellIcon.x + cellIcon.width + 10 : (parent.width - width) / 2
            y: iv.atRight ? (parent.height - height - (infoText.visible ? infoText.height : 0)) / 2 : cellIcon.y + cellIcon.height + 8
            width: Math.min(nameText.implicitWidth, iv.atRight ? parent.width - cellIcon.width - 30 : parent.width - 12) + 8
            height: nameText.height + 2
            radius: 4
            color: cell.sel ? Finder.accent : "transparent"
            Text {
                id: nameText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, iv.atRight ? cell.width - cellIcon.width - 30 : cell.width - 12)
                horizontalAlignment: iv.atRight ? Text.AlignLeft : Text.AlignHCenter
                text: iv.fm.label(cell.e)
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideMiddle
                color: cell.sel ? Finder.accentText : Finder.fg
                font.family: iv.fm.font; font.pixelSize: iv.textPx
            }
        }
        Text {
            id: infoText
            visible: iv.fm.showItemInfo && text !== "" && !cell.editing
            anchors.top: namePill.bottom; anchors.topMargin: 1
            x: iv.atRight ? namePill.x + 4 : (parent.width - width) / 2
            width: Math.min(implicitWidth, parent.width - 12); elide: Text.ElideRight
            text: iv.fm.itemInfo(cell.e)
            color: Finder.accent
            font.family: iv.fm.font; font.pixelSize: Math.max(10, iv.textPx - 1)
        }
        Loader {
            active: cell.editing
            x: iv.atRight ? namePill.x : 4
            y: namePill.y - 2
            width: iv.atRight ? parent.width - x - 6 : parent.width - 8
            sourceComponent: InlineRename { e: cell.e; fm: iv.fm; pixelSize: iv.textPx; center: !iv.atRight }
        }
        ItemMouse {
            id: mouse; anchors.fill: parent; e: cell.e; fm: iv.fm; menu: iv.menu; root: iv.root
            enabled: !cell.editing
            renameZone: m => { const p = mapToItem(namePill, m.x, m.y); return p.x >= 0 && p.y >= 0 && p.x <= namePill.width && p.y <= namePill.height }
        }
        FolderDrop { id: drop; anchors.fill: parent; e: cell.e; fm: iv.fm; root: iv.root }
    }

    // ---- Sem grupos: grade ----
    GridView {
        id: grid
        visible: !iv.fm.grouped
        anchors.fill: parent
        anchors.margins: 10
        cellWidth: Math.floor(width / iv.columns)
        cellHeight: iv.cellH
        model: iv.fm.grouped ? [] : iv.fm.entries
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        Connections { target: iv.fm; function onEnsureVisible(i) { if (!iv.fm.grouped) grid.positionViewAtIndex(i, GridView.Contain) } }
        RubberBand {
            view: grid; fm: iv.fm; menu: iv.menu; root: iv.root
            rectOf: i => Qt.rect((i % iv.columns) * grid.cellWidth + 4, Math.floor(i / iv.columns) * grid.cellHeight + 4, grid.cellWidth - 8, grid.cellHeight - 8)
        }
        delegate: Cell {
            required property var modelData
            e: modelData
            width: grid.cellWidth
        }
    }

    // ---- Com grupos: uma seção por grupo ----
    ListView {
        id: groupList
        visible: iv.fm.grouped
        anchors.fill: parent
        anchors.margins: 10
        model: iv.groups
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        spacing: 6
        Connections {
            target: iv.fm
            function onEnsureVisible(i) {
                if (!iv.fm.grouped) return
                const name = iv.fm.entries[i]?.group
                const gi = iv.groups.findIndex(g => g.name === name)
                if (gi >= 0) groupList.positionViewAtIndex(gi, ListView.Contain)
            }
        }
        delegate: Column {
            id: sec
            required property var modelData
            width: groupList.width
            Item {
                width: parent.width; height: 34
                Text {
                    x: 8; anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                    text: sec.modelData.name ?? ""
                    color: Finder.fg; font.family: iv.fm.font; font.pixelSize: 13; font.weight: Font.Bold
                }
                Text {
                    anchors.right: parent.right; anchors.rightMargin: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                    text: sec.modelData.items.length + (sec.modelData.items.length === 1 ? " item" : I18n.t(" itens"))
                    color: Finder.text3; font.family: iv.fm.font; font.pixelSize: 12
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(Finder.fg, 0.08) }
            }
            Flow {
                width: parent.width
                topPadding: 4
                Repeater {
                    model: sec.modelData.items
                    Cell {
                        required property var modelData
                        e: modelData
                        width: Math.floor(sec.width / iv.columns)
                    }
                }
            }
        }
        // Clique no vazio: limpa a seleção / menu da pasta
        MouseArea {
            parent: groupList.contentItem
            width: groupList.width; height: Math.max(groupList.height, groupList.contentHeight)
            z: -1
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => { iv.root.forceActiveFocus(); iv.fm.clearSel(); if (m.button === Qt.RightButton) iv.menu.openAt(null, mapToItem(iv.root, m.x, m.y)) }
        }
    }
}
