// Menu de clique direito (e os menus da barra de ferramentas: Ação "…",
// Compartilhar, Agrupar, título da pasta). Itens no estilo do Finder, com
// submenus (Abrir com ›, Ações rápidas ›, Ordenar por ›) e marcas de seleção.
// Item: { icon, text, key, fn, danger, sub: [...], checked, enabled }; null = linha.
import QtQuick
import "../services"
import "../kit"

Item {
    id: cm
    property var fm
    property var target: null           // entrada clicada (null = a pasta)
    property point at
    property bool shown: false
    property var custom: null           // lista própria (menus da barra)
    property bool showTags: true
    visible: shown
    z: 90

    readonly property bool multi: fm.selectedList.length > 1
    readonly property bool isArchive: target && !target.dir && /\.(zip|tar|tgz|txz|tbz2|gz|xz|bz2|zst|7z|rar)$/i.test(target.name)

    function openAt(e, pos) { custom = null; showTags = e !== null; target = e; at = pos; subIndex = -1; shown = true; loadOpenWith() }
    function openItems(list, pos, tags) { custom = list; showTags = tags === true; target = null; at = pos; subIndex = -1; shown = true }
    function close() { shown = false; subIndex = -1 }
    function act(fn) { close(); if (fn) fn() }

    // "Abrir com ›": apps que abrem o arquivo
    property var openWithApps: []
    function loadOpenWith() {
        openWithApps = []
        const t = target
        if (!t || t.dir || multi || !t.path.startsWith("/")) return
        fm.request("openwith", { path: t.path }, r => { if (cm.target === t) cm.openWithApps = r.apps }, () => {})
    }

    function sortItems() {
        const f = fm
        const k = [["name", I18n.t("Nome")], ["type", I18n.t("Tipo")], ["mtime", I18n.t("Data de modificação")],
                   ["ctime", I18n.t("Data de criação")], ["atime", I18n.t("Data da última abertura")], ["size", I18n.t("Tamanho")], ["tags", I18n.t("Etiquetas")]]
        return k.map(x => ({ text: x[1], checked: f.sortKey === x[0],
                             fn: () => { if (f.sortKey === x[0]) f.sortAsc = !f.sortAsc; else { f.sortKey = x[0]; f.sortAsc = x[0] === "name" || x[0] === "type" || x[0] === "tags" } } }))
    }
    function groupItems() {
        const f = fm
        const k = [["none", I18n.t("Nenhum")], ["name", I18n.t("Nome")], ["kind", I18n.t("Tipo")], ["mtime", I18n.t("Data de modificação")],
                   ["ctime", I18n.t("Data de criação")], ["atime", I18n.t("Data da última abertura")], ["size", I18n.t("Tamanho")], ["tags", I18n.t("Etiquetas")]]
        return k.map(x => ({ text: x[1], checked: f.groupBy === x[0], fn: () => f.groupBy = x[0] }))
    }
    function quickActions(sel) {
        const f = fm
        const imgs = sel.filter(e => e.image)
        const out = []
        if (imgs.length) {
            out.push({ icon: "󰏫", text: I18n.t("Marcação"), fn: () => f.markup(imgs[0]) })
            out.push({ icon: "󰑥", text: I18n.t("Girar à esquerda"), fn: () => f.rotateSel(-90) })
            out.push({ icon: "󰑧", text: I18n.t("Girar à direita"), fn: () => f.rotateSel(90) })
            out.push({ icon: "󰈦", text: I18n.t("Criar PDF"), fn: () => f.makePdf() })
            out.push({ icon: "󰧺", text: I18n.t("Remover fundo"), fn: () => f.removeBg() })
            out.push(null)
            out.push({ icon: "󰋩", text: I18n.t("Converter para JPEG"), fn: () => f.convertSel("jpg") })
            out.push({ icon: "󰋩", text: I18n.t("Converter para PNG"), fn: () => f.convertSel("png") })
            out.push({ icon: "󰋩", text: I18n.t("Converter para WebP"), fn: () => f.convertSel("webp") })
            out.push(null)
        }
        out.push({ icon: "󰗄", text: I18n.t("Compactar"), fn: () => f.askCompress() })
        return out
    }
    function shareItems(sel) {
        const f = fm
        return [
            { icon: "󰄜", text: I18n.t("Enviar ao celular (Orbe Ponte)"), fn: () => f.sharePhone(sel) },
            { icon: "󰆏", text: I18n.t("Copiar"), fn: () => { f.copySel(false) } },
            { icon: "󰅍", text: I18n.t("Copiar caminho"), fn: () => f.copyPaths(sel) }
        ]
    }
    function folderItems() {
        const f = fm
        if (f.listing.trash) return [{ icon: "󰆴", text: I18n.t("Esvaziar lixeira"), fn: () => f.askDelete("all"), danger: true, enabled: f.entries.length > 0 }]
        const ro = f.listing.virtual === true
        return [
            { icon: "󰉗", text: I18n.t("Nova pasta"), key: "Ctrl+Shift+N", fn: () => f.newFolder(), enabled: !ro },
            { icon: "󰈔", text: I18n.t("Novo documento"), enabled: !ro, sub: [
                { text: I18n.t("Texto (.txt)"), fn: () => f.newDocument("txt") },
                { text: "Markdown (.md)", fn: () => f.newDocument("md") },
                { text: I18n.t("Página (.html)"), fn: () => f.newDocument("html") }] },
            null,
            { icon: "󰋼", text: I18n.t("Obter informações"), key: "Ctrl+I", fn: () => f.askInfo(), enabled: !ro },
            null,
            { icon: "󰆒", text: I18n.t("Colar"), key: "Ctrl+V", fn: () => f.paste(), enabled: !ro },
            null,
            { icon: "󰕰", text: I18n.t("Usar grupos"), checked: f.groupBy !== "none", fn: () => f.groupBy = f.groupBy === "none" ? "kind" : "none" },
            { icon: "󰒺", text: f.groupBy !== "none" ? I18n.t("Agrupar por") : I18n.t("Ordenar por"), sub: f.groupBy !== "none" ? groupItems() : sortItems() },
            { icon: "󰘵", text: I18n.t("Mostrar opções de visualização"), key: "Ctrl+J", fn: () => f.viewOptions = true },
            null,
            { icon: "󰆍", text: I18n.t("Abrir no terminal"), fn: () => f.openTerminal(f.path), enabled: f.path.startsWith("/") },
            { icon: "󰓎", text: f.favorites.includes(f.path) ? I18n.t("Remover da barra lateral") : I18n.t("Adicionar à barra lateral"), fn: () => f.toggleFavorite(f.path), enabled: f.path.startsWith("/") },
            { icon: "󰅍", text: I18n.t("Copiar caminho"), key: "Ctrl+Alt+C", fn: () => f.copyPaths([]), enabled: f.path.startsWith("/") }
        ]
    }
    function itemItems(t) {
        const f = fm
        const sel = f.selectedList.length ? f.selectedList : [t]
        if (f.listing.trash) return [
            { icon: "󰦛", text: I18n.t("Devolver"), fn: () => f.restoreSel() },
            { icon: "󰆴", text: I18n.t("Apagar imediatamente…"), key: "Shift+Del", fn: () => f.askDelete(f.selectedList), danger: true },
            null,
            { icon: "󰋼", text: I18n.t("Obter informações"), key: "Ctrl+I", fn: () => f.askInfo() }
        ]
        if (t.app) return [
            { icon: "󰐊", text: I18n.t("Abrir"), fn: () => f.openItem(t) },
            { icon: "󰋼", text: I18n.t("Mostrar arquivo do app"), fn: () => f.revealPath(t.path), enabled: t.path.startsWith("/") }
        ]
        const local = t.path.startsWith("/")
        const ro = f.listing.virtual === true || f.searching
        const out = []
        out.push({ icon: "󰕄", text: I18n.t("Abrir"), key: f.enterRenames ? "Ctrl+↓" : "Enter", fn: () => f.openSelected() })
        if (!multi && !t.dir) {
            const apps = cm.openWithApps.map(a => ({ text: a.name + (a.default ? I18n.t(" (padrão)") : ""), fn: () => f.request("open", { paths: [t.path], app: a.id }) }))
            out.push({ icon: "󰀻", text: I18n.t("Abrir com"), sub: apps.concat(apps.length ? [null] : [], [{ text: I18n.t("Outro…"), fn: () => f.askOpenWith(t) }]) })
        }
        if (!multi && t.dir) out.push({ icon: "󰓩", text: I18n.t("Abrir em nova aba"), key: I18n.t("Clique do meio"), fn: () => f.newTab(t.path) })
        if (!multi && t.dir && local) out.push({ icon: "󰤼", text: I18n.t("Abrir do outro lado"), fn: () => f.openInSplit(t.path) })
        if (f.split && local && f.splitPath.startsWith("/")) {
            const other = f.splitPath.split("/").filter(x => x).pop() || "/"
            out.push({ icon: "󰆏", text: I18n.t("Copiar para “") + other + "”", key: "F5", fn: () => f.sendToSplit(false) })
            out.push({ icon: "󰪹", text: I18n.t("Mover para “") + other + "”", key: "F6", fn: () => f.sendToSplit(true), enabled: !ro })
        }
        if (f.searching || f.listing.virtual || f.path.startsWith("tag:"))
            out.push({ icon: "󰉋", text: I18n.t("Mostrar na pasta"), key: "Ctrl+R", fn: () => f.revealPath(t.path), enabled: local })
        out.push(null)
        out.push({ icon: "󰩺", text: I18n.t("Mover para a lixeira"), key: "Ctrl+⌫", fn: () => f.trashSel(), danger: true, enabled: local })
        out.push(null)
        out.push({ icon: "󰋼", text: I18n.t("Obter informações"), key: "Ctrl+I", fn: () => f.askInfo() })
        if (!multi) out.push({ icon: "󰏫", text: I18n.t("Renomear"), key: f.enterRenames ? "Enter" : "F2", fn: () => f.startRename(t), enabled: local && !f.listing.virtual })
        else out.push({ icon: "󰏫", text: I18n.t("Renomear ") + sel.length + I18n.t(" itens…"), fn: () => f.askBatchRename(), enabled: local })
        out.push({ icon: "󰗄", text: multi ? I18n.t("Compactar ") + sel.length + I18n.t(" itens") : I18n.t("Compactar “") + t.name + "”", fn: () => f.askCompress(), enabled: local })
        out.push({ icon: "󰆑", text: I18n.t("Duplicar"), key: "Ctrl+D", fn: () => f.duplicateSel(), enabled: local })
        out.push({ icon: "󰌷", text: I18n.t("Criar atalho"), key: "Ctrl+Alt+A", fn: () => f.aliasSel(), enabled: local })
        if (!multi && t.link) out.push({ icon: "󰁕", text: I18n.t("Mostrar original"), key: "Ctrl+R", fn: () => f.showOriginal(t) })
        out.push({ icon: "󰈈", text: I18n.t("Visualização rápida"), key: I18n.t("Espaço"), fn: () => f.quickLook = true })
        if (multi && !ro) out.push({ icon: "󰉗", text: I18n.t("Nova pasta com a seleção (") + sel.length + I18n.t(" itens)"), key: "Ctrl+Alt+N", fn: () => f.folderWithSel() })
        out.push(null)
        out.push({ icon: "󰆐", text: I18n.t("Recortar"), key: "Ctrl+X", fn: () => f.copySel(true), enabled: local })
        out.push({ icon: "󰆏", text: I18n.t("Copiar"), key: "Ctrl+C", fn: () => f.copySel(false), enabled: local })
        if (!multi && t.dir) out.push({ icon: "󰆒", text: I18n.t("Colar dentro"), fn: () => f.paste(t.path) })
        out.push({ icon: "󰅍", text: I18n.t("Copiar caminho"), key: "Ctrl+Alt+C", fn: () => f.copyPaths(sel) })
        out.push({ icon: "󰒖", text: I18n.t("Compartilhar"), sub: shareItems(sel) })
        if (!multi && isArchive) {
            out.push(null)
            out.push({ icon: "󰈔", text: I18n.t("Ver conteúdo"), fn: () => f.openArchive(t.path) })
        }
        const archives = f.selectedList.filter(e => !e.dir && f.archiveRe.test(e.path))
        if (archives.length && archives.length === f.selectedList.length) {
            if (!(!multi && isArchive)) out.push(null)
            out.push({ icon: "󰗅", text: archives.length > 1 ? I18n.t("Extrair aqui (todos)") : I18n.t("Extrair aqui"), fn: () => archives.forEach(a => f.extract(a.path)) })
            if (!multi) out.push({ icon: "󰉖", text: I18n.t("Extrair para…"), fn: () => f.extractTo(t.path) })
        }
        out.push(null)
        out.push({ icon: "󰜎", text: I18n.t("Ações rápidas"), sub: quickActions(sel), enabled: local })
        // Inteligência: Resumir / Perguntar sobre o arquivo (API do Claude)
        out.push({ icon: "󰚩", text: I18n.t("Resumir com IA"), fn: () => f.askAI(sel, null), enabled: local })
        out.push({ icon: "󰭹", text: I18n.t("Perguntar sobre ") + (multi ? sel.length + I18n.t(" itens…") : I18n.t("o arquivo…")), fn: () => f.askAI(sel, ""), enabled: local })
        if (sel.every(e => e.dir)) out.push({ icon: "󰉋", text: I18n.t("Personalizar pasta…"), fn: () => { f.dialogData = sel.map(e => e.path); f.dialog = "folderlook" }, enabled: local })
        if (!multi && t.dir) {
            out.push({ icon: "󰆍", text: I18n.t("Abrir no terminal"), fn: () => f.openTerminal(t.path) })
            out.push({ icon: "󰓎", text: f.favorites.includes(t.path) ? I18n.t("Remover da barra lateral") : I18n.t("Adicionar à barra lateral"), fn: () => f.toggleFavorite(t.path) })
        }
        return out
    }

    readonly property var items: custom ?? (target ? itemItems(target) : folderItems())

    // Submenu aberto
    property int subIndex: -1
    property real subY: 0

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: cm.close()
    }

    component MenuBox: Rectangle {
        id: mb
        property var list: []
        property bool tags: false
        property bool isSub: false
        width: 268
        height: mcol.implicitHeight + 10
        radius: 12
        color: Finder.menuBg
        border.width: 1; border.color: Qt.alpha(Finder.fg, 0.12)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }   // não fecha ao clicar no vazio do menu
        Column {
            id: mcol
            x: 5; y: 5
            width: parent.width - 10
            // Etiquetas coloridas (como no Finder): toque marca/desmarca
            Item {
                id: tagRow
                visible: mb.tags && !cm.fm.listing.trash
                width: mcol.width
                height: visible ? tagFlow.implicitHeight + 14 : 0
                readonly property var targets: cm.fm.selectedList.length ? cm.fm.selectedList : (cm.target ? [cm.target] : [])
                Flow {
                    id: tagFlow
                    x: 10; y: 7; width: parent.width - 20
                    spacing: 9
                    Repeater {
                        model: cm.fm.tagNames
                        Rectangle {
                            required property string modelData
                            readonly property bool on: tagRow.targets.length > 0 && tagRow.targets.every(e => (e.tags ?? []).includes(modelData))
                            width: 18; height: 18; radius: 9
                            color: Finder.tagColor(modelData)
                            scale: tArea.containsMouse ? 1.18 : 1
                            Behavior on scale { NumberAnimation { duration: 100 } }
                            border.width: on ? 2 : 0
                            border.color: Finder.fg
                            Text { anchors.centerIn: parent; visible: parent.on; text: "󰄬"; color: "white"; font.family: cm.fm.iconFont; font.pixelSize: 11 }
                            MouseArea {
                                id: tArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { cm.fm.toggleTag(tagRow.targets, parent.modelData); cm.close() }
                            }
                            OTip { text: cm.fm.tagLabel(parent.modelData); shown: tArea.containsMouse; delay: 300 }
                        }
                    }
                    // Etiqueta nova (já marca os selecionados)
                    Rectangle {
                        width: 18; height: 18; radius: 9
                        color: "transparent"; border.width: 1.5; border.color: Finder.text3
                        Text { anchors.centerIn: parent; text: "+"; color: Finder.text2; font.pixelSize: 13; font.bold: true }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { const t = tagRow.targets; cm.close(); cm.fm.dialogData = { id: "", name: "", apply: t }; cm.fm.dialog = "tagname" }
                        }
                    }
                }
            }
            Rectangle { visible: tagRow.visible; width: mcol.width; height: 9; color: "transparent"
                Rectangle { anchors.centerIn: parent; width: parent.width - 16; height: 1; color: Qt.alpha(Finder.fg, 0.1) } }
            Repeater {
                model: mb.list
                Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property var m: modelData
                    readonly property bool on: m !== null && m.enabled !== false
                    width: mcol.width
                    height: m ? 26 : 9
                    Rectangle { visible: !row.m; anchors.centerIn: parent; width: parent.width - 16; height: 1; color: Qt.alpha(Finder.fg, 0.1) }
                    Rectangle {
                        visible: row.m !== null
                        anchors.fill: parent
                        radius: 6
                        readonly property bool hot: row.on && (mArea.containsMouse || (!mb.isSub && cm.subIndex === row.index && (row.m?.sub ?? null) !== null))
                        color: hot ? (row.m?.danger ? Finder.red : Finder.accent) : "transparent"
                        readonly property color tc: !row.on ? Finder.text3 : hot ? (row.m?.danger ? "white" : Finder.accentText) : Finder.fg
                        Text {
                            x: 8; anchors.verticalCenter: parent.verticalCenter
                            visible: row.m?.checked !== undefined
                            text: row.m?.checked ? "󰄬" : ""
                            color: parent.tc; font.family: cm.fm.iconFont; font.pixelSize: 13
                        }
                        Text {
                            x: row.m?.checked !== undefined ? 26 : 9; anchors.verticalCenter: parent.verticalCenter
                            visible: (row.m?.icon ?? "") !== "" && row.m?.checked === undefined
                            text: row.m?.icon ?? ""
                            color: parent.tc; font.family: cm.fm.iconFont; font.pixelSize: 14
                        }
                        Text {
                            x: row.m?.checked !== undefined || (row.m?.icon ?? "") !== "" ? 32 : 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - x - 70; elide: Text.ElideMiddle
                            text: row.m?.text ?? ""
                            color: parent.tc; font.family: cm.fm.font; font.pixelSize: 13
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter
                            text: row.m?.sub ? "›" : (row.m?.key ?? "")
                            color: parent.hot ? parent.tc : Finder.text3
                            font.family: cm.fm.font; font.pixelSize: row.m?.sub ? 16 : 12
                        }
                        MouseArea {
                            id: mArea; anchors.fill: parent; hoverEnabled: true
                            onEntered: if (!mb.isSub) { cm.subIndex = row.m?.sub && row.on ? row.index : -1; cm.subY = mb.y + row.y + 5 }
                            onClicked: {
                                if (!row.on) return
                                if (row.m.sub) { cm.subIndex = row.index; cm.subY = mb.y + row.y + 5; return }
                                cm.act(row.m.fn)
                            }
                        }
                    }
                }
            }
        }
    }
    TagDots { id: tagDots; visible: false }   // só para usar a paleta
    readonly property var tagPal: tagDots.palette

    MenuBox {
        id: box
        list: cm.items
        tags: cm.showTags
        x: Math.max(8, Math.min(cm.at.x, cm.width - width - 8))
        y: Math.max(8, Math.min(cm.at.y, cm.height - height - 8))
        opacity: cm.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 90 } }
    }
    MenuBox {
        id: sub
        isSub: true
        visible: cm.subIndex >= 0 && (cm.items[cm.subIndex]?.sub ?? null) !== null
        list: visible ? cm.items[cm.subIndex].sub : []
        readonly property bool fitsRight: box.x + box.width + width + 4 < cm.width
        x: fitsRight ? box.x + box.width - 4 : box.x - width + 4
        y: Math.max(8, Math.min(cm.subY - 5, cm.height - height - 8))
        width: 240
    }
}
