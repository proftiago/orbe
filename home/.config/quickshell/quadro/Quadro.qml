// Orbe Quadro: quadro branco para explicar desenhando (bom para compartilhar
// no Meet). Fundos branco, preto ou verde-lousa, com pauta ou quadriculado;
// caneta, marca-texto, linha, seta, retângulo, círculo, texto e borracha;
// várias páginas; desfazer/refazer; tela cheia (F11). Salva sozinho em
// ~/Documents/Quadros/<nome>.json e exporta as páginas em PDF para mandar aos
// alunos.
//   qs ipc call quadro toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../services"

Scope {
    id: root

    property bool shown: false
    readonly property int pw: 1600
    readonly property int ph: 900
    readonly property string dir: Quickshell.env("HOME") + "/Documents/Quadros"

    property string name: ""
    property var pages: [[]]                // cada página: lista de traços
    property int page: 0
    property string bg: "white"             // white | black | green
    property string paper: "plain"          // plain | lines | grid
    property string tool: "pen"
    property color color: ShellState.s2
    property int size: 1                    // 0 fino, 1 médio, 2 grosso
    property var undoStack: []
    property var redoStack: []
    property var boards: []
    property bool listOpen: false
    property string toast: ""
    readonly property var colors: bg === "white" ? ["#1c1c1e", "#ff453a", "#0a84ff", "#30d158", "#ff9f0a", "#bf5af2"]
                                                 : ["#ffffff", "#ff6961", "#64d2ff", "#7ee787", "#ffd60a", "#da8fff"]
    readonly property color bgColor: bg === "white" ? "#fbfbf8" : bg === "black" ? "#111214" : "#1f3b2d"
    readonly property color lineColor: bg === "white" ? "#1a0a84ff" : "#22ffffff"

    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown; if (root.shown && !root.name) root.newBoard() }
        function demo(): void {
            root.pages[root.page] = root.pages[root.page].concat([
                { tool: "text", color: root.colors[0], width: 2, x: 120, y: 90, text: "Present Perfect", fs: 64 },
                { tool: "arrow", color: root.colors[1], width: 6, pts: [140, 260, 520, 260] },
                { tool: "rect", color: root.colors[2], width: 5, pts: [580, 200, 1100, 330] },
                { tool: "text", color: root.colors[2], width: 2, x: 610, y: 238, text: "have + past participle", fs: 40 },
                { tool: "ellipse", color: root.colors[3], width: 5, pts: [1180, 180, 1460, 360] },
                { tool: "marker", color: "#ffd60a", width: 26, pts: [120, 470, 260, 468, 420, 472, 640, 470] },
                { tool: "text", color: root.colors[0], width: 2, x: 130, y: 440, text: "I have lived here for 5 years.", fs: 44 }])
            root.pagesChanged(); root.changed()
        }
        function exportPdf(): void { root.exportPdf() }
    }
    function say(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 2800; onTriggered: root.toast = "" }

    // ---------- Arquivos ----------
    FileView { id: boardFile; path: root.name ? root.dir + "/" + root.name + ".json" : Quickshell.statePath("quadro-none"); printErrors: false; blockLoading: true }
    Timer { id: saveLater; interval: 800; onTriggered: root.save() }
    function changed() { saveLater.restart(); canvas.requestPaint(); strip.version++ }
    function save() {
        if (!name) return
        Quickshell.execDetached(["mkdir", "-p", dir])
        boardFile.setText(JSON.stringify({ pages: pages, bg: bg, paper: paper }))
    }
    function newBoard() {
        if (name) save()
        name = I18n.t("Quadro") + " " + new Date().toLocaleString(Qt.locale("C"), "yyyy-MM-dd HH-mm")
        pages = [[]]; page = 0; undoStack = []; redoStack = []
        canvas.requestPaint()
    }
    function openBoard(n) {
        if (name) save()
        name = n
        try { const d = JSON.parse(boardFile.text()); pages = d.pages?.length ? d.pages : [[]]; bg = d.bg ?? "white"; paper = d.paper ?? "plain" } catch (e) { pages = [[]] }
        page = 0; undoStack = []; redoStack = []
        listOpen = false
        canvas.requestPaint(); strip.version++
    }
    Process {
        id: lister
        command: ["sh", "-c", 'mkdir -p "$1"; ls -t "$1" | grep "\\.json$" | head -40', "sh", root.dir]
        stdout: StdioCollector { onStreamFinished: root.boards = text.split("\n").filter(x => x).map(x => x.replace(/\.json$/, "")) }
    }
    onBgChanged: { color = colors[0]; changed() }
    onPaperChanged: changed()

    // ---------- Edição ----------
    function snapshot() { undoStack = undoStack.concat([JSON.stringify(pages[page])]).slice(-80); redoStack = [] }
    function add(s) { snapshot(); const p = pages.slice(); p[page] = p[page].concat([s]); pages = p; changed() }
    function undo() { if (!undoStack.length) return; redoStack = redoStack.concat([JSON.stringify(pages[page])]); const p = pages.slice(); p[page] = JSON.parse(undoStack[undoStack.length - 1]); undoStack = undoStack.slice(0, -1); pages = p; changed() }
    function redo() { if (!redoStack.length) return; undoStack = undoStack.concat([JSON.stringify(pages[page])]); const p = pages.slice(); p[page] = JSON.parse(redoStack[redoStack.length - 1]); redoStack = redoStack.slice(0, -1); pages = p; changed() }
    function clearPage() { snapshot(); const p = pages.slice(); p[page] = []; pages = p; changed() }
    function addPage() { const p = pages.slice(); p.splice(page + 1, 0, []); pages = p; page++; undoStack = []; redoStack = []; changed() }
    function removePage() { if (pages.length < 2) { clearPage(); return } const p = pages.slice(); p.splice(page, 1); pages = p; page = Math.min(page, pages.length - 1); undoStack = []; changed() }
    function goPage(i) { page = Math.max(0, Math.min(pages.length - 1, i)); undoStack = []; redoStack = []; canvas.requestPaint() }
    function widthOf(t) { return t === "marker" ? [18, 28, 44][size] : t === "eraser" ? 30 : [3, 6, 11][size] }
    function erase(x, y) {
        const hit = s => s.tool === "text" ? (x >= s.x - 10 && x <= s.x + s.text.length * s.fs * 0.55 && y >= s.y - 10 && y <= s.y + s.fs * 1.3)
                                           : s.pts.some((v, i) => i % 2 === 0 && Math.abs(v - x) < 22 && Math.abs(s.pts[i + 1] - y) < 22)
        const cur = pages[page]
        const keep = cur.filter(s => !hit(s))
        if (keep.length !== cur.length) { snapshot(); const p = pages.slice(); p[page] = keep; pages = p; changed() }
    }

    function paintStroke(ctx, s) {
        ctx.strokeStyle = s.color; ctx.fillStyle = s.color
        ctx.lineCap = "round"; ctx.lineJoin = "round"
        ctx.lineWidth = s.width
        ctx.globalAlpha = s.tool === "marker" ? 0.35 : 1
        if (s.tool === "text") { ctx.font = "600 " + s.fs + "px \"" + ShellState.uiFont + "\""; ctx.textBaseline = "top"; ctx.fillText(s.text, s.x, s.y); ctx.globalAlpha = 1; return }
        const p = s.pts
        if (p.length < 4) return
        const [x1, y1, x2, y2] = [p[0], p[1], p[p.length - 2], p[p.length - 1]]
        ctx.beginPath()
        if (s.tool === "line" || s.tool === "arrow") {
            ctx.moveTo(x1, y1); ctx.lineTo(x2, y2); ctx.stroke()
            if (s.tool === "arrow") {
                const a = Math.atan2(y2 - y1, x2 - x1), h = 14 + s.width * 2.5
                ctx.beginPath(); ctx.moveTo(x2, y2)
                ctx.lineTo(x2 - h * Math.cos(a - 0.45), y2 - h * Math.sin(a - 0.45))
                ctx.lineTo(x2 - h * Math.cos(a + 0.45), y2 - h * Math.sin(a + 0.45))
                ctx.closePath(); ctx.fill()
            }
        } else if (s.tool === "rect") {
            ctx.strokeRect(Math.min(x1, x2), Math.min(y1, y2), Math.abs(x2 - x1), Math.abs(y2 - y1))
        } else if (s.tool === "ellipse") {
            ctx.ellipse(Math.min(x1, x2), Math.min(y1, y2), Math.abs(x2 - x1), Math.abs(y2 - y1)); ctx.stroke()
        } else {
            ctx.moveTo(p[0], p[1])
            for (let i = 2; i < p.length - 2; i += 2) ctx.quadraticCurveTo(p[i], p[i + 1], (p[i] + p[i + 2]) / 2, (p[i + 1] + p[i + 3]) / 2)
            ctx.lineTo(x2, y2); ctx.stroke()
        }
        ctx.globalAlpha = 1
    }
    function paintPaper(ctx) {
        ctx.fillStyle = bgColor; ctx.fillRect(0, 0, pw, ph)
        if (paper === "plain") return
        ctx.strokeStyle = lineColor; ctx.lineWidth = 1.5
        ctx.beginPath()
        for (let y = 60; y < ph; y += 60) { ctx.moveTo(0, y); ctx.lineTo(pw, y) }
        if (paper === "grid") for (let x = 60; x < pw; x += 60) { ctx.moveTo(x, 0); ctx.lineTo(x, ph) }
        ctx.stroke()
    }

    // ---------- PDF ----------
    property int exporting: -1
    property var exported: []
    function exportPdf() {
        save()
        exported = []
        exporting = 0
        page = 0
        canvas.requestPaint()
        exportStep.restart()
    }
    Timer {
        id: exportStep
        interval: 250
        onTriggered: {
            const out = Quickshell.env("XDG_RUNTIME_DIR") + "/orbe-quadro-" + root.exporting + ".png"
            sheet.grabToImage(r => {
                r.saveToFile(out)
                root.exported = root.exported.concat([out])
                if (root.exporting < root.pages.length - 1) { root.exporting++; root.page = root.exporting; canvas.requestPaint(); exportStep.restart() }
                else {
                    const pdf = root.dir + "/" + root.name + ".pdf"
                    pdfProc.command = ["sh", "-c", 'out="$1"; shift; magick "$@" "$out" && rm -f "$@" && echo "$out"', "sh", pdf].concat(root.exported)
                    pdfProc.running = true
                    root.exporting = -1
                }
            }, Qt.size(root.pw, root.ph))
        }
    }
    Process {
        id: pdfProc
        stdout: StdioCollector { onStreamFinished: { if (text.trim()) { root.say(I18n.t("PDF salvo em Documentos/Quadros")); Quickshell.execDetached(["qs", "ipc", "call", "files", "open", root.dir]) } else root.say(I18n.t("Não deu para gerar o PDF")) } }
    }

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Quadro")
        implicitWidth: 1200
        implicitHeight: 780
        color: ShellState.bg
        onVisibleChanged: if (!visible) { root.shown = false; root.save() }

        Shortcut { sequence: "Ctrl+Z"; onActivated: root.undo() }
        Shortcut { sequence: "Ctrl+Shift+Z"; onActivated: root.redo() }
        Shortcut { sequence: "Ctrl+Y"; onActivated: root.redo() }
        Shortcut { sequence: "PgDown"; onActivated: root.goPage(root.page + 1) }
        Shortcut { sequence: "PgUp"; onActivated: root.goPage(root.page - 1) }
        Shortcut { sequence: "F11"; onActivated: Hyprland.dispatch("hl.dsp.window.fullscreen()") }
        Shortcut { sequence: "Escape"; enabled: !textIn.visible; onActivated: root.listOpen ? root.listOpen = false : root.shown = false }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ---- Ferramentas ----
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 58
                color: ShellState.s0
                Flickable {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                    contentWidth: tools.implicitWidth
                    clip: true
                    Row {
                        id: tools
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Btn { glyph: "󰉋"; onClicked: { lister.running = true; root.listOpen = !root.listOpen } }
                        Text { anchors.verticalCenter: parent.verticalCenter; width: Math.min(220, implicitWidth); elide: Text.ElideRight; text: root.name; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12; leftPadding: 4; rightPadding: 8 }
                        Sep {}
                        Repeater {
                            model: [["pen", "󰏪"], ["marker", "󰸱"], ["line", "󰕞"], ["arrow", "󰁜"], ["rect", "󰹟"], ["ellipse", "󰺡"], ["text", "󰊄"], ["eraser", "󰇾"]]
                            Btn { required property var modelData; glyph: modelData[1]; selected: root.tool === modelData[0]; onClicked: root.tool = modelData[0] }
                        }
                        Sep {}
                        Repeater {
                            model: root.colors
                            Rectangle {
                                required property string modelData
                                anchors.verticalCenter: parent.verticalCenter
                                width: 24; height: 24; radius: 12
                                color: modelData
                                border.width: Qt.colorEqual(root.color, modelData) ? 3 : 1
                                border.color: Qt.colorEqual(root.color, modelData) ? ShellState.accent : ShellState.s5
                                MouseArea { anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor; onClicked: root.color = parent.modelData }
                            }
                        }
                        Sep {}
                        Repeater {
                            model: 3
                            Btn {
                                required property int index
                                selected: root.size === index
                                onClicked: root.size = index
                                Rectangle { anchors.centerIn: parent; width: [5, 9, 14][parent.index]; height: width; radius: width / 2; color: parent.selected ? ShellState.onAccent : "#ffffff" }
                            }
                        }
                        Sep {}
                        Btn { glyph: "󰕌"; enabled: root.undoStack.length > 0; onClicked: root.undo() }
                        Btn { glyph: "󰑎"; enabled: root.redoStack.length > 0; onClicked: root.redo() }
                        Btn { glyph: "󰃢"; onClicked: root.clearPage() }
                        Sep {}
                        // Fundo e papel
                        Repeater {
                            model: [["white", "#fbfbf8"], ["black", "#111214"], ["green", "#1f3b2d"]]
                            Rectangle {
                                required property var modelData
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26; height: 26; radius: ShellState.rXs
                                color: modelData[1]
                                border.width: root.bg === modelData[0] ? 2 : 1
                                border.color: root.bg === modelData[0] ? ShellState.accent : ShellState.s5
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.bg = parent.modelData[0] }
                            }
                        }
                        Btn { glyph: root.paper === "plain" ? "󰘰" : root.paper === "lines" ? "󰉺" : "󰝘"; onClicked: root.paper = ({ plain: "lines", lines: "grid", grid: "plain" })[root.paper] }
                        Sep {}
                        Btn { glyph: "󰈦"; onClicked: root.exportPdf() }
                        Btn { glyph: "󰊓"; onClicked: Hyprland.dispatch("hl.dsp.window.fullscreen()") }
                    }
                }
            }

            // ---- Página ----
            Item {
                id: area
                Layout.fillWidth: true
                Layout.fillHeight: true
                readonly property real fit: Math.min((width - 24) / root.pw, (height - 24) / root.ph)
                Item {
                    id: sheet
                    width: root.pw; height: root.ph
                    transformOrigin: Item.TopLeft
                    scale: area.fit
                    x: (area.width - root.pw * area.fit) / 2
                    y: (area.height - root.ph * area.fit) / 2
                    Canvas {
                        id: canvas
                        anchors.fill: parent
                        renderStrategy: Canvas.Threaded
                        onPaint: {
                            const ctx = getContext("2d")
                            root.paintPaper(ctx)
                            for (const s of root.pages[root.page] ?? []) root.paintStroke(ctx, s)
                        }
                    }
                    Canvas {
                        id: live
                        anchors.fill: parent
                        property var cur: null
                        onPaint: { const ctx = getContext("2d"); ctx.clearRect(0, 0, width, height); if (cur) root.paintStroke(ctx, cur) }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: root.tool === "text" ? Qt.IBeamCursor : root.tool === "eraser" ? Qt.PointingHandCursor : Qt.CrossCursor
                        onPressed: m => {
                            if (root.tool === "text") { textIn.place(m.x, m.y); return }
                            if (root.tool === "eraser") { root.erase(m.x, m.y); return }
                            live.cur = { tool: root.tool, color: root.tool === "marker" && root.color === root.colors[0] ? "#ffd60a" : root.color.toString(), width: root.widthOf(root.tool), pts: [m.x, m.y] }
                        }
                        onPositionChanged: m => {
                            if (root.tool === "eraser" && pressed) { root.erase(m.x, m.y); return }
                            if (!live.cur) return
                            if (["pen", "marker"].includes(root.tool)) live.cur.pts.push(m.x, m.y)
                            else live.cur.pts = [live.cur.pts[0], live.cur.pts[1], m.x, m.y]
                            live.requestPaint()
                        }
                        onReleased: { if (live.cur && live.cur.pts.length >= 4) root.add(live.cur); live.cur = null; live.requestPaint() }
                    }
                    TextInput {
                        id: textIn
                        visible: false
                        color: root.color
                        font.family: ShellState.uiFont; font.pixelSize: [36, 52, 76][root.size]; font.weight: Font.DemiBold
                        function place(x, y) { commit(); textIn.x = x; textIn.y = y - 6; textIn.text = ""; visible = true; forceActiveFocus() }
                        function commit() {
                            if (visible && text.trim()) root.add({ tool: "text", color: root.color.toString(), width: 2, x: x, y: y + 6, text: text, fs: font.pixelSize })
                            visible = false; text = ""
                        }
                        onAccepted: commit()
                        onActiveFocusChanged: if (!activeFocus) commit()
                        Keys.onEscapePressed: { text = ""; visible = false }
                    }
                }
                // Página atual / total
                Rectangle {
                    anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 14
                    width: pgT.implicitWidth + 24; height: 30; radius: 15
                    color: Qt.alpha(ShellState.s2, 0.8)
                    Text { id: pgT; anchors.centerIn: parent; text: root.exporting >= 0 ? I18n.t("Exportando…") : (root.page + 1) + " / " + root.pages.length; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
                }
            }

            // ---- Páginas ----
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 92
                color: ShellState.s0
                ListView {
                    id: strip
                    property int version: 0
                    anchors.fill: parent; anchors.margins: 10
                    orientation: ListView.Horizontal
                    spacing: 10
                    model: root.pages.length + 1
                    clip: true
                    delegate: Rectangle {
                        required property int index
                        readonly property bool add: index === root.pages.length
                        width: 128; height: 72; radius: ShellState.rSm
                        color: add ? ShellState.s1 : root.bgColor
                        border.width: index === root.page ? 3 : 1
                        border.color: index === root.page ? ShellState.accent : ShellState.s4
                        Text { visible: parent.add; anchors.centerIn: parent; text: "󰐕"; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 22 }
                        Canvas {
                            visible: !parent.add
                            anchors.fill: parent; anchors.margins: 3
                            property int v: strip.version + (root.page === parent.index ? 0 : 0)
                            onVChanged: requestPaint()
                            onPaint: {
                                const ctx = getContext("2d"); ctx.reset()
                                ctx.scale(width / root.pw, height / root.ph)
                                for (const s of root.pages[parent.index] ?? []) root.paintStroke(ctx, s)
                            }
                            Component.onCompleted: requestPaint()
                        }
                        Text { visible: !parent.add; anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 6; text: parent.index + 1; color: root.bg === "white" ? ShellState.textDim : "#aaaaaa"; font.family: ShellState.uiFont; font.pixelSize: 10 }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: m => { if (parent.add) root.addPage(); else if (m.button === Qt.RightButton) { root.goPage(parent.index); root.removePage() } else root.goPage(parent.index) }
                        }
                    }
                }
            }
        }

        // ---- Quadros salvos ----
        Rectangle {
            visible: root.listOpen
            x: 12; y: 64
            width: 300; height: Math.min(parent.height - 90, bCol.implicitHeight + 20)
            radius: ShellState.rLg; color: ShellState.s1; z: 20
            Flickable {
                anchors.fill: parent; anchors.margins: 10
                contentHeight: bCol.implicitHeight
                clip: true
                Column {
                    id: bCol
                    width: parent.width
                    spacing: 2
                    Rectangle {
                        width: parent.width; height: 38; radius: ShellState.rSm
                        color: nA.containsMouse ? ShellState.s2 : "transparent"
                        Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: "󰐕  " + I18n.t("Novo quadro"); color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13 }
                        MouseArea { id: nA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.newBoard(); root.listOpen = false } }
                    }
                    Repeater {
                        model: root.boards
                        Rectangle {
                            required property string modelData
                            width: bCol.width; height: 38; radius: ShellState.rSm
                            color: bA.containsMouse ? ShellState.s2 : modelData === root.name ? ShellState.s1 : "transparent"
                            Text { x: 12; width: parent.width - 24; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: parent.modelData; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            MouseArea { id: bA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openBoard(parent.modelData) }
                        }
                    }
                }
            }
        }
        Rectangle {
            visible: root.toast !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 110
            width: tT.implicitWidth + 32; height: 36; radius: 18
            color: ShellState.s2; z: 30
            Text { id: tT; anchors.centerIn: parent; text: root.toast; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        }
    }

    component Sep: Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 26; color: ShellState.s4 }
    component Btn: Rectangle {
        id: b
        property string glyph: ""
        property bool selected: false
        signal clicked()
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: 38; height: 38; radius: 19
        opacity: enabled ? 1 : 0.35
        color: selected ? ShellState.accent : bA2.containsMouse ? ShellState.s4 : "transparent"
        Text { anchors.centerIn: parent; visible: b.glyph !== ""; text: b.glyph; color: b.selected ? ShellState.onAccent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 17 }
        MouseArea { id: bA2; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
}
