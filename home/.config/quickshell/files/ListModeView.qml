// Visualização Lista, como a do Finder: triângulo para abrir pastas na própria
// lista (→ abre, ← fecha), colunas escolhidas no clique direito do cabeçalho
// (Data de modificação, Criação, Última abertura, Tamanho, Tipo, Etiquetas),
// clique no cabeçalho ordena (de novo inverte), linhas alternadas, grupos com
// título e renomear no lugar.
import QtQuick
import "../services"

Item {
    id: lv
    property var fm
    property var menu
    property var root

    readonly property int rowH: 28
    readonly property int headH: 32                // título de grupo
    readonly property var colDefs: ({
        mtime: [I18n.t("Data de modificação"), 168], ctime: [I18n.t("Data de criação"), 168], atime: [I18n.t("Data da última abertura"), 168],
        size: [I18n.t("Tamanho"), 86], type: [I18n.t("Tipo"), 150], tags: [I18n.t("Etiquetas"), 90]
    })
    readonly property var extra: fm.listCols.filter(k => colDefs[k])
    function cw(k) { return fm.colWidths[k] ?? colDefs[k][1] }
    readonly property int extraW: extra.reduce((a, k) => a + cw(k), 0)
    readonly property int wName: Math.max(220, width - 24 - extraW)
    readonly property var cols: [["name", I18n.t("Nome"), wName]].concat(extra.map(k => [k, colDefs[k][0], cw(k)]))

    // Posição de cada linha (os títulos de grupo ocupam espaço)
    readonly property var offsets: {
        const out = []
        let y = 0, last = null
        for (const e of fm.entries) {
            if (fm.grouped && e.group !== last) { y += headH; last = e.group }
            out.push(y)
            y += rowH
        }
        return out
    }

    function cellText(e, k) {
        switch (k) {
        case "mtime": return lv.fm.listing.trash && e.deleted ? I18n.t("Apagado ") + e.deleted.slice(0, 10) : lv.fm.when(e.mtime)
        case "ctime": return lv.fm.when(e.ctime)
        case "atime": return lv.fm.when(e.atime)
        case "size": return e.dir ? (lv.fm.dirSizes[e.path] !== undefined ? lv.fm.human(lv.fm.dirSizes[e.path]) : "--") : e.app ? "--" : lv.fm.human(e.size)
        case "type": return lv.fm.kind(e)
        }
        return ""
    }
    function colMenu(pos) {
        const f = fm
        const toggle = k => { const l = f.listCols.slice(); const i = l.indexOf(k); if (i >= 0) l.splice(i, 1); else l.push(k); f.setPref("listCols", l) }
        menu.openItems(["mtime", "ctime", "atime", "size", "type", "tags"].map(k => ({ text: colDefs[k][0], checked: f.listCols.includes(k), fn: () => toggle(k) }))
                       .concat([null, { text: I18n.t("Calcular todos os tamanhos"), checked: f.calcAllSizes, fn: () => f.setPref("calcAllSizes", !f.calcAllSizes) }]), pos)
    }

    // Cabeçalho
    Row {
        id: header
        x: 12; y: 2
        width: parent.width - 24
        height: 28
        Repeater {
            model: lv.cols
            Item {
                required property var modelData
                required property int index
                readonly property bool on: lv.fm.sortKey === modelData[0]
                width: modelData[2]
                height: 28
                Rectangle { visible: index > 0; width: 1; height: 14; anchors.verticalCenter: parent.verticalCenter; color: Qt.alpha(Finder.fg, 0.12) }
                // Arrastar a divisória à esquerda muda a largura desta coluna (o Nome fica com o resto)
                MouseArea {
                    visible: index > 0
                    z: 3
                    x: -5; width: 10; height: parent.height
                    cursorShape: Qt.SplitHCursor
                    property real sx: 0
                    property int sw: 0
                    onPressed: m => { sx = mapToItem(lv, m.x, 0).x; sw = parent.width }
                    onPositionChanged: m => {
                        if (!pressed) return
                        const c = Object.assign({}, lv.fm.colWidths)
                        c[parent.modelData[0]] = Math.round(Math.max(60, Math.min(400, sw - (mapToItem(lv, m.x, 0).x - sx))))
                        lv.fm.colWidths = c
                    }
                }
                Text {
                    x: modelData[0] === "name" ? 30 : 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 22; elide: Text.ElideRight
                    text: modelData[1]
                    color: parent.on ? Finder.fg : Finder.text2
                    font.family: lv.fm.font; font.pixelSize: 12; font.weight: parent.on ? Font.DemiBold : Font.Normal
                }
                Text {
                    visible: parent.on
                    anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    text: lv.fm.sortAsc ? "󰅃" : "󰅀"
                    color: Finder.text2; font.family: lv.fm.iconFont; font.pixelSize: 12
                }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: m => {
                        if (m.button === Qt.RightButton) { lv.colMenu(mapToItem(lv.root, m.x, m.y)); return }
                        const k = modelData[0]
                        if (lv.fm.sortKey === k) lv.fm.sortAsc = !lv.fm.sortAsc
                        else { lv.fm.sortKey = k; lv.fm.sortAsc = k === "name" || k === "type" || k === "tags" }
                    }
                }
            }
        }
    }
    Rectangle { x: 12; y: 30; width: parent.width - 24; height: 1; color: Qt.alpha(Finder.fg, 0.08) }

    ListView {
        id: list
        anchors.fill: parent
        anchors.topMargin: 32; anchors.leftMargin: 12; anchors.rightMargin: 12
        model: lv.fm.entries
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        Connections { target: lv.fm; function onEnsureVisible(i) { list.positionViewAtIndex(i, ListView.Contain) } }
        RubberBand { view: list; fm: lv.fm; menu: lv.menu; root: lv.root; rectOf: i => Qt.rect(0, lv.offsets[i] ?? i * lv.rowH, list.width, lv.rowH) }

        delegate: Item {
            id: rowBox
            required property var modelData
            required property int index
            readonly property var e: modelData
            readonly property bool firstOfGroup: lv.fm.grouped && (index === 0 || lv.fm.entries[index - 1]?.group !== e.group)
            width: list.width
            height: lv.rowH + (firstOfGroup ? lv.headH : 0)

            // Título do grupo
            Item {
                visible: rowBox.firstOfGroup
                width: parent.width; height: lv.headH
                Text {
                    x: 8; anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                    text: rowBox.e.group ?? ""
                    color: Finder.fg; font.family: lv.fm.font; font.pixelSize: 13; font.weight: Font.Bold
                }
            }

            Rectangle {
                id: row
                y: rowBox.firstOfGroup ? lv.headH : 0
                width: parent.width
                height: lv.rowH
                readonly property var e: rowBox.e
                readonly property bool sel: lv.fm.isSel(e)
                readonly property int indent: (e.depth ?? 0) * 18
                radius: 6
                color: drop.over ? Qt.alpha(Finder.accent, 0.3) : sel ? Finder.accent : rowBox.index % 2 ? Finder.rowAlt : "transparent"
                readonly property color fg: sel ? Finder.accentText : Finder.fg
                readonly property color fg2: sel ? Qt.alpha(Finder.accentText, 0.8) : Finder.text2
                opacity: (lv.fm.clip.cut && lv.fm.clip.paths.includes(e.path)) || e.hidden ? 0.5 : 1

                // Triângulo (abre a pasta na lista)
                Text {
                    visible: row.e.dir && !lv.fm.grouped && !lv.fm.searching && row.e.path.startsWith("/")
                    z: 5
                    x: 4 + row.indent; anchors.verticalCenter: parent.verticalCenter
                    width: 16; horizontalAlignment: Text.AlignHCenter
                    text: lv.fm.expanded[row.e.path] ? "󰅀" : "󰅂"
                    color: row.fg2; font.family: lv.fm.iconFont; font.pixelSize: 13
                    MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: lv.fm.toggleExpand(row.e) }
                }
                FileIcon { id: rowIcon; x: 22 + row.indent; anchors.verticalCenter: parent.verticalCenter; size: 18; e: row.e; rounded: false; preview: lv.fm.showIconPreview }
                Text {
                    id: rowName
                    visible: lv.fm.renaming !== row.e.path
                    x: 46 + row.indent; anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, lv.wName - x - 10 - (rowTags.visible ? rowTags.width + 8 : 0))
                    elide: Text.ElideMiddle
                    text: lv.fm.label(row.e)
                    color: row.fg; font.family: lv.fm.font; font.pixelSize: lv.fm.textSize + 1
                }
                Loader {
                    active: lv.fm.renaming === row.e.path
                    x: 42 + row.indent; anchors.verticalCenter: parent.verticalCenter
                    width: lv.wName - x - 10
                    sourceComponent: InlineRename { e: row.e; fm: lv.fm; pixelSize: lv.fm.textSize + 1; center: false }
                }
                TagDots {
                    id: rowTags
                    visible: !lv.fm.listCols.includes("tags")
                    anchors.left: rowName.right; anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    tags: row.e.tags ?? []
                    ring: "transparent"
                }
                Repeater {
                    model: lv.extra
                    Item {
                        required property string modelData
                        required property int index
                        x: lv.wName + lv.extra.slice(0, index).reduce((a, k) => a + lv.cw(k), 0)
                        width: lv.cw(modelData); height: row.height
                        Text {
                            visible: parent.modelData !== "tags"
                            x: 8; anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 14; elide: Text.ElideRight
                            text: lv.cellText(row.e, parent.modelData)
                            color: row.fg2; font.family: lv.fm.font; font.pixelSize: lv.fm.textSize; font.features: { "tnum": 1 }
                        }
                        TagDots {
                            visible: parent.modelData === "tags"
                            x: 10; anchors.verticalCenter: parent.verticalCenter
                            tags: row.e.tags ?? []
                            ring: "transparent"
                        }
                    }
                }
                ItemMouse {
                    id: mouse; anchors.fill: parent; e: row.e; fm: lv.fm; menu: lv.menu; root: lv.root
                    enabled: lv.fm.renaming !== row.e.path
                    renameZone: m => { const p = mapToItem(rowName, m.x, m.y); return p.x >= 0 && p.x <= rowName.width }
                }
                FolderDrop { id: drop; anchors.fill: parent; e: row.e; fm: lv.fm; root: lv.root }
            }
        }
    }
}
