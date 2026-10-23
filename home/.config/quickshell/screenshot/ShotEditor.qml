// Editor de captura (botão de lápis na miniatura da captura):
// seta, caneta, retângulo, texto e borrão (pixeliza a área), em 5 cores.
// Salvar grava por cima da captura e copia; Copiar só copia a versão editada.
// Ctrl+Z desfaz, Ctrl+S salva, Ctrl+C copia, Esc fecha.
//   qs ipc call shotedit open ARQUIVO
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Scope {
    id: root

    property string path: ""
    property bool shown: false
    property var strokes: []             // { tool, color, width, pts } | { tool: "text", x, y, text, color, size }
    property string tool: "arrow"        // arrow | pen | rect | text | blur
    property color color: palette[0]
    readonly property var palette: ["#ff453a", "#ffd60a", "#30d158", "#0a84ff", "#ffffff"]
    property int imgW: probe.implicitWidth
    property int imgH: probe.implicitHeight
    readonly property real lineW: Math.max(3, Math.round(imgH / 240))
    readonly property int textSize: Math.max(18, Math.round(imgH / 30))
    readonly property string url: path ? "file://" + path : ""

    IpcHandler {
        target: "shotedit"
        function open(file: string): void {
            root.strokes = []
            root.path = file
            root.shown = true
        }
        // Testes: desenha um exemplo de cada ferramenta e salva uma cópia
        function demo(): void {
            const w = root.lineW, c = "#ff453a"
            root.strokes = [
                { tool: "blur", color: c, width: w, pts: [110, 230, 420, 275] },
                { tool: "rect", color: "#ffd60a", width: w, pts: [100, 140, 520, 290] },
                { tool: "arrow", color: c, width: w, pts: [800, 450, 540, 240] },
                { tool: "text", x: 560, y: 470, text: "Olhe aqui", color: "#ffffff", size: root.textSize }
            ]
        }
        function copy(): void { root.save(false) }
    }
    function close() {
        shown = false
        path = ""
    }
    function undo() { strokes = strokes.slice(0, -1) }

    // Grava a imagem editada: por cima da captura (salvar) ou num arquivo à parte (copiar)
    function save(overwrite) {
        commitText()
        const out = overwrite ? path : Quickshell.env("XDG_RUNTIME_DIR") + "/orbe-captura-editada.png"
        // Imagem + borrões + desenhos, no tamanho real da captura (o Canvas.save()
        // resolve o caminho contra o endereço da config do Quickshell e falha)
        sheet.grabToImage(r => {
            if (!r.saveToFile(out)) return
            Quickshell.execDetached(["sh", "-c", 'wl-copy < "$1"', "sh", out])
            Island.show("shot", { path: out }, 2200)
            root.close()
        }, Qt.size(imgW, imgH))
    }

    Image { id: probe; source: root.url; visible: false; cache: false }

    // ---- Desenho ----
    function rectOf(p) {
        return { x: Math.min(p[0], p[2]), y: Math.min(p[1], p[3]), w: Math.abs(p[2] - p[0]), h: Math.abs(p[3] - p[1]) }
    }
    function paintStroke(ctx, s, preview) {
        ctx.strokeStyle = s.color; ctx.fillStyle = s.color
        ctx.lineCap = "round"; ctx.lineJoin = "round"
        ctx.lineWidth = s.width
        if (s.tool === "text") {
            ctx.font = "bold " + s.size + "px \"" + ShellState.uiFont + "\""
            ctx.textBaseline = "top"
            // Contorno escuro para ler sobre qualquer fundo
            ctx.lineWidth = Math.max(3, s.size / 6); ctx.strokeStyle = "rgba(0,0,0,0.55)"
            ctx.strokeText(s.text, s.x, s.y)
            ctx.fillText(s.text, s.x, s.y)
            return
        }
        const p = s.pts
        if (p.length < 4) return
        if (s.tool === "blur") {
            const r = rectOf(p)
            if (preview) { ctx.setLineDash([6, 6]); ctx.lineWidth = 2; ctx.strokeStyle = "#ffffff"; ctx.strokeRect(r.x, r.y, r.w, r.h); ctx.setLineDash([]) }
            return
        }
        if (s.tool === "rect") { const r = rectOf(p); ctx.strokeRect(r.x, r.y, r.w, r.h); return }
        if (s.tool === "arrow") {
            const x1 = p[0], y1 = p[1], x2 = p[2], y2 = p[3]
            const a = Math.atan2(y2 - y1, x2 - x1), head = s.width * 5
            ctx.beginPath(); ctx.moveTo(x1, y1); ctx.lineTo(x2 - Math.cos(a) * head * 0.6, y2 - Math.sin(a) * head * 0.6); ctx.stroke()
            ctx.beginPath(); ctx.moveTo(x2, y2)
            ctx.lineTo(x2 - head * Math.cos(a - 0.45), y2 - head * Math.sin(a - 0.45))
            ctx.lineTo(x2 - head * Math.cos(a + 0.45), y2 - head * Math.sin(a + 0.45))
            ctx.closePath(); ctx.fill()
            return
        }
        ctx.beginPath(); ctx.moveTo(p[0], p[1])
        for (let i = 2; i < p.length - 2; i += 2)
            ctx.quadraticCurveTo(p[i], p[i + 1], (p[i] + p[i + 2]) / 2, (p[i + 1] + p[i + 3]) / 2)
        ctx.lineTo(p[p.length - 2], p[p.length - 1])
        ctx.stroke()
    }

    // Texto sendo digitado
    property var textAt: null            // { x, y } na imagem
    function commitText() {
        if (textAt && textField.text.trim())
            strokes = strokes.concat([{ tool: "text", x: textAt.x, y: textAt.y, text: textField.text, color: color.toString(), size: textSize }])
        textAt = null
        textField.text = ""
    }

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Captura")
        implicitWidth: 1100
        implicitHeight: 720
        color: ShellState.bg
        onVisibleChanged: if (!visible && root.shown) root.close()

        Item {
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => {
                if (root.textAt) return
                if (e.key === Qt.Key_Escape) root.close()
                else if (e.modifiers & Qt.ControlModifier) {
                    if (e.key === Qt.Key_Z) root.undo()
                    else if (e.key === Qt.Key_S) root.save(true)
                    else if (e.key === Qt.Key_C) root.save(false)
                    else return
                } else return
                e.accepted = true
            }

            // ---- Barra de ferramentas ----
            Rectangle {
                id: toolbar
                anchors.top: parent.top; anchors.topMargin: 16
                anchors.horizontalCenter: parent.horizontalCenter
                width: tools.implicitWidth + 20; height: 48; radius: 24
                color: ShellState.s1
                Row {
                    id: tools
                    anchors.centerIn: parent
                    spacing: 6
                    Repeater {
                        model: [{ id: "arrow", glyph: "󰁜" }, { id: "pen", glyph: "󰏪" }, { id: "rect", glyph: "󰹟" },
                                { id: "text", glyph: "󰊄" }, { id: "blur", glyph: "󰂵" }]
                        ToolBtn {
                            required property var modelData
                            glyph: modelData.glyph
                            selected: root.tool === modelData.id
                            onClicked: { root.commitText(); root.tool = modelData.id }
                        }
                    }
                    Sep {}
                    Repeater {
                        model: root.palette
                        Rectangle {
                            required property color modelData
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22; height: 22; radius: 11
                            color: modelData
                            border.width: Qt.colorEqual(root.color, modelData) ? 3 : 0
                            border.color: "#ffffff"
                            MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: root.color = parent.modelData }
                        }
                    }
                    Sep {}
                    ToolBtn { glyph: "󰕌"; enabled: root.strokes.length > 0; onClicked: root.undo() }
                    Sep {}
                    TextBtn { text: I18n.t("Copiar"); onClicked: root.save(false) }
                    TextBtn { text: I18n.t("Salvar"); primary: true; onClicked: root.save(true) }
                    ToolBtn { glyph: "󰅖"; onClicked: root.close() }
                }
            }

            // ---- Imagem ----
            Item {
                id: area
                anchors.top: toolbar.bottom; anchors.topMargin: 16
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.margins: 20
                clip: true
                readonly property real fit: root.imgW > 0 ? Math.min(width / root.imgW, height / root.imgH, 1) : 1

                Item {
                    id: sheet
                    width: root.imgW; height: root.imgH
                    transformOrigin: Item.TopLeft
                    scale: area.fit
                    x: (area.width - root.imgW * area.fit) / 2
                    y: (area.height - root.imgH * area.fit) / 2

                    Image {
                        id: shot
                        anchors.fill: parent
                        source: root.url
                        cache: false
                    }
                    // Borrão: o pedaço da imagem reduzido e ampliado sem suavizar (mosaico)
                    Repeater {
                        model: root.strokes.filter(s => s.tool === "blur")
                        ShaderEffectSource {
                            required property var modelData
                            readonly property var r: root.rectOf(modelData.pts)
                            readonly property int block: Math.max(8, Math.round(root.imgH / 70))
                            x: r.x; y: r.y; width: r.w; height: r.h
                            sourceItem: shot
                            sourceRect: Qt.rect(r.x, r.y, r.w, r.h)
                            textureSize: Qt.size(Math.max(1, Math.round(r.w / block)), Math.max(1, Math.round(r.h / block)))
                            smooth: false
                            live: false
                        }
                    }
                    // Setas, caneta, retângulos e textos
                    Canvas {
                        id: base
                        anchors.fill: parent
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            for (const s of root.strokes) if (s.tool !== "blur") root.paintStroke(ctx, s, false)
                        }
                        Connections { target: root; function onStrokesChanged() { base.requestPaint() } }
                    }
                    Canvas {
                        id: live
                        anchors.fill: parent
                        property var cur: null
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            if (cur) root.paintStroke(ctx, cur, true)
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: root.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                        onPressed: m => {
                            if (root.tool === "text") {
                                root.commitText()
                                root.textAt = { x: m.x, y: m.y }
                                textField.forceActiveFocus()
                                return
                            }
                            live.cur = { tool: root.tool, color: root.color.toString(), width: root.lineW, pts: [m.x, m.y] }
                        }
                        onPositionChanged: m => {
                            if (!live.cur) return
                            if (root.tool === "pen") live.cur.pts.push(m.x, m.y)
                            else live.cur.pts = [live.cur.pts[0], live.cur.pts[1], m.x, m.y]
                            live.requestPaint()
                        }
                        onReleased: {
                            if (live.cur && live.cur.pts.length >= 4) root.strokes = root.strokes.concat([live.cur])
                            live.cur = null
                            live.requestPaint()
                        }
                    }
                    // Campo do texto, no lugar clicado
                    TextInput {
                        id: textField
                        visible: root.textAt !== null
                        x: root.textAt?.x ?? 0
                        y: root.textAt?.y ?? 0
                        color: root.color
                        font.family: ShellState.uiFont; font.pixelSize: root.textSize; font.bold: true
                        cursorVisible: visible
                        onAccepted: root.commitText()
                        Keys.onEscapePressed: { text = ""; root.textAt = null }
                    }
                }
            }
        }
    }

    component Sep: Rectangle { width: 1; height: 24; color: ShellState.s4; anchors.verticalCenter: parent.verticalCenter }
    component ToolBtn: Rectangle {
        id: tb
        property string glyph
        property bool selected: false
        signal clicked()
        anchors.verticalCenter: parent.verticalCenter
        width: 34; height: 34; radius: 17
        opacity: enabled ? 1 : 0.35
        color: selected ? ShellState.accent : tbArea.containsMouse ? ShellState.s4 : "transparent"
        Text { anchors.centerIn: parent; text: tb.glyph; color: tb.selected ? ShellState.onAccent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
        MouseArea { id: tbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tb.clicked() }
    }
    component TextBtn: Rectangle {
        id: xb
        property string text
        property bool primary: false
        signal clicked()
        anchors.verticalCenter: parent.verticalCenter
        width: xbText.implicitWidth + 26; height: 34; radius: 17
        color: primary ? (xbArea.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent)
                       : (xbArea.containsMouse ? ShellState.s4 : ShellState.s2)
        Text { id: xbText; anchors.centerIn: parent; text: xb.text; color: xb.primary ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
        MouseArea { id: xbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: xb.clicked() }
    }
}
