// Caneta na tela (SUPER + D): desenhar por cima de qualquer coisa na aula.
// - desenhando: caneta, marca-texto ou seta, em 5 cores (barra embaixo)
// - SUPER + D de novo (ou "Fixar"): o desenho fica na tela e os cliques
//   voltam para os apps; SUPER + D volta a desenhar
// - Ctrl+Z desfaz, C apaga tudo, Esc apaga e fecha
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../services"

Scope {
    id: root

    property bool shown: false
    property bool drawing: false
    property var screenAt: null
    property var strokes: []             // [{ tool, color, width, pts: [x, y, …] }]
    property string tool: "pen"          // pen | marker | arrow
    property color color: palette[0]
    readonly property var palette: ["#ff453a", "#ffd60a", "#30d158", "#0a84ff", "#ffffff"]

    IpcHandler {
        target: "annotate"
        function toggle(): void {
            if (!root.shown) root.open()
            else root.drawing = !root.drawing
        }
        function close(): void { root.close() }
    }
    function open() {
        screenAt = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        shown = true
        drawing = true
    }
    function close() { shown = false; drawing = false; strokes = [] }
    function undo() { strokes = strokes.slice(0, -1) }
    function clear() { strokes = [] }

    function widthOf(t) { return t === "marker" ? 22 : t === "arrow" ? 5 : 4 }

    // Desenha um traço no contexto do Canvas
    function paintStroke(ctx, s) {
        const p = s.pts
        if (p.length < 2) return
        ctx.lineCap = "round"; ctx.lineJoin = "round"
        ctx.lineWidth = s.width
        ctx.strokeStyle = s.color
        ctx.fillStyle = s.color
        ctx.globalAlpha = s.tool === "marker" ? 0.35 : 1
        if (s.tool === "arrow") {
            const x1 = p[0], y1 = p[1], x2 = p[p.length - 2], y2 = p[p.length - 1]
            const a = Math.atan2(y2 - y1, x2 - x1), head = 18
            ctx.beginPath(); ctx.moveTo(x1, y1); ctx.lineTo(x2 - Math.cos(a) * head * 0.6, y2 - Math.sin(a) * head * 0.6); ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(x2, y2)
            ctx.lineTo(x2 - head * Math.cos(a - 0.45), y2 - head * Math.sin(a - 0.45))
            ctx.lineTo(x2 - head * Math.cos(a + 0.45), y2 - head * Math.sin(a + 0.45))
            ctx.closePath(); ctx.fill()
        } else {
            ctx.beginPath()
            ctx.moveTo(p[0], p[1])
            // Curvas suaves entre os pontos (o traço não fica serrilhado)
            for (let i = 2; i < p.length - 2; i += 2)
                ctx.quadraticCurveTo(p[i], p[i + 1], (p[i] + p[i + 2]) / 2, (p[i + 1] + p[i + 3]) / 2)
            ctx.lineTo(p[p.length - 2], p[p.length - 1])
            ctx.stroke()
        }
        ctx.globalAlpha = 1
    }

    PanelWindow {
        id: win
        visible: root.shown
        screen: root.screenAt
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "orbe-annotate"
        WlrLayershell.keyboardFocus: root.drawing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"
        // Fixado: os cliques atravessam para os apps
        mask: root.drawing ? null : passThrough
        Region { id: passThrough }

        // Traços prontos
        Canvas {
            id: done
            anchors.fill: parent
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                for (const s of root.strokes) root.paintStroke(ctx, s)
            }
            Connections { target: root; function onStrokesChanged() { done.requestPaint() } }
        }
        // Traço sendo feito
        Canvas {
            id: live
            anchors.fill: parent
            property var cur: null
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                if (cur) root.paintStroke(ctx, cur)
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.drawing
            cursorShape: Qt.CrossCursor
            onPressed: m => {
                live.cur = { tool: root.tool, color: root.color.toString(), width: root.widthOf(root.tool), pts: [m.x, m.y] }
            }
            onPositionChanged: m => {
                if (!live.cur) return
                if (root.tool === "arrow") live.cur.pts = [live.cur.pts[0], live.cur.pts[1], m.x, m.y]
                else live.cur.pts.push(m.x, m.y)
                live.requestPaint()
            }
            onReleased: {
                if (live.cur && live.cur.pts.length >= 4) root.strokes = root.strokes.concat([live.cur])
                live.cur = null
                live.requestPaint()
            }
        }

        Item {
            anchors.fill: parent
            focus: root.drawing
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Escape) root.close()
                else if (e.key === Qt.Key_Z && (e.modifiers & Qt.ControlModifier)) root.undo()
                else if (e.key === Qt.Key_C) root.clear()
                else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_5) root.color = root.palette[e.key - Qt.Key_1]
                else return
                e.accepted = true
            }
        }

        // ---- Barra de ferramentas ----
        Rectangle {
            id: bar
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 24
            width: tools.implicitWidth + 20; height: 48; radius: 24
            color: ShellState.panel
            opacity: root.drawing ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            // Clique na barra não desenha
            MouseArea { anchors.fill: parent }

            Row {
                id: tools
                anchors.centerIn: parent
                spacing: 6
                Repeater {
                    model: [{ id: "pen", glyph: "󰏪" }, { id: "marker", glyph: "󰸱" }, { id: "arrow", glyph: "󰁜" }]
                    ToolButton {
                        required property var modelData
                        glyph: modelData.glyph
                        selected: root.tool === modelData.id
                        onClicked: root.tool = modelData.id
                    }
                }
                Rectangle { width: 1; height: 24; color: ShellState.s4; anchors.verticalCenter: parent.verticalCenter }
                Repeater {
                    model: root.palette
                    Rectangle {
                        required property color modelData
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22; height: 22; radius: 11
                        color: modelData
                        border.width: Qt.colorEqual(root.color, modelData) ? 3 : 0
                        border.color: "#ffffff"
                        scale: Qt.colorEqual(root.color, modelData) ? 1.1 : 1
                        Behavior on scale { NumberAnimation { duration: 120 } }
                        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: root.color = parent.modelData }
                    }
                }
                Rectangle { width: 1; height: 24; color: ShellState.s4; anchors.verticalCenter: parent.verticalCenter }
                ToolButton { glyph: "󰕌"; enabled: root.strokes.length > 0; onClicked: root.undo() }
                ToolButton { glyph: "󰃢"; enabled: root.strokes.length > 0; onClicked: root.clear() }
                ToolButton { glyph: "󰐃"; onClicked: root.drawing = false }       // fixar e usar os apps
                ToolButton { glyph: "󰅖"; onClicked: root.close() }
            }
        }
    }

    component ToolButton: Rectangle {
        id: tb
        property string glyph
        property bool selected: false
        signal clicked()
        anchors.verticalCenter: parent.verticalCenter
        width: 34; height: 34; radius: 17
        opacity: enabled ? 1 : 0.35
        color: selected ? ShellState.accent : tbArea.containsMouse ? ShellState.s4 : "transparent"
        Text {
            anchors.centerIn: parent
            text: tb.glyph
            color: tb.selected ? ShellState.onAccent : ShellState.fg
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
        }
        MouseArea { id: tbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tb.clicked() }
    }
}
