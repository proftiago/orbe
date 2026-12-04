// Visualização Colunas (como no Finder): cada pasta do caminho é uma coluna;
// a pasta aberta fica destacada na coluna anterior. Clicar numa pasta abre a
// próxima coluna; num arquivo, mostra a prévia na última coluna. ← e → sobem
// e entram nas pastas.
import QtQuick
import "../services"

ListView {
    id: cv
    property var fm
    property var menu
    property var root

    anchors.fill: parent
    orientation: ListView.Horizontal
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    readonly property bool showPreview: fm.focusEntry !== null && !fm.focusEntry.dir && !fm.searching
    // A prévia NÃO entra no modelo: antes, selecionar um arquivo acrescentava a
    // coluna de prévia, o modelo era refeito e as colunas pulavam 250 px para a
    // esquerda; o Ctrl+clique seguinte caía no item errado. Agora ela usa o espaço
    // livre à direita (rodapé) e as colunas de pastas não se mexem.
    model: fm.searching ? [fm.path] : fm.columnPaths
    onCountChanged: scrollEnd()
    // Mostra as últimas colunas inteiras (sem uma cortada pela metade à esquerda):
    // rola em múltiplos da largura da coluna; o rodapé ocupa o resto da largura
    readonly property int colsWidth: count * 250
    readonly property int over: colsWidth - width
    readonly property int scrollX: over <= 0 ? 0 : Math.ceil(over / 250) * 250
    readonly property int free: Math.max(0, width - (colsWidth - scrollX))
    footer: Item {
        width: cv.free; height: cv.height
        Loader {
            anchors.fill: parent
            active: cv.showPreview && cv.free >= 160
            sourceComponent: previewComp
        }
    }
    function scrollEnd() {
        Qt.callLater(() => { cv.contentX = cv.scrollX })
    }
    onWidthChanged: scrollEnd()

    // Conteúdo das colunas anteriores (a última usa fm.entries)
    property var cache: ({})
    function fetch() {
        for (const p of fm.columnPaths.slice(0, -1)) {
            fm.request("list", { path: p, hidden: fm.showHidden }, r => {
                if (!cv) return   // a visualização mudou antes da resposta
                const c = Object.assign({}, cv.cache); c[p] = fm.sortList(r.entries); cv.cache = c
            })
        }
    }
    Connections { target: cv.fm; function onColumnPathsChanged() { cv.fetch(); cv.scrollEnd() } }
    Component.onCompleted: { fetch(); scrollEnd() }

    delegate: Item {
        id: col
        required property string modelData
        required property int index
        readonly property bool isLast: modelData === cv.fm.path
        readonly property string next: cv.fm.columnPaths[index + 1] ?? ""
        width: 250
        height: cv.height

        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Finder.s1 }

        // ---- Coluna de pasta ----
        ListView {
            id: items
            anchors.fill: parent
            anchors.margins: 6
            anchors.rightMargin: 7
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: col.isLast ? cv.fm.entries : (cv.cache[col.modelData] ?? [])
            Connections {
                target: cv.fm
                enabled: col.isLast
                function onEnsureVisible(i) { items.positionViewAtIndex(i, ListView.Contain) }
            }
            // Arrastar no vazio da coluna atual desenha a caixa de seleção (como nas outras visualizações)
            Loader {
                active: col.isLast
                sourceComponent: RubberBand { view: items; fm: cv.fm; menu: cv.menu; root: cv.root; rectOf: i => Qt.rect(0, i * 32, items.width, 32) }
            }
            delegate: Rectangle {
                id: it
                required property var modelData
                readonly property var e: modelData
                // Selecionado nesta coluna: o item aberto (colunas anteriores) ou a seleção (última)
                readonly property bool opened: !col.isLast && e.path === col.next
                readonly property bool sel: col.isLast && cv.fm.isSel(e)
                width: items.width
                height: 32
                radius: ShellState.rSm
                color: drop.over ? Finder.s4 : sel ? Finder.accent : opened ? Finder.s4 : im.containsMouse ? Finder.s1 : "transparent"
                readonly property color fg: sel ? Finder.accentText : Finder.fg
                opacity: e.hidden ? 0.5 : 1
                FileIcon { x: 8; anchors.verticalCenter: parent.verticalCenter; size: 20; e: it.e; rounded: false; preview: cv.fm.showIconPreview }
                Loader {
                    active: col.isLast && cv.fm.renaming === it.e.path
                    x: 32; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 40
                    sourceComponent: InlineRename { e: it.e; fm: cv.fm; pixelSize: 13; center: false }
                }
                Text {
                    id: colName
                    visible: cv.fm.renaming !== it.e.path
                    x: 36; anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, parent.width - 36 - 24 - (colTags.visible ? colTags.width + 6 : 0))
                    elide: Text.ElideMiddle
                    text: cv.fm.label(it.e)
                    color: it.fg; font.family: cv.fm.font; font.pixelSize: 13
                }
                TagDots {
                    id: colTags
                    anchors.left: colName.right; anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    tags: it.e.tags ?? []
                    ring: "transparent"
                }
                Text {
                    visible: it.e.dir
                    anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    text: "›"
                    color: it.sel ? Finder.accentText : Finder.text3; font.family: cv.fm.font; font.pixelSize: 16
                }
                ItemMouse {
                    id: im
                    anchors.fill: parent
                    e: it.e; fm: cv.fm; menu: cv.menu; root: cv.root
                    enabled: col.isLast && cv.fm.renaming !== it.e.path
                    openOnClick: true
                    renameZone: m => { const p = mapToItem(colName, m.x, m.y); return p.x >= 0 && p.x <= colName.width }
                }
                // Colunas anteriores: clicar navega até lá
                MouseArea {
                    anchors.fill: parent
                    enabled: !col.isLast
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        cv.root.forceActiveFocus()
                        if (it.e.dir) cv.fm.navigate(it.e.path)
                        else { cv.fm.pendingSelect = it.e.path; cv.fm.navigate(col.modelData) }
                    }
                }
                FolderDrop { id: drop; anchors.fill: parent; e: it.e; fm: cv.fm; root: cv.root }
            }
        }
    }

    // ---- Prévia do arquivo escolhido (no espaço à direita das colunas) ----
    Component {
        id: previewComp
        Item {
            Column {
                anchors.centerIn: parent
                width: parent.width - 40
                spacing: 10
                FileIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: Math.min(200, parent.width)
                    e: cv.fm.focusEntry
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: cv.fm.label(cv.fm.focusEntry)
                    color: Finder.fg; font.family: cv.fm.font; font.pixelSize: 15; font.bold: true
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: cv.fm.focusEntry ? cv.fm.kind(cv.fm.focusEntry) + " · " + cv.fm.human(cv.fm.focusEntry.size) + "\n" + cv.fm.when(cv.fm.focusEntry.mtime) : ""
                    color: Finder.text2; font.family: cv.fm.font; font.pixelSize: 12
                    lineHeight: 1.3
                }
            }
        }
    }
}
