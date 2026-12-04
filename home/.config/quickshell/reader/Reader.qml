// Orbe Leitor: abre PDFs e corrige direto neles. Ferramentas: caneta,
// marca-texto, texto escrito na página, comentário (balão), borracha e
// mover/rolar. Cores do Orbe (vermelho, amarelo, verde, azul, preto). Zoom
// (Ctrl + roda, Ctrl+=/Ctrl+-, "ajustar à largura"), sumário do PDF, busca de
// páginas por número e recentes. "Salvar" grava as anotações dentro do PDF
// (abrem em qualquer leitor); "Salvar cópia" guarda um "…-corrigido.pdf".
// Barra lateral só com ícones (o nome aparece ao passar o mouse); o zoom
// abre um menu com −/+, ajustar à largura, página inteira e 50–200%.
// Motor: hypr/scripts/orbe-pdf (PyMuPDF).
//   qs ipc call reader open ARQUIVO.pdf
import QtQuick
import QtQuick.Layouts
import QtQuick.Pdf
import Quickshell
import Quickshell.Io
import "../services"
import "../kit"
import "../common"

Scope {
    id: root

    property bool shown: false
    property string path: ""
    property var pages: []                 // [[w, h]] em pontos do PDF
    property var outline: []
    property string docTitle: ""
    property var recent: []
    property var annots: []                // { page, kind, color, width, strokes | rect, text }
    property bool dirty: false
    property string tool: "pen"            // pen | marker | text | note | eraser | hand
    property color color: palette[0]
    readonly property var palette: ["#ff453a", "#ffd60a", "#30d158", "#0a84ff", "#1c1c1e"]
    property real zoom: 1.0
    property string fitMode: "width"       // width (ajustar à largura) | page (página inteira) | "" (zoom livre)
    property bool outlineOn: false
    property string toast: ""
    property var undoStack: []
    readonly property string script: Paths.lib + "/orbe-pdf"

    // Comandos (`qs ipc call reader …`): o IpcHandler fica no shell.qml, que carrega
    // este app só quando é aberto (common/AppSlot)
    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function open(file: string): void { root.openFile(file) }
        function toggle(): void { if (root.shown) root.close(); else { root.shown = true; root.loadRecent() } }
        // Testes
        function demo(): void { root.annots = root.annots.concat([
            { page: 0, kind: "highlight", color: "#ffd60a", rect: [70, 145, 400, 165] },
            { page: 0, kind: "ink", color: "#ff453a", width: 2, strokes: [[[72, 175], [200, 182], [300, 172]]] },
            { page: 0, kind: "note", color: "#ff9f0a", rect: [420, 150, 440, 170], text: "Rever a concordância" },
            { page: 0, kind: "text", color: "#0a84ff", size: 16, rect: [72, 220, 400, 250], text: "Muito bom! 9,5" }]); root.dirty = true }
        function save(): void { root.save(false) }
        function printDialog(): void { root.openPrint() }
    }

    function say(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 2600; onTriggered: root.toast = "" }

    // ---------- Abrir ----------
    Process {
        id: runner
        property var then: null
        stdout: StdioCollector { onStreamFinished: { const t = runner.then; runner.then = null; if (t) t(text.trim()) } }
    }
    function run(args, then) {
        runner.then = then ?? null
        runner.command = [script].concat(args)
        runner.running = true
    }
    function openFile(file) {
        if (!file) return
        if (dirty && path && path !== file) save(false)
        file = decodeURIComponent(file.replace(/^file:\/\//, ""))
        shown = true
        path = file
        annots = []; undoStack = []; dirty = false; fitMode = "width"
        doc.source = "file://" + file
        run(["info", file], r => {
            try { const d = JSON.parse(r); pages = d.pages; outline = d.outline; docTitle = d.title } catch (e) { say(I18n.t("Não deu para abrir o PDF")); return }
            run(["annots", file], a => { try { annots = JSON.parse(a) } catch (e) {} })
            Quickshell.execDetached([script, "touch", file])
        })
    }
    function loadRecent() { run(["recent"], r => { try { recent = JSON.parse(r) } catch (e) {} }) }
    function close() {
        if (dirty) save(false)
        shown = false; path = ""; pages = []; annots = []; doc.source = ""
    }
    function save(copy) {
        if (!path) return
        const out = copy ? path.replace(/\.pdf$/i, "") + "-" + I18n.t("corrigido") + ".pdf" : ""
        run(["save", path, JSON.stringify(annots)].concat(out ? [out] : []), p => {
            if (!p) { say(I18n.t("Não deu para salvar")); return }
            if (!copy) dirty = false
            say(copy ? I18n.t("Cópia salva:") + " " + p.replace(/^.*\//, "") : I18n.t("Salvo no PDF"))
        })
    }
    // ---------- Imprimir (hypr/scripts/orbe-print) ----------
    // Com anotações, imprime uma cópia temporária já com elas (orbe-pdf save)
    property bool printOpen: false
    property var printers: []
    property string printer: ""
    property int copies: 1
    property string pageMode: "all"        // all | current | range
    property string pageRange: ""
    property bool gray: false
    property bool duplex: false
    readonly property int currentPage: Math.max(1, viewer.indexAt(10, viewer.contentY + viewer.height / 3) + 1)
    readonly property string printScript: Paths.lib + "/orbe-print"
    function openPrint() {
        if (!path) return
        printOpen = true
        printLister.running = true
    }
    Process {
        id: printLister
        command: [root.printScript, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text)
                    root.printers = (d.printers ?? []).map(p => p.name)
                    if (!root.printers.includes(root.printer)) root.printer = d.default || root.printers[0] || ""
                } catch (e) { root.printers = [] }
            }
        }
    }
    Process {
        id: printJob
        property string tmp: ""
        stdout: StdioCollector { id: prOut }
        stderr: StdioCollector { id: prErr }
        onExited: code => {
            if (printJob.tmp) Quickshell.execDetached(["sh", "-c", 'sleep 60; rm -f "$1"', "sh", printJob.tmp])
            root.say(code === 0 ? I18n.t("Enviado para a impressora") : (prErr.text.trim().split("\n").pop() || I18n.t("Não deu para imprimir")))
        }
    }
    function doPrint() {
        const pages = pageMode === "current" ? String(currentPage) : pageMode === "range" ? pageRange.replace(/\s+/g, "") : ""
        if (pageMode === "range" && !/^\d+(-\d+)?(,\d+(-\d+)?)*$/.test(pages)) { say(I18n.t("Páginas: use 1-3,5")); return }
        printOpen = false
        const send = file => {
            printJob.tmp = file === path ? "" : file
            printJob.command = [printScript, "print", file, root.printer, String(copies), pages, gray ? "gray" : "color", duplex ? "frente-verso" : "simples"]
            printJob.running = true
        }
        if (annots.length) {
            const tmp = Quickshell.env("XDG_RUNTIME_DIR") + "/orbe-imprimir-" + Date.now() + ".pdf"
            run(["save", path, JSON.stringify(annots), tmp], p => { if (p) send(tmp); else say(I18n.t("Não deu para imprimir")) })
        } else send(path)
    }

    function pick() {
        Quickshell.execDetached(["sh", "-c", 'f=$(zenity --file-selection --file-filter="PDF | *.pdf *.PDF" 2>/dev/null) && qs ipc call reader open "$f"'])
    }

    PdfDocument { id: doc }

    // ---------- Buscar no documento (Ctrl+F) ----------
    property string findText: ""
    PdfSearchModel { id: finder; document: doc; searchString: root.findText.trim().length >= 2 ? root.findText.trim() : "" }
    property int findCount: 0
    // Os resultados chegam aos poucos (página por página): vai ao primeiro assim que ele existir
    property bool findStarted: false
    Connections {
        target: finder
        function onModelReset() { root.findStarted = false; root.findCount = finder.rowCount(); root.findFirst() }
        function onRowsInserted() { root.findCount = finder.rowCount(); root.findFirst() }
    }
    function findFirst() { if (!findStarted && findCount > 0) { findStarted = true; findGo(0) } }
    function findGo(i) {
        if (findCount <= 0) return
        finder.currentResult = (i % findCount + findCount) % findCount
        Qt.callLater(() => viewer.positionViewAtIndex(finder.currentPage, ListView.Center))
    }

    // ---------- Anotações ----------
    function add(a) { undoStack = undoStack.concat([annots]).slice(-100); annots = annots.concat([a]); dirty = true }
    function undo() { if (!undoStack.length) return; annots = undoStack[undoStack.length - 1]; undoStack = undoStack.slice(0, -1); dirty = true }
    function removeAt(page, x, y) {
        const hit = annots.findIndex(a => a.page === page && hits(a, x, y))
        if (hit < 0) return
        undoStack = undoStack.concat([annots]).slice(-100)
        annots = annots.filter((_, i) => i !== hit)
        dirty = true
    }
    function hits(a, x, y) {
        if (a.rect) return x >= a.rect[0] - 6 && x <= a.rect[2] + 6 && y >= a.rect[1] - 6 && y <= a.rect[3] + 6
        if (a.strokes) return a.strokes.some(s => s.some(p => Math.abs(p[0] - x) < 8 && Math.abs(p[1] - y) < 8))
        return false
    }
    function editNote(a) { noteEditor.target = a; noteEditor.text = a.text ?? ""; noteEditor.visible = true; noteInput.forceActiveFocus() }

    readonly property real pageWidth: pages.length ? Math.max(...pages.map(p => p[0])) : 595
    readonly property real pageHeight: pages.length ? Math.max(...pages.map(p => p[1])) : 842
    readonly property real fitW: Math.max(0.2, (viewer.width - 60) / pageWidth)
    readonly property real fitP: Math.max(0.1, Math.min(fitW, (viewer.height - 50) / pageHeight))
    readonly property real scale: fitMode === "width" ? fitW : fitMode === "page" ? fitP : zoom
    // Ao mudar o zoom, continua na mesma página (senão a lista "pula")
    function keepPage(change) {
        const i = Math.max(0, viewer.indexAt(viewer.width / 2, viewer.contentY + 20))
        change()
        Qt.callLater(() => viewer.positionViewAtIndex(i, ListView.Beginning))
    }
    function setZoom(z) { keepPage(() => { root.zoom = Math.max(0.25, Math.min(4, z)); root.fitMode = "" }) }
    function setFit(m) { keepPage(() => root.fitMode = m) }
    property string popup: ""              // "" | zoom | color
    property real popY: 0
    function openPopup(which, btn) {
        if (popup === which) { popup = ""; return }
        popY = btn.mapToItem(win.contentItem, 0, 0).y
        popup = which
    }

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Leitor")
        implicitWidth: 1100
        implicitHeight: 760
        color: ShellState.bg
        onVisibleChanged: if (!visible && root.shown) root.close()

        Shortcut { sequence: "Ctrl+S"; onActivated: root.save(false) }
        Shortcut { sequence: "Ctrl+Shift+S"; onActivated: root.save(true) }
        Shortcut { sequence: "Ctrl+Z"; onActivated: root.undo() }
        Shortcut { sequence: "Ctrl+O"; onActivated: root.pick() }
        Shortcut { sequence: "Ctrl+F"; enabled: root.path !== ""; onActivated: findBar.open() }
        Shortcut { sequence: "Ctrl+P"; onActivated: root.openPrint() }
        Shortcut { sequence: "Ctrl+="; onActivated: root.setZoom(root.scale * 1.15) }
        Shortcut { sequence: "Ctrl+-"; onActivated: root.setZoom(root.scale / 1.15) }
        Shortcut { sequence: "Ctrl+0"; onActivated: root.setFit("width") }
        Shortcut { sequence: "Ctrl+9"; onActivated: root.setFit("page") }
        Shortcut { sequence: "Escape"; onActivated: findBar.active || findBar.searching ? findBar.close() : root.printOpen ? root.printOpen = false : root.popup ? root.popup = "" : noteEditor.visible ? noteEditor.visible = false : root.close() }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ---- Barra lateral (só ícones; o nome aparece ao passar o mouse) ----
            Rectangle {
                id: rail
                z: 10                              // os rótulos passam por cima das páginas
                Layout.fillHeight: true
                Layout.preferredWidth: 58
                color: ShellState.s0
                ColumnLayout {
                    anchors.fill: parent
                    anchors.topMargin: 14; anchors.bottomMargin: 14
                    spacing: 4
                    IconBtn { Layout.alignment: Qt.AlignHCenter; glyph: "󰈔"; tip: I18n.t("Abrir PDF"); keys: "Ctrl+O"; onClicked: root.pick() }
                    IconBtn { Layout.alignment: Qt.AlignHCenter; glyph: "󰙅"; tip: I18n.t("Sumário"); active: root.outlineOn; visible: root.outline.length > 0; onClicked: root.outlineOn = !root.outlineOn }
                    Sep { visible: root.path !== "" }
                    Repeater {
                        model: root.path === "" ? [] : [
                            { id: "hand", g: "󰹆", t: I18n.t("Mover e rolar") }, { id: "pen", g: "󰏪", t: I18n.t("Caneta") },
                            { id: "marker", g: "󰸱", t: I18n.t("Marca-texto") }, { id: "text", g: "󰊄", t: I18n.t("Texto na página") },
                            { id: "note", g: "󰆉", t: I18n.t("Comentário") }, { id: "eraser", g: "󰇾", t: I18n.t("Borracha") }]
                        IconBtn { required property var modelData; Layout.alignment: Qt.AlignHCenter; glyph: modelData.g; tip: modelData.t; selected: root.tool === modelData.id; onClicked: root.tool = modelData.id }
                    }
                    // Cor: um botão só; as 5 cores abrem ao lado
                    IconBtn {
                        id: colorBtn
                        visible: root.path !== ""
                        Layout.alignment: Qt.AlignHCenter
                        tip: I18n.t("Cor")
                        active: root.popup === "color"
                        onClicked: root.openPopup("color", colorBtn)
                        Rectangle {
                            anchors.centerIn: parent
                            width: 18; height: 18; radius: 9
                            color: root.color
                            border.width: Qt.colorEqual(root.color, "#1c1c1e") ? 1.5 : 0
                            border.color: ShellState.s5
                        }
                    }
                    Sep { visible: root.path !== "" }
                    IconBtn { Layout.alignment: Qt.AlignHCenter; glyph: "󰕌"; tip: I18n.t("Desfazer"); keys: "Ctrl+Z"; visible: root.path !== ""; enabled: root.undoStack.length > 0; onClicked: root.undo() }
                    // Zoom: mostra a porcentagem; clique abre as opções
                    IconBtn {
                        id: zoomBtn
                        visible: root.path !== ""
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: 46
                        tip: I18n.t("Zoom")
                        keys: I18n.t("Ctrl + roda")
                        active: root.popup === "zoom"
                        onClicked: root.openPopup("zoom", zoomBtn)
                        Text {
                            anchors.centerIn: parent
                            text: Math.round(root.scale * 100) + "%"
                            color: root.popup === "zoom" ? ShellState.accent : ShellState.fg
                            font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true
                        }
                    }
                    Item { Layout.fillHeight: true }
                    IconBtn {
                        Layout.alignment: Qt.AlignHCenter
                        visible: root.path !== ""
                        glyph: "󰆓"
                        tip: root.dirty ? I18n.t("Salvar (há mudanças)") : I18n.t("Salvar")
                        keys: "Ctrl+S"
                        active: root.dirty
                        onClicked: root.save(false)
                        Rectangle { visible: root.dirty; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4; width: 8; height: 8; radius: 4; color: ShellState.accent }
                    }
                    IconBtn { Layout.alignment: Qt.AlignHCenter; visible: root.path !== ""; glyph: "󰐪"; tip: I18n.t("Imprimir"); keys: "Ctrl+P"; onClicked: root.openPrint() }
                    IconBtn { Layout.alignment: Qt.AlignHCenter; visible: root.path !== ""; glyph: "󰈖"; tip: I18n.t("Salvar cópia corrigida"); keys: "Ctrl+Shift+S"; onClicked: root.save(true) }
                }
            }

                // Sumário do PDF
                Rectangle {
                    visible: root.outlineOn && root.outline.length > 0
                    Layout.preferredWidth: 240
                    Layout.fillHeight: true
                    color: ShellState.s0
                    ListView {
                        anchors.fill: parent; anchors.margins: 12
                        clip: true
                        model: root.outline
                        delegate: Text {
                            required property var modelData
                            width: ListView.view.width
                            leftPadding: (modelData.level - 1) * 12
                            topPadding: 6; bottomPadding: 6
                            elide: Text.ElideRight
                            text: modelData.title
                            color: oArea.containsMouse ? ShellState.accent : ShellState.fg
                            font.family: ShellState.uiFont; font.pixelSize: 13
                            MouseArea { id: oArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: viewer.positionViewAtIndex(parent.modelData.page, ListView.Beginning) }
                        }
                    }
                }

                // ---- Páginas ----
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Rectangle {
                        z: 20
                        visible: findBar.active || findBar.searching
                        anchors.top: parent.top; anchors.topMargin: 10
                        anchors.right: parent.right; anchors.rightMargin: 16
                        width: Math.min(460, parent.width - 32); height: 52; radius: 26
                        color: ShellState.s2
                        border.width: 1; border.color: ShellState.s4
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 6
                            spacing: 6
                            SearchBar {
                                id: findBar
                                hint: I18n.t("Buscar no documento")
                                color: ShellState.s1
                                onTextChanged: root.findText = text
                                onAccepted: root.findGo(finder.currentResult + 1)
                                onActiveChanged: if (!active) root.findText = ""
                                Keys.onPressed: e => { if (e.key === Qt.Key_Return && (e.modifiers & Qt.ShiftModifier)) { root.findGo(finder.currentResult - 1); e.accepted = true } }
                            }
                            Text {
                                text: root.findText.trim().length < 2 ? "" : root.findCount ? (finder.currentResult + 1) + " " + I18n.t("de") + " " + root.findCount : I18n.t("nada")
                                color: root.findCount || root.findText.trim().length < 2 ? ShellState.textDim : ShellState.red
                                font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                            IconBtn { glyph: "󰅃"; tip: I18n.t("Anterior"); keys: "Shift Enter"; tipRight: false; onClicked: root.findGo(finder.currentResult - 1) }
                            IconBtn { glyph: "󰅀"; tip: I18n.t("Próximo"); keys: "Enter"; tipRight: false; onClicked: root.findGo(finder.currentResult + 1) }
                        }
                    }

                    ListView {
                        id: viewer
                        anchors.fill: parent
                        visible: root.path !== ""
                        clip: true
                        spacing: 18
                        topMargin: 10; bottomMargin: 40
                        model: root.pages.length
                        cacheBuffer: 1600
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: root.tool === "hand"
                        // Ctrl + roda: zoom; sem Ctrl: rola (com qualquer ferramenta)
                        WheelHandler {
                            acceptedModifiers: Qt.ControlModifier
                            onWheel: e => root.setZoom(root.scale * (e.angleDelta.y > 0 ? 1.1 : 1 / 1.1))
                        }
                        WheelHandler {
                            acceptedModifiers: Qt.NoModifier
                            enabled: root.tool !== "hand"
                            onWheel: e => viewer.contentY = Math.max(viewer.originY - viewer.topMargin, Math.min(viewer.contentY - e.angleDelta.y, viewer.contentHeight + viewer.originY - viewer.height + viewer.bottomMargin))
                        }
                        delegate: Item {
                            id: pg
                            required property int index
                            readonly property var size: root.pages[index] ?? [595, 842]
                            width: viewer.width
                            height: size[1] * root.scale

                            Rectangle {
                                id: paper
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: pg.size[0] * root.scale
                                height: pg.size[1] * root.scale
                                color: "#ffffff"
                                PdfPageImage {
                                    anchors.fill: parent
                                    document: doc
                                    currentFrame: pg.index
                                    sourceSize.width: paper.width * 1.5
                                    asynchronous: true
                                    cache: false
                                }
                                // Resultado atual da busca (Ctrl+F) nesta página
                                Rectangle {
                                    readonly property rect r: finder.currentResultBoundingRect
                                    visible: root.findCount > 0 && finder.currentPage === pg.index && r.width > 0
                                    x: r.x * root.scale - 3; y: r.y * root.scale - 2
                                    width: r.width * root.scale + 6; height: r.height * root.scale + 4
                                    radius: 3
                                    color: "#66ff9f0a"
                                    border.width: 2; border.color: "#ff9f0a"
                                }
                                // Anotações desta página
                                Canvas {
                                    id: ink
                                    anchors.fill: parent
                                    property var live: null
                                    readonly property var mine: root.annots.filter(a => a.page === pg.index)
                                    onMineChanged: requestPaint()
                                    onWidthChanged: requestPaint()
                                    onPaint: {
                                        const ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        const s = root.scale
                                        const draw = a => {
                                            ctx.strokeStyle = a.color; ctx.fillStyle = a.color
                                            ctx.lineCap = "round"; ctx.lineJoin = "round"
                                            if (a.kind === "ink") {
                                                ctx.globalAlpha = a.opacity ?? 1
                                                ctx.lineWidth = (a.width ?? 2) * s
                                                for (const st of a.strokes) {
                                                    ctx.beginPath(); ctx.moveTo(st[0][0] * s, st[0][1] * s)
                                                    for (let i = 1; i < st.length; i++) ctx.lineTo(st[i][0] * s, st[i][1] * s)
                                                    ctx.stroke()
                                                }
                                            } else if (a.kind === "highlight") {
                                                ctx.globalAlpha = 0.35
                                                ctx.fillRect(a.rect[0] * s, a.rect[1] * s, (a.rect[2] - a.rect[0]) * s, (a.rect[3] - a.rect[1]) * s)
                                            }
                                            ctx.globalAlpha = 1
                                        }
                                        for (const a of mine) draw(a)
                                        if (live) draw(live)
                                    }
                                }
                                // Textos e comentários (itens de verdade: dá para clicar)
                                Repeater {
                                    model: root.annots.filter(a => a.page === pg.index && (a.kind === "text" || a.kind === "note"))
                                    Item {
                                        required property var modelData
                                        x: modelData.rect[0] * root.scale
                                        y: modelData.rect[1] * root.scale
                                        width: modelData.kind === "note" ? 24 : (modelData.rect[2] - modelData.rect[0]) * root.scale
                                        height: modelData.kind === "note" ? 24 : (modelData.rect[3] - modelData.rect[1]) * root.scale
                                        Text {
                                            visible: parent.modelData.kind === "text"
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: parent.modelData.text ?? ""
                                            color: parent.modelData.color
                                            font.family: "Helvetica"; font.pixelSize: (parent.modelData.size ?? 14) * root.scale
                                        }
                                        Rectangle {
                                            visible: parent.modelData.kind === "note"
                                            anchors.fill: parent
                                            radius: ShellState.rXs
                                            color: parent.modelData.color
                                            Text { anchors.centerIn: parent; text: "󰆉"; color: "#000000"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13 }
                                            // Balão com o comentário ao passar o mouse
                                            Rectangle {
                                                visible: noteHover.hovered && (parent.parent.modelData.text ?? "") !== ""
                                                x: 28; y: -4
                                                width: Math.min(260, tipText.implicitWidth + 20); height: tipText.implicitHeight + 14
                                                radius: ShellState.rSm; color: ShellState.s2; z: 5
                                                Text { id: tipText; x: 10; y: 7; width: Math.min(240, implicitWidth); wrapMode: Text.WordWrap; text: parent.parent.parent.modelData.text ?? ""; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
                                            }
                                            HoverHandler { id: noteHover }
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            enabled: root.tool !== "eraser"
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.editNote(parent.modelData)
                                        }
                                    }
                                }
                                // Desenhar / marcar / apagar
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: root.tool !== "hand"
                                    cursorShape: root.tool === "text" ? Qt.IBeamCursor : root.tool === "eraser" ? Qt.PointingHandCursor : Qt.CrossCursor
                                    property real sx: 0
                                    property real sy: 0
                                    function pt(m) { return [m.x / root.scale, m.y / root.scale] }
                                    onPressed: m => {
                                        const p = pt(m)
                                        sx = p[0]; sy = p[1]
                                        if (root.tool === "pen") ink.live = { kind: "ink", page: pg.index, color: root.color.toString(), width: 2, strokes: [[p]] }
                                        else if (root.tool === "marker") ink.live = { kind: "highlight", page: pg.index, color: root.color.toString(), rect: [p[0], p[1], p[0], p[1]] }
                                        else if (root.tool === "eraser") root.removeAt(pg.index, p[0], p[1])
                                    }
                                    onPositionChanged: m => {
                                        if (!ink.live) { if (root.tool === "eraser" && pressed) { const p = pt(m); root.removeAt(pg.index, p[0], p[1]) } return }
                                        const p = pt(m)
                                        if (ink.live.kind === "ink") ink.live.strokes[0].push(p)
                                        else ink.live.rect = [Math.min(sx, p[0]), Math.min(sy, p[1]), Math.max(sx, p[0]), Math.max(sy, p[1])]
                                        ink.requestPaint()
                                    }
                                    onReleased: m => {
                                        const p = pt(m)
                                        if (ink.live) {
                                            const a = ink.live
                                            ink.live = null
                                            if (a.kind === "ink" && a.strokes[0].length > 1) root.add(a)
                                            else if (a.kind === "highlight" && a.rect[2] - a.rect[0] > 4) {
                                                // Marca-texto: no mínimo uma linha de altura
                                                if (a.rect[3] - a.rect[1] < 12) { const c = (a.rect[1] + a.rect[3]) / 2; a.rect[1] = c - 7; a.rect[3] = c + 7 }
                                                root.add(a)
                                            }
                                            ink.requestPaint()
                                        } else if (root.tool === "text") {
                                            const a = { kind: "text", page: pg.index, color: root.color.toString(), size: 14, rect: [p[0], p[1] - 4, Math.min(pg.size[0] - 10, p[0] + 260), p[1] + 30], text: "" }
                                            root.add(a); root.editNote(a)
                                        } else if (root.tool === "note") {
                                            const a = { kind: "note", page: pg.index, color: root.color.toString(), rect: [p[0] - 10, p[1] - 10, p[0] + 10, p[1] + 10], text: "" }
                                            root.add(a); root.editNote(a)
                                        }
                                    }
                                }
                            }
                            // Número da página
                            Text {
                                anchors.right: paper.left; anchors.rightMargin: 10
                                anchors.bottom: paper.bottom
                                visible: win.width > 900
                                text: pg.index + 1
                                color: ShellState.textFaint
                                font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                        }
                    }
                    // Nome do arquivo e página atual (discreto, embaixo)
                    Rectangle {
                        visible: root.path !== ""
                        anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 14
                        width: Math.min(parent.width - 40, infoRow.implicitWidth + 28); height: 28; radius: 8
                        color: Qt.alpha(ShellState.s2, 0.9)
                        Row {
                            id: infoRow
                            anchors.centerIn: parent
                            spacing: 10
                            Text {
                                width: Math.min(implicitWidth, 320)
                                elide: Text.ElideMiddle
                                text: root.path.replace(/^.*\//, "") + (root.dirty ? "  •" : "")
                                color: ShellState.textDim
                                font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                            Text {
                                visible: root.pages.length > 1
                                text: (viewer.indexAt(10, viewer.contentY + viewer.height / 3) + 1 || 1) + " / " + root.pages.length
                                color: ShellState.fg
                                font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true
                            }
                        }
                    }

                    // Sem PDF: abrir e recentes
                    ColumnLayout {
                        anchors.centerIn: parent
                        visible: root.path === ""
                        width: Math.min(460, parent.width - 40)
                        spacing: 14
                        Text { Layout.alignment: Qt.AlignHCenter; text: "󰈦"; color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 54 }
                        Text { Layout.alignment: Qt.AlignHCenter; text: I18n.t("Abra um PDF para ler e corrigir"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 18; font.bold: true }
                        Btn { Layout.alignment: Qt.AlignHCenter; primary: true; text: I18n.t("Abrir PDF (Ctrl+O)"); onClicked: root.pick() }
                        Text { visible: root.recent.length > 0; text: I18n.t("Recentes"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12; topPadding: 10 }
                        Repeater {
                            model: root.recent.slice(0, 6)
                            Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 44; radius: ShellState.rMd
                                color: rArea.containsMouse ? ShellState.s2 : ShellState.s0
                                Text { x: 14; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 28; elide: Text.ElideMiddle; text: "󰈦  " + parent.modelData.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                                MouseArea { id: rArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openFile(parent.modelData.path) }
                            }
                        }
                    }
                }
        }

        // ---- Menus da barra lateral ----
        MouseArea {
            anchors.fill: parent
            visible: root.popup !== ""
            z: 39
            onClicked: root.popup = ""
        }
        Rectangle {
            id: zoomPop
            visible: root.popup === "zoom"
            z: 40
            x: rail.width + 8
            y: Math.max(8, Math.min(root.popY - 8, win.height - height - 8))
            width: 210
            height: zoomCol.implicitHeight + 16
            radius: ShellState.rMd
            color: ShellState.s1
            border.color: ShellState.s3
            ColumnLayout {
                id: zoomCol
                anchors.fill: parent; anchors.margins: 8
                spacing: 2
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    IconBtn { glyph: "󰍴"; tip: I18n.t("Diminuir"); keys: "Ctrl −"; tipRight: false; onClicked: root.setZoom(root.scale / 1.15) }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: Math.round(root.scale * 100) + "%"
                        color: ShellState.fg
                        font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true
                    }
                    IconBtn { glyph: "󰐕"; tip: I18n.t("Aumentar"); keys: "Ctrl +"; onClicked: root.setZoom(root.scale * 1.15) }
                }
                Rectangle { Layout.fillWidth: true; Layout.topMargin: 4; Layout.bottomMargin: 4; height: 1; color: ShellState.s3 }
                MenuRow { text: I18n.t("Ajustar à largura"); keys: "Ctrl+0"; checked: root.fitMode === "width"; onClicked: { root.setFit("width"); root.popup = "" } }
                MenuRow { text: I18n.t("Página inteira"); keys: "Ctrl+9"; checked: root.fitMode === "page"; onClicked: { root.setFit("page"); root.popup = "" } }
                Rectangle { Layout.fillWidth: true; Layout.topMargin: 4; Layout.bottomMargin: 4; height: 1; color: ShellState.s3 }
                Repeater {
                    model: [50, 75, 100, 125, 150, 200]
                    MenuRow {
                        required property int modelData
                        text: modelData + "%"
                        checked: root.fitMode === "" && Math.abs(root.zoom - modelData / 100) < 0.005
                        onClicked: { root.setZoom(modelData / 100); root.popup = "" }
                    }
                }
            }
        }
        Rectangle {
            visible: root.popup === "color"
            z: 40
            x: rail.width + 8
            y: Math.max(8, Math.min(root.popY - 2, win.height - height - 8))
            width: colorRow.implicitWidth + 20
            height: 42
            radius: 12
            color: ShellState.s1
            border.color: ShellState.s3
            Row {
                id: colorRow
                anchors.centerIn: parent
                spacing: 10
                Repeater {
                    model: root.palette
                    Rectangle {
                        required property color modelData
                        width: 22; height: 22; radius: 11
                        color: modelData
                        border.width: Qt.colorEqual(root.color, modelData) ? 2.5 : (Qt.colorEqual(modelData, "#1c1c1e") ? 1 : 0)
                        border.color: Qt.colorEqual(root.color, modelData) ? "#ffffff" : ShellState.s5
                        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: { root.color = parent.modelData; root.popup = "" } }
                    }
                }
            }
        }

        // ---- Imprimir ----
        Rectangle {
            anchors.fill: parent
            visible: root.printOpen
            z: 45
            color: Qt.rgba(0, 0, 0, 0.55)
            MouseArea { anchors.fill: parent; onClicked: root.printOpen = false }
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(420, parent.width - 40)
                height: prCol.implicitHeight + 40
                radius: ShellState.rXl
                color: ShellState.s1
                border.color: ShellState.s4
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    id: prCol
                    x: 20; y: 20
                    width: parent.width - 40
                    spacing: 14
                    RowLayout {
                        spacing: 10
                        Text { text: "󰐪"; color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 22 }
                        ColumnLayout {
                            spacing: 0
                            Text { text: I18n.t("Imprimir"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 17; font.bold: true }
                            Text {
                                Layout.maximumWidth: prCol.width - 40
                                elide: Text.ElideMiddle
                                text: root.path.replace(/^.*\//, "") + " · " + root.pages.length + " " + I18n.t("páginas") + (root.annots.length ? " · " + I18n.t("com as anotações") : "")
                                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                        }
                    }
                    PrRow {
                        label: I18n.t("Impressora")
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: root.printers
                                PrPill { required property string modelData; text: modelData.replace(/_/g, " "); on: root.printer === modelData; onPicked: root.printer = modelData }
                            }
                            Text { visible: root.printers.length === 0; text: I18n.t("Nenhuma impressora (Configurações › Impressoras)"); color: ShellState.orange; font.family: ShellState.uiFont; font.pixelSize: 12 }
                        }
                    }
                    PrRow {
                        label: I18n.t("Cópias")
                        Row {
                            spacing: 8
                            PrPill { text: "−"; onPicked: root.copies = Math.max(1, root.copies - 1) }
                            Text { anchors.verticalCenter: parent.verticalCenter; width: 28; horizontalAlignment: Text.AlignHCenter; text: root.copies; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                            PrPill { text: "+"; onPicked: root.copies = Math.min(99, root.copies + 1) }
                        }
                    }
                    PrRow {
                        label: I18n.t("Páginas")
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            PrPill { text: I18n.t("Todas"); on: root.pageMode === "all"; onPicked: root.pageMode = "all" }
                            PrPill { text: I18n.t("Esta") + " (" + root.currentPage + ")"; on: root.pageMode === "current"; onPicked: root.pageMode = "current" }
                            PrPill { text: I18n.t("Escolher"); on: root.pageMode === "range"; onPicked: { root.pageMode = "range"; rangeIn.forceActiveFocus() } }
                            Rectangle {
                                visible: root.pageMode === "range"
                                width: 110; height: 28; radius: 8
                                color: ShellState.s2; border.color: ShellState.s4
                                TextInput {
                                    id: rangeIn
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                    verticalAlignment: TextInput.AlignVCenter
                                    text: root.pageRange
                                    onTextEdited: root.pageRange = text
                                    onAccepted: root.doPrint()
                                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                                    Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "1-3, 5"; color: ShellState.textFaint; font: parent.font }
                                }
                            }
                        }
                    }
                    PrRow {
                        label: I18n.t("Cor")
                        Row {
                            spacing: 6
                            PrPill { text: I18n.t("Colorida"); on: !root.gray; onPicked: root.gray = false }
                            PrPill { text: I18n.t("Preto e branco"); on: root.gray; onPicked: root.gray = true }
                        }
                    }
                    PrRow {
                        label: I18n.t("Lados")
                        Row {
                            spacing: 6
                            PrPill { text: I18n.t("Um lado"); on: !root.duplex; onPicked: root.duplex = false }
                            PrPill { text: I18n.t("Frente e verso"); on: root.duplex; onPicked: root.duplex = true }
                        }
                    }
                    Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: I18n.t("Papel A4, ajustado à página."); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                    RowLayout {
                        Layout.fillWidth: true
                        Item { Layout.fillWidth: true }
                        Btn { text: I18n.t("Cancelar"); onClicked: root.printOpen = false }
                        Btn { text: I18n.t("Imprimir"); primary: true; enabled: root.printer !== ""; opacity: enabled ? 1 : 0.4; onClicked: root.doPrint() }
                    }
                }
            }
        }

        // Texto / comentário
        Rectangle {
            id: noteEditor
            property var target: null
            property alias text: noteInput.text
            visible: false
            anchors.centerIn: parent
            width: Math.min(440, parent.width - 40); height: 200
            radius: ShellState.rXl; color: ShellState.s1; z: 20
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 18
                spacing: 10
                Text { text: noteEditor.target?.kind === "note" ? I18n.t("Comentário") : I18n.t("Texto na página"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                Rectangle {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    radius: ShellState.rMd; color: ShellState.s2
                    TextEdit {
                        id: noteInput
                        anchors.fill: parent; anchors.margins: 12
                        wrapMode: TextEdit.Wrap
                        color: ShellState.fg
                        font.family: ShellState.uiFont; font.pixelSize: 14
                        Keys.onReturnPressed: e => { if (!(e.modifiers & Qt.ShiftModifier)) { noteEditor.commit(); e.accepted = true } else e.accepted = false }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { Layout.fillWidth: true; text: I18n.t("Enter salva · Shift+Enter nova linha"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                    Btn { text: I18n.t("Apagar"); small: true; onClicked: { root.annots = root.annots.filter(a => a !== noteEditor.target); root.dirty = true; noteEditor.visible = false } }
                    Btn { text: "OK"; small: true; primary: true; onClicked: noteEditor.commit() }
                }
            }
            function commit() {
                const t = noteInput.text.trim()
                const tg = target
                visible = false
                if (!tg) return
                if (!t) { root.annots = root.annots.filter(a => a !== tg); root.dirty = true; return }
                // Ajusta a caixa do texto ao tamanho das linhas
                const lines = t.split("\n").length
                const copy = Object.assign({}, tg, { text: t })
                if (copy.kind === "text") copy.rect = [tg.rect[0], tg.rect[1], tg.rect[2], tg.rect[1] + Math.max(24, lines * 20)]
                root.annots = root.annots.map(a => a === tg ? copy : a)
                root.dirty = true
            }
        }
        Rectangle {
            visible: root.toast !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            width: tText.implicitWidth + 32; height: 28; radius: 8
            color: ShellState.s2; z: 30
            Text { id: tText; anchors.centerIn: parent; text: root.toast; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        }
    }

    component IconBtn: Rectangle {
        id: ib
        property string glyph
        property bool active: false
        property bool selected: false
        property string tip                    // nome que aparece ao passar o mouse
        property string keys                   // atalho (opcional), mais apagado
        property bool tipRight: true           // rótulo à direita (barra lateral) ou à esquerda
        property bool tipOn: false
        signal clicked()
        implicitWidth: 38; implicitHeight: 38; radius: ShellState.rSm
        color: selected ? ShellState.accent : ibArea.containsMouse ? ShellState.s3 : "transparent"
        Behavior on color { ColorAnimation { duration: Kit.durFast } }
        Text { anchors.centerIn: parent; opacity: ib.enabled ? 1 : 0.35; text: ib.glyph; color: ib.selected ? ShellState.onAccent : ib.active ? ShellState.accent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 17 }
        MouseArea {
            id: ibArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: { if (containsMouse && ib.tip) tipDelay.restart(); else { tipDelay.stop(); ib.tipOn = false } }
            onClicked: { tipDelay.stop(); ib.tipOn = false; if (ib.enabled) ib.clicked() }
        }
        Timer { id: tipDelay; interval: 350; onTriggered: ib.tipOn = true }
        // Rótulo minimalista
        Rectangle {
            visible: opacity > 0
            opacity: ib.tipOn ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
            z: 50
            x: ib.tipRight ? ib.width + 10 : -width - 10
            anchors.verticalCenter: parent.verticalCenter
            width: tipRow.implicitWidth + 18
            height: 26
            radius: ShellState.rXs
            color: ShellState.s2
            border.color: ShellState.s3
            Row {
                id: tipRow
                anchors.centerIn: parent
                spacing: 8
                Text { text: ib.tip; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
                Text { visible: ib.keys !== ""; text: ib.keys; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
            }
        }
    }
    component Sep: Rectangle {
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: 6; Layout.bottomMargin: 6
        implicitWidth: 26; implicitHeight: 1
        color: ShellState.s3
    }
    component PrRow: RowLayout {
        property string label
        default property alias content: prSlot.data
        Layout.fillWidth: true
        spacing: 12
        Text { Layout.preferredWidth: 78; Layout.alignment: Qt.AlignTop; topPadding: 7; text: parent.label; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
        Item { id: prSlot; Layout.fillWidth: true; implicitHeight: childrenRect.height }
    }
    component PrPill: Rectangle {
        id: pp
        property string text
        property bool on: false
        signal picked()
        implicitWidth: ppT.implicitWidth + 24
        implicitHeight: 32
        width: implicitWidth; height: implicitHeight
        radius: 16
        color: on ? Qt.alpha(ShellState.accent, 0.22) : ppA.containsMouse ? ShellState.s4 : ShellState.s2
        Text { id: ppT; anchors.centerIn: parent; text: pp.text; color: pp.on ? ShellState.accent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: pp.on }
        MouseArea { id: ppA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pp.picked() }
    }
    component MenuRow: Rectangle {
        id: mr
        property string text
        property string keys
        property bool checked: false
        signal clicked()
        Layout.fillWidth: true
        implicitHeight: 32
        radius: ShellState.rSm
        color: mrArea.containsMouse ? ShellState.s3 : "transparent"
        Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: mr.text; color: mr.checked ? ShellState.accent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        Text {
            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
            text: mr.checked ? "󰄬" : mr.keys
            color: mr.checked ? ShellState.accent : ShellState.textFaint
            font.family: mr.checked ? "JetBrainsMono Nerd Font" : ShellState.uiFont; font.pixelSize: mr.checked ? 15 : 11
        }
        MouseArea { id: mrArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mr.clicked() }
    }
    component Btn: Rectangle {
        id: b
        property string text
        property bool primary: false
        property bool small: false
        signal clicked()
        implicitWidth: bText.implicitWidth + (small ? 24 : 32); implicitHeight: small ? 32 : 38; radius: height / 2
        color: primary ? (bArea.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent) : (bArea.containsMouse ? ShellState.s4 : ShellState.s2)
        Text { id: bText; anchors.centerIn: parent; text: b.text; color: b.primary ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true }
        MouseArea { id: bArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
}
