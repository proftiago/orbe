// Grade do Launchpad (estilo macOS): páginas de ícones, arrastar para reorganizar,
// soltar um ícone em cima de outro cria uma pasta, pasta abre por cima com o nome
// editável e dá para arrastar um app para fora dela. A arrumação fica salva em
// launchpad-layout.json (ids dos .desktop e pastas { f, name, apps }).
import QtQuick
import Quickshell
import Quickshell.Io
import "../services"
import "../kit"

Item {
    id: g

    // ---------- entradas (vindas do Launcher) ----------
    property var apps: []            // [{ kind: "app", title, icon, entry }]
    property int cols: 7
    property int rows: 5
    property int cellW: 180
    property int cellH: 160
    property bool kbNav: false
    property string font: ShellState.uiFont
    signal launch(var app)
    signal closeRequested()
    signal kbNavOff()
    signal refocus()                  // devolve o teclado para a busca

    readonly property int perPage: cols * rows
    readonly property int pageW: cols * cellW
    readonly property int pageH: rows * cellH
    readonly property int iconSize: Math.min(96, cellH - 56)
    readonly property real iconY: Math.max(8, (cellH - iconSize - 30) / 2)
    implicitWidth: pageW
    implicitHeight: pageH + 36

    // ---------- arrumação salva ----------
    property var saved: []
    property bool loaded: false
    FileView {
        id: layoutFile
        path: Quickshell.statePath("launchpad-layout.json")
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { g.saved = JSON.parse(text()).layout || [] } catch (e) { g.saved = [] } g.loaded = true }
        onLoadFailed: { g.saved = []; g.loaded = true }
    }
    function save(l) { saved = l; layoutFile.setText(JSON.stringify({ layout: l }, null, 1)) }

    readonly property var byId: {
        const m = {}
        for (const a of apps) if (a.entry) m[a.entry.id] = a
        return m
    }
    // layout salvo + apps atuais: some o que foi desinstalado, apps novos entram no fim
    readonly property var layout: {
        const used = {}, out = []
        for (const x of saved) {
            if (typeof x === "string") {
                if (byId[x] && !used[x]) { used[x] = true; out.push(x) }
            } else if (x && x.apps) {
                const ins = x.apps.filter(id => byId[id] && !used[id])
                ins.forEach(id => used[id] = true)
                if (ins.length >= 2) out.push({ f: x.f, name: x.name, apps: ins })
                else if (ins.length === 1) out.push(ins[0])
            }
        }
        for (const a of apps) if (a.entry && !used[a.entry.id]) out.push(a.entry.id)
        return out
    }
    readonly property int pages: Math.max(1, Math.ceil(layout.length / perPage))
    function isFolder(x) { return typeof x !== "string" }
    function appOf(id) { return byId[id] ?? null }

    // nome automático da pasta pela categoria do primeiro app (como no Mac)
    function autoName(ids) {
        const names = { Game: "Jogos", Development: "Desenvolvimento", Office: "Escritório", Network: "Internet",
                        AudioVideo: "Mídia", Audio: "Música", Video: "Vídeo", Graphics: "Gráficos", System: "Sistema",
                        Utility: "Utilitários", Education: "Educação", Settings: "Ajustes", Science: "Ciência" }
        const count = {}
        for (const id of ids) for (const c of (appOf(id)?.entry?.categories ?? [])) if (names[c]) count[c] = (count[c] || 0) + 1
        let best = "", n = 0
        for (const c in count) if (count[c] > n) { best = c; n = count[c] }
        return I18n.t(best ? names[best] : "Pasta")
    }

    // ---------- página ----------
    property int page: 0
    onPagesChanged: if (page > pages - 1) page = pages - 1
    function goPage(p) { page = Math.max(0, Math.min(pages - 1, p)) }

    // ---------- teclado ----------
    property int sel: 0
    onSelChanged: if (sel >= 0) goPage(Math.floor(sel / perPage))
    function moveSel(dx, dy) {
        if (openFolder >= 0) { const n = folderApps.length; folderSel = Math.max(0, Math.min(n - 1, folderSel + dx + dy * folderCols)); return }
        sel = Math.max(0, Math.min(layout.length - 1, sel + dx + dy * cols))
    }
    function openSel() {
        if (openFolder >= 0) { const a = appOf(folderApps[folderSel]); if (a) launch(a); return }
        activateAt(sel)
    }
    function activateAt(i) {
        const x = layout[i]
        if (x === undefined) return
        if (isFolder(x)) { openFolder = i; folderSel = 0 }
        else { const a = appOf(x); if (a) launch(a) }
    }
    function reset() { openFolder = -1; dragIdx = -1; page = 0; sel = 0 }

    // ---------- arrastar ----------
    property int dragIdx: -1          // índice no layout de quem está sendo arrastado
    property int dropTo: -1           // célula onde ele vai entrar
    property int pendingTo: -1
    property int mergeCand: -1        // ícone embaixo do arrastado (vai virar pasta?)
    property int mergeTarget: -1      // segurou o bastante: soltar aqui cria/entra na pasta
    property point dragPt: Qt.point(0, 0)     // ponteiro, em coordenadas da faixa de páginas
    property point grab: Qt.point(0, 0)       // onde o ícone foi pego
    property int edgeDir: 0
    readonly property bool dragging: dragIdx >= 0

    function displayIndex(i) {
        if (dragIdx < 0) return i
        const f = dragIdx, t = dropTo
        if (i === f) return t
        if (f < t && i > f && i <= t) return i - 1
        if (f > t && i >= t && i < f) return i + 1
        return i
    }
    function entryAtCell(c) {
        const f = dragIdx, t = dropTo
        if (c === t) return f
        if (f < t && c >= f && c < t) return c + 1
        if (f > t && c > t && c <= f) return c - 1
        return c
    }
    function cellX(d) { return Math.floor(d / perPage) * pageW + (d % cols) * cellW }
    function cellY(d) { return Math.floor((d % perPage) / cols) * cellH }

    function startDrag(i, pt, off) {
        dragIdx = i; dropTo = i; pendingTo = i; mergeCand = -1; mergeTarget = -1
        grab = off; dragPt = pt
        kbNavOff()
    }
    function dragMove(pt, inView) {
        dragPt = pt
        // perto da borda: passa de página
        const d = inView.x < 40 ? -1 : inView.x > width - 40 ? 1 : 0
        if (d !== edgeDir) { edgeDir = d; if (d !== 0) edgeTimer.restart(); else edgeTimer.stop() }
        const col = Math.max(0, Math.min(cols - 1, Math.floor((pt.x - page * pageW) / cellW)))
        const row = Math.max(0, Math.min(rows - 1, Math.floor(pt.y / cellH)))
        const cell = Math.min(layout.length - 1, page * perPage + row * cols + col)
        const cx = page * pageW + col * cellW + cellW / 2, cy = row * cellH + iconY + iconSize / 2
        const inCenter = Math.abs(pt.x - cx) < iconSize * 0.42 && Math.abs(pt.y - cy) < iconSize * 0.42
        const e = entryAtCell(cell)
        if (inCenter && e !== dragIdx && e >= 0 && !isFolder(layout[dragIdx])) {
            if (mergeCand !== e) { mergeCand = e; mergeTarget = -1; mergeTimer.restart() }
            reorderTimer.stop()
        } else {
            mergeCand = -1; mergeTarget = -1; mergeTimer.stop()
            if (cell !== dropTo && cell !== pendingTo) { pendingTo = cell; reorderTimer.restart() }
        }
    }
    Timer { id: mergeTimer; interval: 450; onTriggered: g.mergeTarget = g.mergeCand }
    Timer { id: reorderTimer; interval: 110; onTriggered: if (g.dragging) g.dropTo = g.pendingTo }
    Timer {
        id: edgeTimer; interval: 650; repeat: true
        onTriggered: if (g.dragging && g.edgeDir !== 0) {
            const before = g.page
            g.goPage(g.page + g.edgeDir)
            if (g.page !== before) g.dragPt = Qt.point(g.dragPt.x + g.edgeDir * g.pageW, g.dragPt.y)
        }
    }
    function drop() {
        edgeTimer.stop(); reorderTimer.stop(); mergeTimer.stop(); edgeDir = 0
        const l = layout.slice(), f = dragIdx
        if (mergeTarget >= 0 && mergeTarget !== f && !isFolder(l[f])) {
            const t = l[mergeTarget], moving = l[f]
            if (isFolder(t)) l[mergeTarget] = { f: t.f, name: t.name, apps: t.apps.concat([moving]) }
            else l[mergeTarget] = { f: "pasta-" + Date.now(), name: autoName([t, moving]), apps: [t, moving] }
            l.splice(f, 1)
        } else if (dropTo >= 0 && dropTo !== f) {
            const x = l.splice(f, 1)[0]
            l.splice(dropTo, 0, x)
        }
        dragIdx = -1; dropTo = -1; mergeCand = -1; mergeTarget = -1
        save(l)
    }

    // ---------- pasta aberta ----------
    property int openFolder: -1
    property int folderSel: 0
    readonly property bool folderOpen: openFolder >= 0
    readonly property var folderApps: openFolder >= 0 && isFolder(layout[openFolder]) ? layout[openFolder].apps : []
    readonly property int folderCols: folderApps.length <= 3 ? Math.max(1, folderApps.length) : folderApps.length <= 8 ? 4 : 5
    function closeFolder() { openFolder = -1; refocus() }
    function renameFolder(name) {
        const l = layout.slice(), x = l[openFolder]
        if (!x || !isFolder(x)) return
        l[openFolder] = { f: x.f, name: name.trim() || x.name, apps: x.apps }
        save(l)
    }
    function takeOut(id) {     // arrastou um app para fora da pasta: ele fica logo depois dela
        const l = layout.slice(), i = openFolder, x = l[i]
        if (!x || !isFolder(x)) return
        const rest = x.apps.filter(a => a !== id)
        l[i] = rest.length >= 2 ? { f: x.f, name: x.name, apps: rest } : rest[0]
        l.splice(i + 1, 0, id)
        openFolder = -1
        save(l)
        refocus()
    }

    // ================================================================ visual
    // fundo: clicar no vazio fecha; arrastar para o lado troca de página
    MouseArea {
        anchors.fill: parent
        property real x0: 0
        onPressed: m => x0 = m.x
        onReleased: m => {
            const dx = m.x - x0
            if (dx > 60) g.goPage(g.page - 1)
            else if (dx < -60) g.goPage(g.page + 1)
            else g.closeRequested()
        }
    }
    property real wheelAcc: 0
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => {
            if (g.folderOpen) return
            g.wheelAcc += (Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y) ? e.angleDelta.x : e.angleDelta.y)
            if (Math.abs(g.wheelAcc) >= 120) { g.goPage(g.page + (g.wheelAcc < 0 ? 1 : -1)); g.wheelAcc = 0 }
        }
    }

    Item {
        id: view
        width: g.pageW; height: g.pageH
        clip: true
        // pasta aberta: a grade some por trás (como no Mac)
        opacity: g.folderOpen ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Item {
            id: strip
            width: g.pages * g.pageW; height: g.pageH
            x: -g.page * g.pageW
            Behavior on x { NumberAnimation { duration: ShellState.reduceMotion ? 0 : 420; easing.type: Easing.OutCubic } }

            Repeater {
                model: g.layout
                Item {
                    id: cell
                    required property var modelData
                    required property int index
                    readonly property bool folder: g.isFolder(modelData)
                    readonly property var app: folder ? null : g.appOf(modelData)
                    readonly property bool held: g.dragIdx === index
                    readonly property bool mergeHere: g.mergeTarget === index
                    readonly property bool chosen: g.kbNav && g.sel === index && !g.folderOpen
                    width: g.cellW; height: g.cellH
                    z: held ? 100 : 0
                    x: held ? g.dragPt.x - g.grab.x : g.cellX(g.displayIndex(index))
                    y: held ? g.dragPt.y - g.grab.y : g.cellY(g.displayIndex(index))
                    Behavior on x { enabled: !cell.held && g.dragging; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on y { enabled: !cell.held && g.dragging; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                    Rectangle {      // seleção pelo teclado
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: g.iconY - 10
                        width: g.iconSize + 24; height: g.iconSize + 20
                        radius: 22
                        color: Qt.alpha("#ffffff", 0.16)
                        opacity: cell.chosen ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                    }
                    Item {
                        id: art
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: g.iconY
                        width: g.iconSize; height: g.iconSize
                        scale: cell.held ? 1.1 : cell.mergeHere ? 1.16 : 1
                        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        opacity: area.pressed && !cell.held ? 0.6 : 1
                        // vira "pasta" quando dá para soltar em cima
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -6
                            radius: 24
                            color: Qt.alpha("#ffffff", 0.28)
                            visible: cell.mergeHere && !cell.folder
                        }
                        Image {
                            anchors.fill: parent
                            visible: !cell.folder
                            source: cell.app ? ShellState.icon(cell.app.icon, "application-x-executable") : ""
                            sourceSize: Qt.size(192, 192)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true; smooth: true; mipmap: true
                        }
                        // pasta: quadrado de vidro com até 9 ícones pequenos
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 4
                            visible: cell.folder
                            radius: 22
                            color: Qt.alpha("#ffffff", cell.mergeHere ? 0.38 : 0.24)
                            border.width: 1; border.color: Qt.alpha("#ffffff", 0.25)
                            Grid {
                                anchors.centerIn: parent
                                columns: 3; spacing: 4
                                Repeater {
                                    model: cell.folder ? cell.modelData.apps.slice(0, 9) : []
                                    Image {
                                        required property var modelData
                                        width: (g.iconSize - 8 - 24) / 3; height: width
                                        source: ShellState.icon(g.appOf(modelData)?.icon ?? "", "application-x-executable")
                                        sourceSize: Qt.size(64, 64)
                                        asynchronous: true; smooth: true; mipmap: true
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        anchors.top: art.bottom; anchors.topMargin: 10
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 16
                        horizontalAlignment: Text.AlignHCenter
                        text: cell.folder ? cell.modelData.name : (cell.app?.title ?? "")
                        elide: Text.ElideRight; maximumLineCount: 1
                        color: "#ffffff"
                        opacity: cell.held ? 0 : 1
                        style: Text.Raised; styleColor: Qt.alpha("#000000", 0.45)
                        font.family: g.font; font.pixelSize: 13; font.weight: Font.Medium
                    }
                    MouseArea {
                        id: area
                        anchors.fill: art
                        anchors.margins: -12
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: cell.held ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                        property point p0
                        onPositionChanged: m => {
                            g.kbNavOff()
                            if (!pressed) return
                            const pt = mapToItem(strip, m.x, m.y)
                            if (!g.dragging) {
                                if (Math.hypot(pt.x - p0.x, pt.y - p0.y) > 8) {
                                    const o = mapToItem(cell, m.x, m.y)
                                    g.startDrag(cell.index, pt, Qt.point(o.x, o.y))
                                }
                            } else g.dragMove(pt, mapToItem(g, m.x, m.y))
                        }
                        onPressed: m => p0 = mapToItem(strip, m.x, m.y)
                        onReleased: { if (g.dragging) g.drop(); else g.activateAt(cell.index) }
                        onCanceled: if (g.dragging) g.drop()
                    }
                }
            }
        }
    }

    // bolinhas das páginas
    Row {
        visible: g.pages > 1
        opacity: g.folderOpen ? 0 : 1
        anchors.horizontalCenter: parent.horizontalCenter
        y: g.pageH + 16
        spacing: 10
        Repeater {
            model: g.pages
            Rectangle {
                required property int index
                width: 8; height: 8; radius: 4
                color: Qt.alpha("#ffffff", index === g.page ? 0.95 : 0.35)
                Behavior on color { ColorAnimation { duration: Kit.durBase } }
                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: g.goPage(parent.index) }
            }
        }
    }

    // ---------- pasta aberta (por cima de tudo) ----------
    Item {
        id: folderLayer
        anchors.fill: parent
        visible: opacity > 0
        opacity: g.folderOpen ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        z: 200
        MouseArea { anchors.fill: parent; onClicked: g.closeFolder() }      // fora da pasta: fecha só ela
        Rectangle {
            id: panel
            readonly property int fRows: Math.max(1, Math.ceil(g.folderApps.length / g.folderCols))
            width: g.folderCols * g.cellW + 56
            height: 74 + Math.min(3, fRows) * g.cellH + 24
            anchors.centerIn: parent
            radius: 34
            color: Qt.alpha("#ffffff", 0.20)
            border.width: 1; border.color: Qt.alpha("#ffffff", 0.22)
            scale: g.folderOpen ? 1 : 0.85
            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }       // clique dentro não fecha

            TextInput {
                id: fname
                anchors.horizontalCenter: parent.horizontalCenter
                y: 20
                width: parent.width - 80
                horizontalAlignment: TextInput.AlignHCenter
                text: g.folderOpen && g.isFolder(g.layout[g.openFolder]) ? g.layout[g.openFolder].name : ""
                color: "#ffffff"
                font.family: g.font; font.pixelSize: 24; font.weight: Font.DemiBold
                selectByMouse: true
                onEditingFinished: { g.renameFolder(text); g.refocus() }
                Keys.onEscapePressed: { text = g.layout[g.openFolder]?.name ?? text; g.refocus() }
            }
            Flickable {
                id: fflick
                x: 28; y: 74
                width: g.folderCols * g.cellW
                height: Math.min(3, panel.fRows) * g.cellH
                contentHeight: panel.fRows * g.cellH
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Grid {
                    columns: g.folderCols
                    Repeater {
                        model: g.folderApps
                        Item {
                            id: fc
                            required property var modelData
                            required property int index
                            readonly property var app: g.appOf(modelData)
                            property bool dragOut: false
                            width: g.cellW; height: g.cellH
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: g.iconY - 10
                                width: g.iconSize + 24; height: g.iconSize + 20
                                radius: 22
                                color: Qt.alpha("#ffffff", 0.16)
                                visible: g.kbNav && g.folderSel === fc.index
                            }
                            Image {
                                id: ficon
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: g.iconY
                                width: g.iconSize; height: width
                                source: ShellState.icon(fc.app?.icon ?? "", "application-x-executable")
                                sourceSize: Qt.size(192, 192)
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true; smooth: true; mipmap: true
                                opacity: fArea.pressed ? 0.6 : 1
                            }
                            Text {
                                anchors.top: ficon.bottom; anchors.topMargin: 10
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width - 16
                                horizontalAlignment: Text.AlignHCenter
                                text: fc.app?.title ?? ""
                                elide: Text.ElideRight; maximumLineCount: 1
                                color: "#ffffff"
                                style: Text.Raised; styleColor: Qt.alpha("#000000", 0.45)
                                font.family: g.font; font.pixelSize: 13; font.weight: Font.Medium
                            }
                            MouseArea {
                                id: fArea
                                anchors.fill: ficon
                                anchors.margins: -12
                                preventStealing: true
                                cursorShape: Qt.PointingHandCursor
                                property point p0
                                property bool moved: false
                                onPressed: m => { p0 = Qt.point(m.x, m.y); moved = false }
                                onPositionChanged: m => {
                                    if (!pressed) return
                                    if (Math.hypot(m.x - p0.x, m.y - p0.y) > 8) moved = true
                                    // saiu da pasta arrastando: o app volta para a grade
                                    const p = mapToItem(panel, m.x, m.y)
                                    if (moved && (p.x < 0 || p.y < 0 || p.x > panel.width || p.y > panel.height)) g.takeOut(fc.modelData)
                                }
                                onReleased: if (!moved && fc.app) g.launch(fc.app)
                            }
                        }
                    }
                }
            }
        }
    }
}
