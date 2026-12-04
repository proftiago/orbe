// Marcação (como a do Finder/Pré-Visualização): desenhar por cima de uma imagem
// com caneta, marca-texto, retângulo, círculo, seta e texto; cores e espessura;
// desfazer; recortar. "Salvar" grava na própria imagem (a original vai para a
// Lixeira); "Salvar cópia" cria "nome marcado.png".
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

Item {
    id: mk
    property var fm
    readonly property var e: fm.markupEntry
    visible: e !== null
    z: 88

    property string tool: "pen"              // pen | marker | rect | ellipse | arrow | text | crop
    property color ink: "#ff3b30"
    property real width_: 4
    property var shapes: []                  // { tool, color, w, pts:[{x,y}], x1,y1,x2,y2, text }
    property var live: null
    property rect crop: Qt.rect(0, 0, 0, 0)
    property bool saving: false

    onEChanged: { shapes = []; live = null; crop = Qt.rect(0, 0, 0, 0); tool = "pen" }
    onShapesChanged: canvas.requestPaint()
    function close() { fm.markupEntry = null; fm.focusMain() }

    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.55 }
    MouseArea { anchors.fill: parent }

    Rectangle {
        id: card
        anchors.fill: parent; anchors.margins: 24
        radius: 18
        color: Finder.light ? Qt.rgba(0.96, 0.96, 0.97, 0.98) : Qt.rgba(0.13, 0.13, 0.14, 0.98)
        border.width: 1; border.color: Finder.sep
        Keys.onEscapePressed: mk.close()

        // ---- Barra de ferramentas ----
        RowLayout {
            id: bar
            x: 14; y: 10; width: parent.width - 28; height: 36
            spacing: 6
            Rectangle { width: 13; height: 13; radius: 6.5; color: Finder.tlRed
                MouseArea { anchors.fill: parent; anchors.margins: -3; onClicked: mk.close() } }
            Text { Layout.leftMargin: 8; text: I18n.t("Marcação — ") + (mk.e?.name ?? ""); color: Finder.fg; font.family: mk.fm.font; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideMiddle; Layout.maximumWidth: 260 }
            Item { Layout.fillWidth: true }
            Repeater {
                model: [["pen", "󰏪", I18n.t("Caneta")], ["marker", "󰸱", I18n.t("Marca-texto")], ["rect", "󰹞", I18n.t("Retângulo")],
                        ["ellipse", "󰺡", I18n.t("Círculo")], ["arrow", "󰁜", I18n.t("Seta")], ["text", "󰊄", I18n.t("Texto")], ["crop", "󰆞", I18n.t("Recortar")]]
                Rectangle {
                    required property var modelData
                    width: 34; height: 30; radius: 8
                    color: mk.tool === modelData[0] ? Qt.alpha(Finder.accent, 0.25) : tA.containsMouse ? Finder.s2 : "transparent"
                    Text { anchors.centerIn: parent; text: parent.modelData[1]; color: mk.tool === parent.modelData[0] ? Finder.accent : Finder.fg; font.family: mk.fm.iconFont; font.pixelSize: 17 }
                    MouseArea { id: tA; anchors.fill: parent; hoverEnabled: true; onClicked: mk.tool = parent.modelData[0] }
                }
            }
            Rectangle { width: 1; height: 22; color: Finder.sep }
            Repeater {
                model: ["#ff3b30", "#ff9500", "#ffcc00", "#34c759", "#007aff", "#af52de", "#000000", "#ffffff"]
                Rectangle {
                    required property string modelData
                    width: 20; height: 20; radius: 10; color: modelData
                    border.width: Qt.colorEqual(mk.ink, modelData) ? 3 : 1; border.color: Qt.colorEqual(mk.ink, modelData) ? Finder.accent : Finder.sep
                    MouseArea { anchors.fill: parent; onClicked: mk.ink = parent.modelData }
                }
            }
            Rectangle { width: 1; height: 22; color: Finder.sep }
            Repeater {
                model: [2, 4, 8]
                Rectangle {
                    required property int modelData
                    width: 28; height: 28; radius: 8
                    color: mk.width_ === modelData ? Finder.s3 : "transparent"
                    Rectangle { anchors.centerIn: parent; width: 16; height: parent.modelData; radius: height / 2; color: Finder.fg }
                    MouseArea { anchors.fill: parent; onClicked: mk.width_ = parent.modelData }
                }
            }
            Rectangle {
                width: 34; height: 30; radius: 8
                color: uA.containsMouse ? Finder.s2 : "transparent"; opacity: mk.shapes.length ? 1 : 0.4
                Text { anchors.centerIn: parent; text: "󰕌"; color: Finder.fg; font.family: mk.fm.iconFont; font.pixelSize: 17 }
                MouseArea { id: uA; anchors.fill: parent; hoverEnabled: true; onClicked: { mk.shapes = mk.shapes.slice(0, -1); canvas.requestPaint() } }
            }
            Rectangle { width: 1; height: 22; color: Finder.sep }
            Rectangle {
                width: scT.implicitWidth + 22; height: 30; radius: 8
                color: scA.containsMouse ? Finder.s3 : Finder.s2
                Text { id: scT; anchors.centerIn: parent; text: I18n.t("Salvar cópia"); color: Finder.fg; font.family: mk.fm.font; font.pixelSize: 12 }
                MouseArea { id: scA; anchors.fill: parent; hoverEnabled: true; onClicked: mk.save(true) }
            }
            Rectangle {
                width: svT.implicitWidth + 24; height: 30; radius: 8
                color: svA.containsMouse ? Qt.darker(Finder.accent, 1.1) : Finder.accent
                Text { id: svT; anchors.centerIn: parent; text: mk.saving ? I18n.t("Salvando…") : I18n.t("Salvar"); color: Finder.accentText; font.family: mk.fm.font; font.pixelSize: 12; font.bold: true }
                MouseArea { id: svA; anchors.fill: parent; hoverEnabled: true; onClicked: mk.save(false) }
            }
        }

        // ---- Área de desenho: a imagem no tamanho real, encolhida para caber ----
        Item {
            id: viewport
            anchors.fill: parent; anchors.topMargin: 56; anchors.margins: 16
            clip: true
            Item {
                id: paper
                readonly property real natW: src.sourceSize.width || 1
                readonly property real natH: src.sourceSize.height || 1
                // até 4096 px no lado maior (salvar em tamanho real)
                readonly property real cap: Math.min(1, 4096 / Math.max(natW, natH))
                width: natW * cap; height: natH * cap
                readonly property real fit: Math.min(viewport.width / width, viewport.height / height, 1)
                scale: fit
                transformOrigin: Item.TopLeft
                x: (viewport.width - width * fit) / 2; y: (viewport.height - height * fit) / 2

                Image {
                    id: src
                    anchors.fill: parent
                    source: mk.e ? "file://" + mk.e.path : ""
                    autoTransform: true
                    cache: false
                    asynchronous: false
                    smooth: true
                }
                Canvas {
                    id: canvas
                    anchors.fill: parent
                    renderTarget: Canvas.Image
                    onPaint: {
                        const c = getContext("2d")
                        c.reset()
                        const k = 1 / paper.fit          // traço com a mesma espessura na tela
                        for (const s of mk.shapes.concat(mk.live ? [mk.live] : [])) mk.draw(c, s, k)
                    }
                }
                // Recorte: área escura fora da seleção
                Item {
                    anchors.fill: parent
                    visible: mk.crop.width > 4 && mk.crop.height > 4
                    Rectangle { x: 0; y: 0; width: parent.width; height: mk.crop.y; color: "#99000000" }
                    Rectangle { x: 0; y: mk.crop.y + mk.crop.height; width: parent.width; height: parent.height - y; color: "#99000000" }
                    Rectangle { x: 0; y: mk.crop.y; width: mk.crop.x; height: mk.crop.height; color: "#99000000" }
                    Rectangle { x: mk.crop.x + mk.crop.width; y: mk.crop.y; width: parent.width - x; height: mk.crop.height; color: "#99000000" }
                    Rectangle { x: mk.crop.x; y: mk.crop.y; width: mk.crop.width; height: mk.crop.height; color: "transparent"; border.width: 2 / paper.fit; border.color: "white" }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: mk.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                    onPressed: m => {
                        if (mk.tool === "text") { textEntry.at = Qt.point(m.x, m.y); textEntry.visible = true; textEntry.input.text = ""; textEntry.input.forceActiveFocus(); return }
                        if (mk.tool === "crop") { mk.crop = Qt.rect(m.x, m.y, 0, 0); return }
                        mk.live = { tool: mk.tool, color: mk.ink.toString(), w: mk.width_, pts: [{ x: m.x, y: m.y }], x1: m.x, y1: m.y, x2: m.x, y2: m.y }
                    }
                    onPositionChanged: m => {
                        if (mk.tool === "crop") { mk.crop = Qt.rect(Math.min(mk.crop.x, m.x), Math.min(mk.crop.y, m.y), Math.abs(m.x - mk.crop.x), Math.abs(m.y - mk.crop.y)); return }
                        if (!mk.live) return
                        const l = Object.assign({}, mk.live)
                        if (l.tool === "pen" || l.tool === "marker") l.pts = l.pts.concat([{ x: m.x, y: m.y }])
                        l.x2 = m.x; l.y2 = m.y
                        mk.live = l
                        canvas.requestPaint()
                    }
                    onReleased: {
                        if (mk.live) { mk.shapes = mk.shapes.concat([mk.live]); mk.live = null; canvas.requestPaint() }
                    }
                }
                // Campo de texto (ferramenta Texto)
                Rectangle {
                    id: textEntry
                    property point at
                    property alias input: ti
                    visible: false
                    x: at.x; y: at.y - height / 2
                    width: Math.max(200, ti.contentWidth + 20) / paper.fit; height: 36 / paper.fit
                    color: "#ccffffff"; radius: 6 / paper.fit
                    border.width: 2 / paper.fit; border.color: Finder.accent
                    TextInput {
                        id: ti
                        anchors.fill: parent; anchors.margins: 6 / paper.fit
                        verticalAlignment: TextInput.AlignVCenter
                        font.pixelSize: 20 / paper.fit * (mk.width_ / 4 + 0.5); color: mk.ink
                        onAccepted: {
                            if (text.trim()) { mk.shapes = mk.shapes.concat([{ tool: "text", color: mk.ink.toString(), w: mk.width_, x1: textEntry.at.x, y1: textEntry.at.y, text: text, size: font.pixelSize }]); canvas.requestPaint() }
                            textEntry.visible = false
                        }
                        Keys.onEscapePressed: textEntry.visible = false
                    }
                }
            }
        }
    }

    function draw(c, s, k) {
        c.strokeStyle = s.color; c.fillStyle = s.color
        c.lineWidth = s.w * k * (s.tool === "marker" ? 4 : 1)
        c.lineCap = "round"; c.lineJoin = "round"
        c.globalAlpha = s.tool === "marker" ? 0.35 : 1
        if (s.tool === "pen" || s.tool === "marker") {
            c.beginPath(); c.moveTo(s.pts[0].x, s.pts[0].y)
            for (let i = 1; i < s.pts.length; i++) c.lineTo(s.pts[i].x, s.pts[i].y)
            c.stroke()
        } else if (s.tool === "rect") {
            c.strokeRect(Math.min(s.x1, s.x2), Math.min(s.y1, s.y2), Math.abs(s.x2 - s.x1), Math.abs(s.y2 - s.y1))
        } else if (s.tool === "ellipse") {
            c.beginPath(); c.ellipse(Math.min(s.x1, s.x2), Math.min(s.y1, s.y2), Math.abs(s.x2 - s.x1), Math.abs(s.y2 - s.y1)); c.stroke()
        } else if (s.tool === "arrow") {
            const a = Math.atan2(s.y2 - s.y1, s.x2 - s.x1), h = Math.max(14, s.w * 4) * k
            c.beginPath(); c.moveTo(s.x1, s.y1); c.lineTo(s.x2, s.y2); c.stroke()
            c.beginPath(); c.moveTo(s.x2, s.y2)
            c.lineTo(s.x2 - h * Math.cos(a - 0.45), s.y2 - h * Math.sin(a - 0.45))
            c.lineTo(s.x2 - h * Math.cos(a + 0.45), s.y2 - h * Math.sin(a + 0.45))
            c.closePath(); c.fill()
        } else if (s.tool === "text") {
            c.font = "bold " + Math.round(s.size) + "px sans-serif"
            c.textBaseline = "middle"
            c.fillText(s.text, s.x1, s.y1)
        }
        c.globalAlpha = 1
    }

    function save(copy) {
        if (!e || saving) return
        saving = true
        const p = e.path
        const tmp = p.replace(/\/[^\/]*$/, "") + "/.orbe-marcacao-" + Date.now() + ".png"
        const cr = crop.width > 4 && crop.height > 4 ? crop : Qt.rect(0, 0, paper.width, paper.height)
        paper.grabToImage(r => {
            r.saveToFile(tmp)
            const geom = Math.round(cr.width) + "x" + Math.round(cr.height) + "+" + Math.round(cr.x) + "+" + Math.round(cr.y)
            mk.fm.request("markup_save", { tmp: tmp, path: p, geom: geom, copy: copy }, out => {
                mk.saving = false; mk.fm.pendingSelect = out; mk.fm.reload(); mk.fm.showToast(I18n.t("Marcação salva")); mk.close()
            }, err => { mk.saving = false; mk.fm.showToast(err) })
        }, Qt.size(paper.width, paper.height))
    }
}
