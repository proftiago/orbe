// Orbe Fotos: galeria das suas imagens (Imagens, Downloads, Área de trabalho
// e, quando pedir, o Google Drive), por mês, com álbuns (as pastas) e
// favoritas. Clique abre a foto em tela cheia (← →, Esc); de lá: favoritar,
// editar (girar, espelhar, recortar, brilho, contraste, automático), usar como
// wallpaper, enviar ao celular, copiar, abrir a pasta, informações e lixeira.
// Edições salvam uma cópia "(editada)" ou substituem a original.
// Motor: hypr/scripts/orbe-photos (miniaturas em ~/.cache/orbe/thumbs).
//   qs ipc call photos toggle | open FOTO
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../services"
import "../kit"
import "../common"

Scope {
    id: root

    property bool shown: false
    property var photos: []
    property var albums: []
    property var drivePhotos: []
    property bool driveAvailable: false
    property bool driveLoading: false
    property string view: "all"            // all | favs | albums | album:Nome | drive
    property int current: -1               // índice em shownPhotos (visualizador)
    property var info: null
    property bool infoOn: false
    property int thumbsVersion: 0
    property string toast: ""
    readonly property string script: Paths.lib + "/orbe-photos"

    // Comandos (`qs ipc call photos …`): o IpcHandler fica no shell.qml, que carrega
    // este app só quando é aberto (common/AppSlot)
    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown; if (root.shown) root.load() }
        function open(file: string): void {
            root.shown = true
            root.load(() => { const i = root.shownPhotos.findIndex(p => p.path === file); if (i >= 0) root.current = i })
        }
        function view(v: string): void { root.shown = true; root.view = v; if (v === "drive") root.loadDrive() }
        function viewer(i: int): void { root.current = i }
        // Editar uma imagem de qualquer pasta (Orbe Visualizador › Editar)
        function editFile(path: string): void {
            root.fileItem = { path: path, thumb: path, name: path.replace(/^.*\//, ""), fav: false }
            root.view = "file"
            root.shown = true
            root.current = 0
            editor.start()
        }
        function editDemo(): void { editor.active = true; editor.rot = 90; editor.bright = 20; editor.crop = Qt.rect(0.1, 0.1, 0.8, 0.8) }
    }
    function say(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 2600; onTriggered: root.toast = "" }

    // ---------- Dados ----------
    Process {
        id: lister
        property var then: null
        command: [root.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const d = JSON.parse(text); root.photos = d.photos; root.albums = d.albums; root.driveAvailable = d.drive } catch (e) {}
                if (lister.then) { const t = lister.then; lister.then = null; t() }
                thumber.command = [root.script, "thumbs"]
                if (!thumber.running) thumber.running = true
            }
        }
    }
    function load(then) { if (then) lister.then = then; if (!lister.running) lister.running = true }
    // Miniaturas que faltam: geradas em segundo plano; as imagens recarregam no fim
    Process {
        id: thumber
        stdout: SplitParser { onRead: line => { const p = line.split(" "); if (p[0] === p[1]) root.thumbsVersion++ } }
    }
    Process {
        id: driver
        command: [root.script, "drive"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.driveLoading = false
                try { root.drivePhotos = JSON.parse(text).photos } catch (e) {}
                thumber.command = [root.script, "thumbs", "drive"]
                if (!thumber.running) thumber.running = true
            }
        }
    }
    function loadDrive() { if (!driver.running && !drivePhotos.length) { driveLoading = true; driver.running = true } }
    Process {
        id: runner
        property var then: null
        stdout: StdioCollector { onStreamFinished: { const t = runner.then; runner.then = null; if (t) t(text.trim()) } }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) root.say(I18n.t("Não deu: ") + text.trim().slice(-80)) }
    }
    function run(args, then) { runner.then = then ?? null; runner.command = [script].concat(args); runner.running = true }

    // view "file": uma imagem qualquer aberta pelo Orbe Visualizador para editar
    property var fileItem: null
    // Busca (Ctrl+F): nome do arquivo, álbum e data (ex.: "2026", "out", "praia")
    property string query: ""
    function matches(p) {
        const q = query.trim().toLowerCase()
        if (!q) return true
        const d = new Date((p.mtime ?? 0) * 1000)
        return ((p.name ?? "") + " " + (p.album ?? "") + " " + d.toLocaleDateString(I18n.locale, "d MMMM yyyy") + " " + d.toLocaleDateString(I18n.locale, "dd/MM/yyyy")).toLowerCase().includes(q)
    }
    readonly property var shownPhotos: query.trim() && view !== "file" ? (view === "drive" ? drivePhotos : photos).filter(p => matches(p))
        : view === "file" ? (fileItem ? [fileItem] : [])
        : view === "drive" ? drivePhotos
        : view === "favs" ? photos.filter(p => p.fav)
        : view.startsWith("album:") ? photos.filter(p => p.album === view.slice(6))
        : photos
    // Agrupadas por mês
    readonly property var months: {
        const out = [], idx = {}
        shownPhotos.forEach((p, i) => {
            const d = new Date(p.mtime * 1000)
            const k = d.getFullYear() + "-" + d.getMonth()
            if (!(k in idx)) { idx[k] = out.length; out.push({ label: d.toLocaleDateString(I18n.locale, "MMMM yyyy"), items: [] }) }
            out[idx[k]].items.push({ p: p, i: i })
        })
        return out
    }
    readonly property var cur: current >= 0 ? shownPhotos[current] ?? null : null
    onCurChanged: { info = null; if (cur && infoOn) loadInfo() }
    function loadInfo() { if (cur) run(["info", cur.path], r => { try { root.info = JSON.parse(r) } catch (e) {} }) }
    function src(p) { return "file://" + p.path }

    // ---------- Ações ----------
    function toggleFav(p) {
        run(["fav", p.path])
        photos = photos.map(x => x.path === p.path ? Object.assign({}, x, { fav: !x.fav }) : x)
        drivePhotos = drivePhotos.map(x => x.path === p.path ? Object.assign({}, x, { fav: !x.fav }) : x)
    }
    function trash(p) {
        Quickshell.execDetached(["gio", "trash", p.path])
        const i = current
        photos = photos.filter(x => x.path !== p.path)
        drivePhotos = drivePhotos.filter(x => x.path !== p.path)
        current = shownPhotos.length ? Math.min(i, shownPhotos.length - 1) : -1
        say(I18n.t("Na lixeira"))
    }
    function wallpaper(p) { Quickshell.execDetached([Paths.lib + "/set-wallpaper", p.path]); say(I18n.t("Wallpaper trocado")) }
    function toPhone(p) {
        if (!Devices.connected) { say(I18n.t("Celular não conectado (KDE Connect)")); return }
        Devices.share([p.path])
    }
    function copy(p) { Quickshell.execDetached(["sh", "-c", 'wl-copy < "$1"', "sh", p.path]); say(I18n.t("Copiada")) }

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Fotos")
        implicitWidth: 1150
        implicitHeight: 760
        color: ShellState.bg
        onVisibleChanged: if (!visible) { root.shown = false; root.current = -1 }
        readonly property bool narrow: width < 780
        readonly property real cell: { const c = Math.max(2, Math.round((gridArea.width) / 190)); return (gridArea.width - 4 * (c - 1)) / c }
        readonly property int cols: Math.max(2, Math.round(gridArea.width / 190))

        Shortcut { sequence: "Escape"; onActivated: editor.active ? editor.active = false : root.current >= 0 ? root.current = -1 : photoSearch.visible ? photoSearch.close() : root.shown = false }
        Shortcut { sequence: "Ctrl+F"; enabled: root.current < 0 && !editor.active; onActivated: photoSearch.open() }
        Shortcut { sequence: "Left"; enabled: root.current > 0 && !editor.active; onActivated: root.current-- }
        Shortcut { sequence: "Right"; enabled: root.current >= 0 && root.current < root.shownPhotos.length - 1 && !editor.active; onActivated: root.current++ }
        Shortcut { sequence: "Delete"; enabled: root.cur !== null && !editor.active; onActivated: root.trash(root.cur) }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ---- Lateral (estilo macOS) ----
            MacSidebar {
                visible: false   // versão B (2026-11-21): cabeçalho + pílulas + cartões no lugar da lateral
                Layout.preferredWidth: 224
                Nav { v: "all"; glyph: "󰉏"; label: I18n.t("Todas"); count: root.photos.length }
                Nav { v: "favs"; glyph: "󰋑"; label: I18n.t("Favoritas"); count: root.photos.filter(p => p.fav).length }
                Nav { v: "albums"; glyph: "󰉋"; label: I18n.t("Álbuns"); count: root.albums.length }
                Nav { visible: root.driveAvailable; v: "drive"; glyph: "󰊶"; label: "Google Drive"; count: root.drivePhotos.length }
                MacSection { visible: root.albums.length > 0; text: I18n.t("Álbuns") }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 1
                    model: root.albums
                    delegate: Nav { required property var modelData; width: ListView.view.width; v: "album:" + modelData.name; glyph: "󰉋"; label: modelData.name; count: modelData.count }
                }
            }

            // ---- Grade ----
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 16
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Image {
                        Layout.preferredWidth: 42; Layout.preferredHeight: 42
                        source: ShellState.icon("orbe-photos", "image-x-generic")
                        sourceSize: Qt.size(84, 84)
                    }
                    Text {
                        text: ({ all: I18n.t("Fotos"), favs: I18n.t("Favoritas"), albums: I18n.t("Álbuns"), drive: "Google Drive" })[root.view] ?? root.view.slice(6)
                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 28; font.bold: true
                    }
                    Text { visible: root.view !== "albums"; text: root.shownPhotos.length; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 15; leftPadding: 6 }
                    Item { Layout.fillWidth: true }
                    Text { visible: thumber.running; text: "󰔟 " + I18n.t("preparando miniaturas"); color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                    // Lupa: abre a busca (também Ctrl+F)
                    Rectangle {
                        visible: !photoSearch.visible && root.view !== "albums"
                        width: 34; height: 34; radius: 17
                        color: lpA.containsMouse ? ShellState.s3 : ShellState.s1
                        Text { anchors.centerIn: parent; text: "󰍉"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
                        MouseArea { id: lpA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: photoSearch.open() }
                    }
                }
                SearchBar {
                    id: photoSearch
                    hint: I18n.t("Buscar fotos (nome, álbum, mês ou ano)")
                    onTextChanged: { root.query = text; if (text.trim() && root.view === "albums") root.view = "all" }
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: ["all", "favs", "albums"].concat(root.driveAvailable ? ["drive"] : [])
                        Rectangle {
                            required property string modelData
                            readonly property bool sel: root.view === modelData
                            width: cT.implicitWidth + 30; height: 32; radius: 16
                            color: sel ? ShellState.fg : ShellState.s1
                            Text { id: cT; anchors.centerIn: parent; text: ({ all: I18n.t("Todas"), favs: I18n.t("Favoritas"), albums: I18n.t("Álbuns"), drive: "Drive" })[parent.modelData]; color: parent.sel ? ShellState.bg : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.weight: parent.sel ? Font.DemiBold : Font.Normal }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.view = parent.modelData; if (root.view === "drive") root.loadDrive() } }
                        }
                    }
                }

                // Cartões dos álbuns maiores (versão B)
                Row {
                    id: albumCards
                    visible: root.view === "all" && root.albums.length > 0 && root.query.trim() === ""
                    Layout.fillWidth: true
                    Layout.preferredHeight: 132
                    spacing: 12
                    readonly property var topAlbums: root.albums.slice().sort((a, b) => b.count - a.count).slice(0, 4)
                    Repeater {
                        model: albumCards.topAlbums
                        Rectangle {
                            required property var modelData
                            required property int index
                            width: (albumCards.width - albumCards.spacing * 3) / 4
                            height: 132; radius: 22; clip: true
                            color: ["#3ddc97", "#ffb547", "#5ab2ff", "#ff7a7a"][index % 4]
                            Image {
                                anchors.fill: parent
                                source: "file://" + parent.modelData.cover + "?" + root.thumbsVersion
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize: Qt.size(420, 260)
                                opacity: status === Image.Ready ? 1 : 0
                            }
                            Rectangle {
                                anchors.fill: parent
                                gradient: Gradient {
                                    GradientStop { position: 0.35; color: "transparent" }
                                    GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.72) }
                                }
                            }
                            Column {
                                x: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 12
                                width: parent.width - 32
                                Text { width: parent.width; elide: Text.ElideRight; text: parent.parent.modelData.name; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 16; font.bold: true }
                                Text { text: parent.parent.modelData.count + " " + I18n.t("fotos"); color: Qt.rgba(1, 1, 1, 0.8); font.family: ShellState.uiFont; font.pixelSize: 12 }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.view = "album:" + parent.modelData.name }
                        }
                    }
                }

                Item {
                    id: gridArea
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // Fotos por mês
                    ListView {
                        anchors.fill: parent
                        visible: root.view !== "albums"
                        clip: true
                        spacing: 18
                        model: root.months
                        boundsBehavior: Flickable.StopAtBounds
                        cacheBuffer: 1200
                        delegate: Column {
                            required property var modelData
                            width: ListView.view.width
                            spacing: 8
                            Text { text: modelData.label.charAt(0).toUpperCase() + modelData.label.slice(1); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true }
                            Grid {
                                columns: win.cols
                                spacing: 4
                                Repeater {
                                    model: modelData.items
                                    Thumb { required property var modelData; p: modelData.p; idx: modelData.i; size: win.cell }
                                }
                            }
                        }
                        Column {
                            anchors.centerIn: parent
                            visible: root.shownPhotos.length === 0
                            spacing: 8
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.driveLoading ? "󰔟" : "󰉏"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 44 }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.driveLoading ? I18n.t("Procurando fotos no Drive…") : root.view === "favs" ? I18n.t("Nenhuma favorita ainda (♡ na foto)") : I18n.t("Nenhuma foto aqui")
                                color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 14
                            }
                        }
                    }
                    // Álbuns
                    GridView {
                        anchors.fill: parent
                        visible: root.view === "albums"
                        clip: true
                        cellWidth: width / Math.max(2, Math.round(width / 230))
                        cellHeight: cellWidth + 46
                        model: root.albums
                        delegate: Item {
                            required property var modelData
                            width: GridView.view.cellWidth; height: GridView.view.cellHeight
                            Rectangle {
                                id: cover
                                x: 4; y: 4
                                width: parent.width - 8; height: width
                                radius: ShellState.rLg; color: ShellState.s1; clip: true
                                Image {
                                    anchors.fill: parent
                                    source: "file://" + parent.parent.modelData.cover + "?" + root.thumbsVersion
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    onStatusChanged: if (status === Image.Error) source = "file://" + parent.parent.modelData.coverPath
                                    sourceSize: Qt.size(420, 420)
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.view = "album:" + parent.parent.modelData.name }
                            }
                            Text { x: 8; anchors.top: cover.bottom; anchors.topMargin: 6; width: parent.width - 16; elide: Text.ElideRight; text: parent.modelData.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true }
                            Text { x: 8; anchors.top: cover.bottom; anchors.topMargin: 24; text: parent.modelData.count + " " + I18n.t("fotos"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                        }
                    }
                }
            }
        }

        // ================= Visualizador =================
        Rectangle {
            id: viewer
            anchors.fill: parent
            visible: root.cur !== null
            color: ShellState.bg
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: w => w.accepted = true }

            // Barra de cima
            RowLayout {
                id: vbar
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 12
                spacing: 4
                IconBtn { glyph: "󰁍"; onClicked: { editor.active = false; root.current = -1 } }
                Text {
                    Layout.fillWidth: true
                    leftPadding: 6
                    elide: Text.ElideMiddle
                    text: root.cur ? root.cur.name + "   ·   " + (root.current + 1) + " / " + root.shownPhotos.length : ""
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                }
                Repeater {
                    model: editor.active ? [] : [
                        { g: root.cur?.fav ? "󰋑" : "󰋕", act: () => root.toggleFav(root.cur), on: root.cur?.fav ?? false },
                        { g: "󰏫", act: () => editor.start() },
                        { g: "󰸉", act: () => root.wallpaper(root.cur) },
                        { g: "󰄜", act: () => root.toPhone(root.cur) },
                        { g: "󰆏", act: () => root.copy(root.cur) },
                        { g: "󰉋", act: () => Quickshell.execDetached(["qs", "ipc", "call", "files", "open", root.cur.path.replace(/\/[^\/]*$/, "")]) },
                        { g: "󰋼", act: () => { root.infoOn = !root.infoOn; if (root.infoOn) root.loadInfo() }, on: root.infoOn },
                        { g: "󰩹", act: () => root.trash(root.cur) }
                    ]
                    IconBtn { required property var modelData; glyph: modelData.g; active: modelData.on ?? false; onClicked: modelData.act() }
                }
            }

            RowLayout {
                anchors.top: vbar.bottom; anchors.topMargin: 6
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: editBar.visible ? editBar.top : parent.bottom
                anchors.bottomMargin: 12
                spacing: 0

                // Foto (ou a edição)
                Item {
                    id: stage
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    readonly property bool turned: editor.active && (editor.rot % 180 !== 0)
                    readonly property real ar: big.implicitWidth > 0 ? (turned ? big.implicitHeight / big.implicitWidth : big.implicitWidth / big.implicitHeight) : 1.5
                    // Área que a foto ocupa (já girada)
                    Item {
                        id: frame
                        anchors.centerIn: parent
                        width: Math.min(parent.width - 40, (parent.height - 20) * stage.ar)
                        height: width / stage.ar
                        Image {
                            id: big
                            anchors.centerIn: parent
                            width: stage.turned ? frame.height : frame.width
                            height: stage.turned ? frame.width : frame.height
                            source: root.cur ? root.src(root.cur) : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            autoTransform: true
                            sourceSize.width: 2400
                            rotation: editor.active ? editor.rot : 0
                            transform: Scale { origin.x: big.width / 2; origin.y: big.height / 2; xScale: editor.active && editor.flop ? -1 : 1; yScale: editor.active && editor.flip ? -1 : 1 }
                            layer.enabled: editor.active
                            layer.effect: MultiEffect { brightness: editor.bright / 100; contrast: editor.contrast / 100; saturation: editor.auto ? 0.12 : 0 }
                        }
                        // Recorte
                        Rectangle {
                            visible: editor.active && editor.cropping
                            x: editor.crop.x * frame.width; y: editor.crop.y * frame.height
                            width: editor.crop.width * frame.width; height: editor.crop.height * frame.height
                            color: "transparent"
                            border.width: 2; border.color: "#ffffff"
                            // Escurece fora do recorte
                            Rectangle { x: -parent.x; y: -parent.y; width: frame.width; height: parent.y; color: "#99000000" }
                            Rectangle { x: -parent.x; y: parent.height; width: frame.width; height: frame.height - parent.y - parent.height; color: "#99000000" }
                            Rectangle { x: -parent.x; width: parent.x; height: parent.height; color: "#99000000" }
                            Rectangle { x: parent.width; width: frame.width - parent.x - parent.width; height: parent.height; color: "#99000000" }
                            // Mover
                            MouseArea {
                                anchors.fill: parent; anchors.margins: 14
                                cursorShape: Qt.SizeAllCursor
                                property point start
                                property rect r0
                                onPressed: m => { start = mapToItem(frame, m.x, m.y); r0 = editor.crop }
                                onPositionChanged: m => {
                                    const p = mapToItem(frame, m.x, m.y)
                                    const dx = (p.x - start.x) / frame.width, dy = (p.y - start.y) / frame.height
                                    editor.crop = Qt.rect(Math.max(0, Math.min(1 - r0.width, r0.x + dx)), Math.max(0, Math.min(1 - r0.height, r0.y + dy)), r0.width, r0.height)
                                }
                            }
                            // Cantos
                            Repeater {
                                model: [[0, 0], [1, 0], [0, 1], [1, 1]]
                                Rectangle {
                                    required property var modelData
                                    x: modelData[0] * parent.width - 9; y: modelData[1] * parent.height - 9
                                    width: 18; height: 18; radius: 9; color: "#ffffff"
                                    MouseArea {
                                        anchors.fill: parent; anchors.margins: -6
                                        cursorShape: Qt.SizeFDiagCursor
                                        onPositionChanged: m => {
                                            const p = mapToItem(frame, m.x, m.y)
                                            const fx = Math.max(0, Math.min(1, p.x / frame.width)), fy = Math.max(0, Math.min(1, p.y / frame.height))
                                            let r = editor.crop, x0 = r.x, y0 = r.y, x1 = r.x + r.width, y1 = r.y + r.height
                                            if (parent.modelData[0] === 0) x0 = Math.min(fx, x1 - 0.05); else x1 = Math.max(fx, x0 + 0.05)
                                            if (parent.modelData[1] === 0) y0 = Math.min(fy, y1 - 0.05); else y1 = Math.max(fy, y0 + 0.05)
                                            editor.crop = Qt.rect(x0, y0, x1 - x0, y1 - y0)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    // Navegação
                    NavArrow { visible: !editor.active && root.current > 0; anchors.left: parent.left; glyph: "󰅁"; onClicked: root.current-- }
                    NavArrow { visible: !editor.active && root.current < root.shownPhotos.length - 1; anchors.right: parent.right; glyph: "󰅂"; onClicked: root.current++ }
                }
                // Informações
                Rectangle {
                    visible: root.infoOn && !editor.active
                    Layout.preferredWidth: 260
                    Layout.fillHeight: true
                    Layout.rightMargin: 12
                    radius: ShellState.rXl; color: ShellState.s0
                    Column {
                        x: 18; y: 18; width: parent.width - 36
                        spacing: 10
                        Text { text: I18n.t("Informações"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                        Repeater {
                            model: !root.info ? [] : [
                                [I18n.t("Data"), root.info.date.replace(/^(\d{4}):(\d{2}):(\d{2})/, "$3/$2/$1")],
                                [I18n.t("Tamanho"), root.info.w + " × " + root.info.h],
                                [I18n.t("Arquivo"), (root.info.size / 1048576).toLocaleString(I18n.locale, "f", 1) + " MB"],
                                [I18n.t("Câmera"), root.info.camera],
                                ["ISO", root.info.iso], [I18n.t("Exposição"), root.info.exposure], [I18n.t("Distância focal"), root.info.focal],
                                [I18n.t("Pasta"), root.cur ? root.cur.path.replace(/\/[^\/]*$/, "").replace(Quickshell.env("HOME"), "~") : ""]
                            ].filter(x => x[1])
                            Column {
                                required property var modelData
                                width: parent.width
                                Text { text: modelData[0]; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                                Text { width: parent.width; wrapMode: Text.WrapAnywhere; text: modelData[1]; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            }
                        }
                    }
                }
            }

            // ---- Barra da edição ----
            Rectangle {
                id: editBar
                visible: editor.active
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom; anchors.bottomMargin: 16
                width: Math.min(parent.width - 30, eRow.implicitWidth + 24); height: 56; radius: 28
                color: ShellState.s1
                Flickable {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                    contentWidth: eRow.implicitWidth
                    clip: true
                    Row {
                        id: eRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        IconBtn { glyph: "󰑥"; onClicked: editor.rot = (editor.rot + 270) % 360 }
                        IconBtn { glyph: "󰑧"; onClicked: editor.rot = (editor.rot + 90) % 360 }
                        IconBtn { glyph: "󰯌"; active: editor.flop; onClicked: editor.flop = !editor.flop }
                        IconBtn { glyph: "󰯍"; active: editor.flip; onClicked: editor.flip = !editor.flip }
                        IconBtn { glyph: "󰆞"; active: editor.cropping; onClicked: editor.cropping = !editor.cropping }
                        IconBtn { glyph: "󰁨"; active: editor.auto; onClicked: editor.auto = !editor.auto }
                        Slider_ { glyph: "󰃠"; value: editor.bright; onMoved: v => editor.bright = v }
                        Slider_ { glyph: "󰆕"; value: editor.contrast; onMoved: v => editor.contrast = v }
                        Item { width: 8; height: 1 }
                        Btn { text: I18n.t("Cancelar"); onClicked: editor.active = false }
                        Btn { text: I18n.t("Salvar cópia"); primary: true; onClicked: editor.save(false) }
                        Btn { text: I18n.t("Substituir"); onClicked: editor.save(true) }
                    }
                }
            }
        }
        Rectangle {
            visible: root.toast !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 84
            width: tT.implicitWidth + 32; height: 28; radius: 8
            color: ShellState.s2; z: 30
            Text { id: tT; anchors.centerIn: parent; text: root.toast; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        }
    }

    // Estado da edição
    QtObject {
        id: editor
        property bool active: false
        property int rot: 0
        property bool flip: false
        property bool flop: false
        property bool cropping: false
        property rect crop: Qt.rect(0, 0, 1, 1)
        property int bright: 0
        property int contrast: 0
        property bool auto: false
        function start() { rot = 0; flip = false; flop = false; cropping = false; crop = Qt.rect(0, 0, 1, 1); bright = 0; contrast = 0; auto = false; active = true; root.infoOn = false }
        function save(replace) {
            const ops = []
            if (rot) ops.push({ op: "rotate", deg: rot })
            if (flip) ops.push({ op: "flip" })
            if (flop) ops.push({ op: "flop" })
            if (crop.width < 0.999 || crop.height < 0.999) ops.push({ op: "crop", x: crop.x, y: crop.y, w: crop.width, h: crop.height })
            if (auto) ops.push({ op: "auto" })
            if (bright) ops.push({ op: "bright", v: bright })
            if (contrast) ops.push({ op: "contrast", v: contrast })
            if (!ops.length) { active = false; return }
            const p = root.cur
            root.say(I18n.t("Salvando…"))
            root.run(["edit", p.path, JSON.stringify(ops)].concat(replace ? [p.path] : []), out => {
                active = false
                root.say(replace ? I18n.t("Foto substituída") : I18n.t("Cópia salva"))
                root.load(() => { const i = root.shownPhotos.findIndex(x => x.path === out); if (i >= 0) root.current = i })
            })
        }
    }

    component Thumb: Rectangle {
        id: th
        property var p
        property int idx
        property real size
        width: size; height: size
        radius: ShellState.rXs; color: ShellState.s1; clip: true
        Image {
            anchors.fill: parent
            source: "file://" + th.p.thumb + "?" + root.thumbsVersion
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(420, 420)
            onStatusChanged: if (status === Image.Error && !source.toString().startsWith("file://" + th.p.path)) source = "file://" + th.p.path
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
        }
        Text { visible: th.p.fav; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 6; text: "󰋑"; color: ShellState.fg; style: Text.Outline; styleColor: "#66000000"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
        Rectangle { anchors.fill: parent; color: "#ffffff"; opacity: thA.containsMouse ? 0.08 : 0 }
        MouseArea { id: thA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.current = th.idx }
    }
    component Nav: MacNavRow {
        property string v
        property int count: 0
        glyphColor: "#0a84ff"
        selected: root.view === v
        badge: count > 0 ? String(count) : ""
        onClicked: { root.view = v; if (v === "drive") root.loadDrive() }
    }
    component IconBtn: OIconButton { size: 38; glyphSize: 17 }
    component NavArrow: Rectangle {
        id: na
        property string glyph
        signal clicked()
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: 14
        width: 44; height: 44; radius: 22
        color: naA.containsMouse ? Qt.alpha(ShellState.s4, 0.8) : Qt.alpha(ShellState.s2, 0.6)
        Text { anchors.centerIn: parent; text: na.glyph; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20 }
        MouseArea { id: naA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: na.clicked() }
    }
    component Btn: Rectangle {
        id: b
        property string text
        property bool primary: false
        signal clicked()
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: bT.implicitWidth + 26; height: 28; radius: 8
        color: primary ? (bA.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent) : (bA.containsMouse ? ShellState.s4 : ShellState.s2)
        Text { id: bT; anchors.centerIn: parent; text: b.text; color: b.primary ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
        MouseArea { id: bA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
    // Controle deslizante -50..50
    component Slider_: Item {
        id: sl
        property string glyph
        property int value: 0
        signal moved(int v)
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: 130; height: 36
        Text { id: slG; anchors.verticalCenter: parent.verticalCenter; text: sl.glyph; color: sl.value ? ShellState.accent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
        Item {
            anchors.left: slG.right; anchors.leftMargin: 8; anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 20
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: ShellState.s4 }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; x: parent.width / 2 - 1; width: 2; height: 10; color: ShellState.s5 }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; x: (sl.value + 50) / 100 * parent.width - 7; width: 14; height: 14; radius: 7; color: "#ffffff" }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                function set(x) { sl.moved(Math.round(Math.max(0, Math.min(1, x / width)) * 100 - 50)) }
                onPressed: m => set(m.x)
                onPositionChanged: m => { if (pressed) set(m.x) }
                onDoubleClicked: sl.moved(0)
            }
        }
    }
}
