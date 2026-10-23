// Uma linha da nota (Notes.qml). Mostra a linha formatada ou, quando está em
// edição, o texto cru. Também cuida de: caixinha do checklist, recolher seções
// (títulos), tabelas, imagens, seleção de várias linhas arrastando o mouse,
// links (notas, etiquetas, sites) e o menu do corretor (clique direito).
import QtQuick
import "../services"

Item {
    id: row
    required property int index
    required property string t
    property var n                       // o Notes.qml

    readonly property bool editing: index === n.editIndex
    readonly property bool hidden: n.hiddenMask[index] ?? false
    readonly property var r: n.render(t, index, n.spellVersion, n.codeMask, n.tableMask)
    readonly property int pad: 26        // margem esquerda (seta de recolher)
    readonly property bool selected: n.inSelection(index)
    width: ListView.view ? ListView.view.width : 0
    visible: !hidden
    height: hidden ? 0 : Math.max(r.kind === "rule" ? 18 : 26, (loader.item ? loader.item.implicitHeight : 26) + (r.kind === "heading" && !editing ? 10 : 0))

    // Fundo da seleção de várias linhas
    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: row.pad - 6
        radius: ShellState.rXs
        visible: row.selected
        color: Qt.rgba(ShellState.accent.r, ShellState.accent.g, ShellState.accent.b, 0.18)
    }

    // Seta para recolher/abrir a seção (títulos)
    Text {
        visible: row.r.kind === "heading" && !row.r.title && (hoverZone.containsMouse || n.isFolded(row.index))
        x: 4
        y: (row.r.kind === "heading" && !row.editing ? 10 : 0) + (n.sizeFor(row.r.level) - 12) / 2 + 2
        text: n.isFolded(row.index) ? "󰅂" : "󰅀"
        color: n.isFolded(row.index) ? ShellState.accent : ShellState.textFaint
        font.family: n.mono; font.pixelSize: 14
        MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: n.foldToggle(row.index) }
    }
    MouseArea { id: hoverZone; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }

    Loader {
        id: loader
        x: row.pad
        width: parent.width - row.pad
        y: row.r.kind === "heading" && !row.editing ? 8 : 0
        active: !row.hidden
        sourceComponent: row.editing ? editorComp : viewComp
    }

    // ---- Em edição: texto cru ----
    Component {
        id: editorComp
        TextEdit {
            id: ed
            width: loader.width
            bottomPadding: 4
            wrapMode: TextEdit.Wrap
            textFormat: TextEdit.PlainText
            color: ShellState.fg
            selectionColor: Qt.rgba(ShellState.accent.r, ShellState.accent.g, ShellState.accent.b, 0.45)
            selectedTextColor: ShellState.fg
            font.family: row.r.kind === "code" || row.r.kind === "fence" || row.r.kind === "table" ? n.mono : ShellState.uiFont
            // A primeira linha (título) já aparece grande enquanto digita
            readonly property bool titleLine: row.r.kind === "heading" || (row.index === 0 && row.r.kind === "text")
            font.pixelSize: row.r.kind === "heading" ? n.sizeFor(row.r.level) : titleLine ? n.sizeFor(1) : 15
            font.bold: titleLine
            // Linha vazia: dica (título na primeira; "/" nas outras)
            Text {
                visible: ed.length === 0
                y: ed.topPadding
                text: row.index === 0 ? I18n.t("Título") : I18n.t("Digite / para inserir…")
                color: row.index === 0 ? ShellState.s5 : ShellState.s5
                font: ed.font
            }
            Component.onCompleted: {
                text = row.t
                cursorPosition = Math.min(n.pendingCursor, length)
                forceActiveFocus()
                n.editor = ed
            }
            Component.onDestruction: if (n.editor === ed) n.editor = null
            onTextChanged: if (text !== row.t) n.edited(row.index, text)
            Keys.onPressed: e => n.keyIn(e, ed, row.index)
            onActiveFocusChanged: if (!activeFocus && n.editIndex === row.index && !n.menuOpen) leaveLater.restart()
            // Só sai da edição se o foco foi para outro lugar das Notas (trocar de janela não conta)
            // (se o foco não foi para lugar nenhum, por exemplo ao abrir a janela, volta para a linha)
            Timer {
                id: leaveLater
                interval: 180
                onTriggered: {
                    if (ed.activeFocus || n.editIndex !== row.index || n.menuOpen || !ed.Window.window?.active) return
                    const other = ed.Window.activeFocusItem
                    if (other && other !== ed) n.editIndex = -1
                    else ed.forceActiveFocus()
                }
            }
        }
    }

    // ---- Formatada ----
    Component {
        id: viewComp
        Item {
            id: view
            width: loader.width
            readonly property bool code: row.r.kind === "code" || row.r.kind === "fence"
            implicitHeight: row.r.kind === "image" ? img.height + 6
                          : row.r.kind === "table" ? 30
                          : Math.max(26, body.implicitHeight + (code ? 6 : 2))

            Rectangle { visible: view.code; anchors.fill: parent; anchors.topMargin: -1; anchors.bottomMargin: -1; color: ShellState.s0 }
            Rectangle { visible: row.r.kind === "quote"; x: 2; width: 3; height: parent.height; radius: 1.5; color: ShellState.accent }
            Rectangle { visible: row.r.kind === "rule"; anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 1; color: ShellState.s4 }

            // Checklist
            Rectangle {
                id: box
                visible: row.r.kind === "check"
                x: (row.r.indent ?? 0) * 22
                y: 4
                width: 18; height: 18; radius: ShellState.rXs
                color: row.r.checked ? ShellState.accent : "transparent"
                border.width: row.r.checked ? 0 : 1.5
                border.color: ShellState.textDim
                Text { anchors.centerIn: parent; visible: row.r.checked ?? false; text: "󰄬"; color: ShellState.onAccent; font.family: n.mono; font.pixelSize: 12 }
                MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: n.toggleCheck(row.index) }
            }
            // Marcador da lista
            Text {
                id: marker
                visible: row.r.kind === "bullet"
                x: (row.r.indent ?? 0) * 22 + 4
                y: 2
                text: row.r.marker ?? ""
                color: ShellState.accent
                font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true
            }
            // Imagem
            Image {
                id: img
                visible: row.r.kind === "image"
                source: row.r.kind === "image" ? n.imageUrl(row.r.src) : ""
                width: Math.min(parent.width, sourceSize.width > 0 ? sourceSize.width : parent.width)
                height: visible && sourceSize.width > 0 ? width * sourceSize.height / sourceSize.width : 0
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
            // Tabela: células com a mesma largura
            Row {
                visible: row.r.kind === "table"
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: row.r.kind === "table" ? row.r.cells : []
                    Rectangle {
                        required property string modelData
                        width: view.width / Math.max(1, row.r.cols)
                        height: 30
                        color: row.r.header ? ShellState.s1 : "transparent"
                        border.width: 1
                        border.color: ShellState.s2
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            x: 10; width: parent.width - 20
                            elide: Text.ElideRight
                            text: parent.modelData
                            textFormat: Text.StyledText
                            color: ShellState.fg
                            linkColor: ShellState.accent
                            font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: row.r.header ?? false
                        }
                    }
                }
            }
            Text {
                id: body
                visible: row.r.kind !== "rule" && row.r.kind !== "image" && row.r.kind !== "table"
                x: row.r.kind === "check" ? box.x + 28 : row.r.kind === "bullet" ? marker.x + marker.implicitWidth + 10
                   : row.r.kind === "quote" ? 16 : view.code ? 12 : 0
                y: view.code ? 3 : 1
                width: parent.width - x
                text: row.r.kind === "fence" ? "" : (row.r.html ?? "")
                textFormat: Text.StyledText
                wrapMode: Text.Wrap
                linkColor: ShellState.accent
                color: row.r.checked ? ShellState.textFaint : row.r.kind === "quote" ? ShellState.fgSoft : ShellState.fg
                font.strikeout: row.r.checked ?? false
                font.family: view.code ? n.mono : ShellState.uiFont
                font.pixelSize: row.r.kind === "heading" ? n.sizeFor(row.r.level) : row.r.kind === "code" ? 13 : 15
                font.bold: row.r.kind === "heading"
                font.italic: row.r.kind === "quote"
            }
            // Clique: edita (no link, abre; arrastando, seleciona várias linhas;
            // botão direito numa palavra sublinhada, sugestões do corretor)
            MouseArea {
                anchors.fill: parent
                anchors.leftMargin: row.r.kind === "check" ? box.x + 24 : 0
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                property bool dragged: false
                readonly property string link: body.visible ? body.linkAt(mouseX - body.x + anchors.leftMargin, mouseY - body.y) : ""
                cursorShape: link && !link.startsWith("spell:") ? Qt.PointingHandCursor : Qt.IBeamCursor
                onPressed: m => { dragged = false; if (m.button === Qt.LeftButton) n.pressAt(row.index) }
                onPositionChanged: m => {
                    if (!pressed) return
                    const p = mapToItem(n.blockList.contentItem, m.x, m.y)
                    const j = n.blockList.indexAt(10, p.y)
                    if (j >= 0 && j !== row.index) { dragged = true; n.dragTo(j) }
                }
                onReleased: m => {
                    if (m.button === Qt.RightButton) {
                        if (link.startsWith("spell:")) n.spellMenu(row.index, link.slice(6), mapToItem(null, m.x, m.y))
                        return
                    }
                    if (dragged) return
                    if (link && !link.startsWith("spell:")) { n.openLink(link); return }
                    n.edit(row.index, 1e9)
                }
            }
        }
    }
}
