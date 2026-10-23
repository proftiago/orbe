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
    model: fm.searching ? [fm.path] : fm.columnPaths.concat(showPreview ? ["\u0000preview"] : [])
    onCountChanged: scrollEnd()
    // Mostra as últimas colunas inteiras (sem uma cortada pela metade à esquerda):
    // rola em múltiplos da largura da coluna; o rodapé dá o espaço que faltar
    readonly property int colsWidth: count * 250 + (showPreview ? 50 : 0)
    readonly property int over: colsWidth - width
    readonly property int pad: over <= 0 ? 0 : Math.ceil(over / 250) * 250 - over
    footer: Item { width: cv.pad; height: 1 }
    function scrollEnd() {
        Qt.callLater(() => { cv.contentX = cv.over <= 0 ? 0 : Math.ceil(cv.over / 250) * 250 })
    }
    onWidthChanged: scrollEnd()

    // Conteúdo das colunas anteriores (a última usa fm.entries)
    property var cache: ({})
    function fetch() {
        for (const p of fm.columnPaths.slice(0, -1)) {
            fm.request("list", { path: p, hidden: fm.showHidden }, r => {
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
        readonly property bool isPreview: modelData === "\u0000preview"
        readonly property bool isLast: modelData === cv.fm.path
        readonly property string next: cv.fm.columnPaths[index + 1] ?? ""
        width: isPreview ? 300 : 250
        height: cv.height

        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: ShellState.s1 }

        // ---- Coluna de pasta ----
        ListView {
            id: items
            visible: !col.isPreview
            anchors.fill: parent
            anchors.margins: 6
            anchors.rightMargin: 7
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: col.isPreview ? [] : col.isLast ? cv.fm.entries : (cv.cache[col.modelData] ?? [])
            Connections {
                target: cv.fm
                enabled: col.isLast
                function onEnsureVisible(i) { items.positionViewAtIndex(i, ListView.Contain) }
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
                color: drop.over ? ShellState.s4 : sel ? ShellState.accent : opened ? ShellState.s4 : im.containsMouse ? ShellState.s1 : "transparent"
                readonly property color fg: sel ? ShellState.onAccent : ShellState.fg
                opacity: e.hidden ? 0.5 : 1
                FileIcon { x: 8; anchors.verticalCenter: parent.verticalCenter; size: 20; e: it.e; rounded: false }
                Text {
                    id: colName
                    x: 36; anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, parent.width - 36 - 24 - (colTags.visible ? colTags.width + 6 : 0))
                    elide: Text.ElideMiddle
                    text: it.e.name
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
                    color: it.sel ? ShellState.onAccent : ShellState.textFaint; font.family: cv.fm.font; font.pixelSize: 16
                }
                ItemMouse {
                    id: im
                    anchors.fill: parent
                    e: it.e; fm: cv.fm; menu: cv.menu; root: cv.root
                    enabled: col.isLast
                    openOnClick: true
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

        // ---- Coluna de prévia (arquivo escolhido) ----
        Column {
            visible: col.isPreview
            anchors.centerIn: parent
            width: parent.width - 40
            spacing: 10
            FileIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                size: 200
                e: col.isPreview ? cv.fm.focusEntry : null
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: cv.fm.focusEntry?.name ?? ""
                color: ShellState.fg; font.family: cv.fm.font; font.pixelSize: 15; font.bold: true
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: cv.fm.focusEntry ? cv.fm.kind(cv.fm.focusEntry) + " · " + cv.fm.human(cv.fm.focusEntry.size) + "\n" + cv.fm.when(cv.fm.focusEntry.mtime) : ""
                color: ShellState.textDim; font.family: cv.fm.font; font.pixelSize: 12
                lineHeight: 1.3
            }
        }
    }
}
