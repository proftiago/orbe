// Orbe Visualizador: abre uma imagem e passa pelas outras da mesma pasta, na
// mesma ordem do Orbe Arquivos (←/→, miniaturas embaixo). Zoom pela roda, pinça
// ou clique duplo; arrastar move. Girar (salva na foto), editar (editor do Orbe
// Fotos), informações, copiar, wallpaper, celular, mostrar no Arquivos, apagar
// (lixeira) e apresentação (Espaço). É o app padrão de imagens.
//   qs ipc call viewer open <arquivo>
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../services"

Scope {
    id: root

    property bool shown: false
    property string folder: ""
    property var items: []
    property int index: -1
    readonly property var cur: index >= 0 && index < items.length ? items[index] : null
    property int version: 0                 // recarrega a imagem depois de girar/editar
    property bool infoOn: false
    property var info: null
    property bool slideshow: false
    property string toast: ""
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-view"

    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function open(file: string): void { root.openFile(file) }
        function next(): void { root.go(1) }
        function state(): string { return JSON.stringify({ folder: root.folder, index: root.index, count: root.items.length, name: root.cur?.name ?? "" }) }
        function close(): void { root.shown = false }
    }
    function say(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 2500; onTriggered: root.toast = "" }

    function run(args, cb) {
        const p = runner.createObject(root, { args: args, cb: cb ?? null })
        p.running = true
    }
    Component {
        id: runner
        Process {
            id: pr
            property var args: []
            property var cb: null
            command: args[0] === "sh" ? args : [root.script].concat(args)
            stdout: StdioCollector { id: o }
            stderr: StdioCollector { id: e }
            onExited: code => { if (code === 0) { if (pr.cb) pr.cb(o.text) } else root.say(e.text.trim().split("\n").pop() || I18n.t("Não deu certo")); pr.destroy() }
        }
    }

    // Mesma ordem do Orbe Arquivos (preferências dele)
    FileView { id: filesPrefs; path: Quickshell.statePath("files.json"); blockLoading: true; printErrors: false }
    function sortLike(list) {
        let p = {}
        try { p = JSON.parse(filesPrefs.text() || "{}") } catch (x) {}
        const k = p.sortKey ?? "name", dir = (p.sortAsc ?? true) ? 1 : -1
        return list.slice().sort((a, b) => {
            let c = 0
            if (k === "size") c = a.size - b.size
            else if (k === "mtime") c = a.mtime - b.mtime
            else if (k === "type") c = a.desc.localeCompare(b.desc)
            if (c === 0) c = a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: "base" })
            return c * dir
        })
    }
    function openFile(file) {
        let f = (file || "").trim()
        if (f.startsWith("file://")) f = decodeURIComponent(f.slice(7))
        if (!f) return
        const dir = f.replace(/\/[^\/]*$/, "") || "/"
        shown = true
        slideshow = false
        // Mostra já a imagem pedida; a lista da pasta chega em seguida
        items = [{ path: f, name: f.replace(/^.*\//, ""), size: 0, mtime: 0, desc: "" }]
        index = 0
        folder = dir
        filesPrefs.reload()
        let hidden = false
        try { hidden = JSON.parse(filesPrefs.text() || "{}").showHidden === true } catch (x) {}
        run(["list", dir, hidden ? "1" : "0"], t => {
            let l = []
            try { l = root.sortLike(JSON.parse(t)) } catch (x) {}
            const i = l.findIndex(x => x.path === f)
            if (i >= 0) { root.items = l; root.index = i }
        })
    }
    function go(d) {
        if (!items.length) return
        index = (index + d + items.length) % items.length
        view.fit()
    }
    function reloadInfo() { info = null; if (infoOn && cur) run(["info", cur.path], t => { try { root.info = JSON.parse(t) } catch (x) {} }) }
    onIndexChanged: reloadInfo()
    onInfoOnChanged: reloadInfo()

    function rotate() {
        if (!cur || /\.(svg|gif)$/i.test(cur.path)) return
        const p = cur.path
        run(["rotate", p, "90"], () => { root.version++; root.say(I18n.t("Girada")) })
    }
    function trash() {
        if (!cur) return
        const p = cur.path, i = index
        run(["sh", "-c", 'gio trash -- "$1"', "sh", p], () => {
            const l = root.items.slice(); l.splice(i, 1); root.items = l
            if (!l.length) { root.shown = false; return }
            root.index = Math.min(i, l.length - 1)
            root.say(I18n.t("Movida para a lixeira"))
        })
    }
    function copy() { if (cur) { Quickshell.execDetached(["sh", "-c", 'wl-copy < "$1"', "sh", cur.path]); say(I18n.t("Imagem copiada")) } }
    function wallpaper() { if (cur) { Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/set-wallpaper", cur.path]); say(I18n.t("Wallpaper trocado")) } }
    function toPhone() { if (!cur) return; if (Devices.connected) { Devices.share([cur.path]); say(I18n.t("Enviando para o celular")) } else say(I18n.t("Celular não conectado (KDE Connect)")) }
    function reveal() { if (cur) Quickshell.execDetached(["qs", "ipc", "call", "files", "reveal", cur.path]) }
    function edit() { if (cur) Quickshell.execDetached(["qs", "ipc", "call", "photos", "editFile", cur.path]) }
    function fullscreen() { Hyprland.dispatch("hl.dsp.window.fullscreen()") }

    Timer { interval: 4000; repeat: true; running: root.slideshow && root.shown; onTriggered: root.go(1) }
    // Trocou de janela (ex.: voltou depois de editar no Orbe Fotos): recarrega a imagem
    Connections {
        target: Hyprland
        function onActiveToplevelChanged() { if (root.shown) root.version++ }
    }

    FloatingWindow {
        id: win
        visible: root.shown
        title: (root.cur?.name ?? "") + " — " + I18n.t("Orbe Visualizador")
        implicitWidth: 1100
        implicitHeight: 760
        color: ShellState.bg
        onVisibleChanged: if (!visible) { root.shown = false; root.slideshow = false }
        readonly property bool chrome: !root.slideshow

        Shortcut { sequence: "Escape"; onActivated: root.slideshow ? root.slideshow = false : root.shown = false }
        Shortcut { sequence: "Left"; onActivated: root.go(-1) }
        Shortcut { sequence: "Right"; onActivated: root.go(1) }
        Shortcut { sequence: "Home"; onActivated: { root.index = 0; view.fit() } }
        Shortcut { sequence: "End"; onActivated: { root.index = root.items.length - 1; view.fit() } }
        Shortcut { sequence: "Space"; onActivated: { root.slideshow = !root.slideshow } }
        Shortcut { sequence: "Delete"; onActivated: root.trash() }
        Shortcut { sequence: "R"; onActivated: root.rotate() }
        Shortcut { sequence: "E"; onActivated: root.edit() }
        Shortcut { sequence: "I"; onActivated: root.infoOn = !root.infoOn }
        Shortcut { sequence: "F"; onActivated: root.fullscreen() }
        Shortcut { sequence: "F11"; onActivated: root.fullscreen() }
        Shortcut { sequence: "Ctrl+C"; onActivated: root.copy() }
        Shortcut { sequence: "+"; onActivated: view.zoomBy(1.25) }
        Shortcut { sequence: "="; onActivated: view.zoomBy(1.25) }
        Shortcut { sequence: "-"; onActivated: view.zoomBy(0.8) }
        Shortcut { sequence: "0"; onActivated: view.fit() }
        Shortcut { sequence: "1"; onActivated: view.actual() }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ---- Barra de cima ----
            Rectangle {
                visible: win.chrome
                Layout.fillWidth: true
                implicitHeight: 54
                color: ShellState.s0
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 10
                    spacing: 4
                    Column {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        Text { width: parent.width; elide: Text.ElideMiddle; text: root.cur?.name ?? ""; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                        Text {
                            text: root.items.length > 1 ? (root.index + 1) + " / " + root.items.length + "  ·  " + root.folder.replace(Quickshell.env("HOME"), "~") : root.folder.replace(Quickshell.env("HOME"), "~")
                            color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11
                        }
                    }
                    Repeater {
                        model: [
                            ["󰑥", I18n.t("Girar (R)"), () => root.rotate()],
                            ["󰏫", I18n.t("Editar (E)"), () => root.edit()],
                            ["󰋼", I18n.t("Informações (I)"), () => root.infoOn = !root.infoOn],
                            ["󰆏", I18n.t("Copiar (Ctrl+C)"), () => root.copy()],
                            ["󰸉", I18n.t("Usar como wallpaper"), () => root.wallpaper()],
                            ["󰄜", I18n.t("Mandar para o celular"), () => root.toPhone()],
                            ["󰉋", I18n.t("Mostrar no Arquivos"), () => root.reveal()],
                            ["󰐊", I18n.t("Apresentação (Espaço)"), () => root.slideshow = true],
                            ["󰊓", I18n.t("Tela cheia (F)"), () => root.fullscreen()],
                            ["󰩹", I18n.t("Apagar (Delete)"), () => root.trash()]
                        ]
                        Rectangle {
                            required property var modelData
                            width: 38; height: 38; radius: 19
                            color: bA.containsMouse ? ShellState.s4 : "transparent"
                            Text { anchors.centerIn: parent; text: parent.modelData[0]; color: parent.modelData[0] === "󰩹" && bA.containsMouse ? ShellState.red : (parent.modelData[0] === "󰋼" && root.infoOn ? ShellState.accent : ShellState.fg); font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 17 }
                            MouseArea { id: bA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.modelData[2]() }
                            Rectangle {
                                visible: bA.containsMouse
                                anchors.top: parent.bottom; anchors.topMargin: 6; anchors.horizontalCenter: parent.horizontalCenter
                                width: tipT.implicitWidth + 16; height: 26; radius: 13; color: ShellState.s4; z: 50
                                Text { id: tipT; anchors.centerIn: parent; text: parent.parent.modelData[1]; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11 }
                            }
                        }
                    }
                }
            }

            // ---- Imagem ----
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0
                Item {
                    id: view
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    readonly property bool animated: /\.gif$/i.test(root.cur?.path ?? "")
                    readonly property var img: animated ? anim : still
                    readonly property real natW: img.implicitWidth || 1
                    readonly property real natH: img.implicitHeight || 1
                    readonly property real fitScale: Math.min(1, width / natW, height / natH)
                    property real scaleF: 1
                    property bool fitted: true
                    readonly property real s: fitted ? fitScale : scaleF
                    function fit() { fitted = true; flick.contentX = 0; flick.contentY = 0 }
                    function actual() { zoomTo(1, width / 2, height / 2) }
                    function zoomBy(f) { zoomTo(s * f, width / 2, height / 2) }
                    function zoomTo(ns, cx, cy) {
                        ns = Math.max(fitScale * 0.5, Math.min(8, ns))
                        if (ns <= fitScale * 1.001) { fit(); return }
                        // Mantém o ponto sob o cursor parado
                        const px = (flick.contentX + cx) / (natW * s), py = (flick.contentY + cy) / (natH * s)
                        scaleF = ns; fitted = false
                        flick.contentX = Math.max(0, px * natW * ns - cx)
                        flick.contentY = Math.max(0, py * natH * ns - cy)
                    }

                    Flickable {
                        id: flick
                        anchors.fill: parent
                        contentWidth: Math.max(width, view.natW * view.s)
                        contentHeight: Math.max(height, view.natH * view.s)
                        interactive: !view.fitted
                        boundsBehavior: Flickable.StopAtBounds
                        Item {
                            width: flick.contentWidth; height: flick.contentHeight
                            Image {
                                id: still
                                visible: !view.animated
                                anchors.centerIn: parent
                                width: view.natW * view.s; height: view.natH * view.s
                                source: root.cur && !view.animated ? "file://" + root.cur.path + "?v=" + root.version : ""
                                asynchronous: true
                                cache: false
                                autoTransform: true
                                smooth: true; mipmap: true
                            }
                            AnimatedImage {
                                id: anim
                                visible: view.animated
                                anchors.centerIn: parent
                                width: view.natW * view.s; height: view.natH * view.s
                                source: root.cur && view.animated ? "file://" + root.cur.path : ""
                                playing: view.animated && root.shown
                            }
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: still.status === Image.Error && !view.animated
                        text: I18n.t("Não consegui abrir esta imagem")
                        color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 14
                    }
                    // Roda = zoom; clique duplo = 100% / caber
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: ev => {
                            if (ev.modifiers & Qt.ControlModifier || ev.pixelDelta.y === 0 || view.fitted === false)
                                view.zoomTo(view.s * (ev.angleDelta.y > 0 ? 1.15 : 1 / 1.15), ev.x, ev.y)
                            else if (Math.abs(ev.angleDelta.y) >= 120) root.go(ev.angleDelta.y < 0 ? 1 : -1)
                        }
                    }
                    PinchHandler {
                        target: null
                        property real start: 1
                        onActiveChanged: if (active) start = view.s
                        onActiveScaleChanged: view.zoomTo(start * activeScale, centroid.position.x, centroid.position.y)
                    }
                    TapHandler {
                        onDoubleTapped: ev => { if (view.fitted) view.zoomTo(Math.max(1, view.fitScale * 2), ev.position.x, ev.position.y); else view.fit() }
                    }
                    // Setas laterais (aparecem com o mouse)
                    Repeater {
                        model: root.items.length > 1 && !root.slideshow ? [-1, 1] : []
                        Rectangle {
                            required property int modelData
                            anchors.verticalCenter: parent.verticalCenter
                            x: modelData < 0 ? 16 : view.width - width - 16
                            width: 48; height: 48; radius: 24
                            color: aA.containsMouse ? "#cc2c2c2e" : "#80000000"
                            opacity: hov.hovered ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                            Text { anchors.centerIn: parent; text: parent.modelData < 0 ? "󰅁" : "󰅂"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 22 }
                            MouseArea { id: aA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.go(parent.modelData) }
                        }
                    }
                    HoverHandler { id: hov }
                    // Zoom atual
                    Rectangle {
                        visible: !view.fitted
                        anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 14
                        width: zT.implicitWidth + 20; height: 28; radius: 14; color: "#cc1c1c1e"
                        Text { id: zT; anchors.centerIn: parent; text: Math.round(view.s * 100) + "%"; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
                    }
                }

                // ---- Informações ----
                Rectangle {
                    visible: root.infoOn && win.chrome
                    Layout.preferredWidth: 260
                    Layout.fillHeight: true
                    color: ShellState.s0
                    Column {
                        x: 18; y: 18; width: parent.width - 36
                        spacing: 12
                        Text { text: I18n.t("Informações"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                        Repeater {
                            model: {
                                const i = root.info
                                if (!i) return []
                                const mb = i.size >= 1048576 ? (i.size / 1048576).toFixed(1) + " MB" : Math.round(i.size / 1024) + " KB"
                                const rows = []
                                if (i.width) rows.push([I18n.t("Tamanho"), i.width + " × " + i.height + " · " + (i.width * i.height / 1e6).toFixed(1) + " MP"])
                                rows.push([I18n.t("Arquivo"), mb])
                                rows.push([I18n.t("Tirada em"), i.taken ? i.taken.replace(/^(\d+):(\d+):(\d+)/, "$3/$2/$1") : new Date(i.mtime * 1000).toLocaleString(I18n.locale, "dd/MM/yyyy HH:mm")])
                                if (i.camera) rows.push([I18n.t("Câmera"), i.camera])
                                if (i.f || i.exposure || i.iso) rows.push([I18n.t("Exposição"), [i.f ? "f/" + eval(i.f).toFixed(1) : "", i.exposure ? i.exposure + " s" : "", i.iso ? "ISO " + i.iso : ""].filter(x => x).join("  ")])
                                if (i.gps) rows.push([I18n.t("Local"), i.gps[0] + ", " + i.gps[1]])
                                return rows
                            }
                            Column {
                                required property var modelData
                                width: parent.width
                                Text { text: parent.modelData[0]; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                                Text { width: parent.width; wrapMode: Text.WrapAnywhere; text: parent.modelData[1]; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            }
                        }
                        Text {
                            visible: !!root.info?.gps
                            text: "󰍎  " + I18n.t("Ver no mapa")
                            color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ShellState.launch(["xdg-open", "https://www.openstreetmap.org/?mlat=" + root.info.gps[0] + "&mlon=" + root.info.gps[1] + "#map=15/" + root.info.gps[0] + "/" + root.info.gps[1]]) }
                        }
                    }
                }
            }

            // ---- Miniaturas ----
            Rectangle {
                visible: win.chrome && root.items.length > 1
                Layout.fillWidth: true
                implicitHeight: 84
                color: ShellState.s0
                ListView {
                    id: strip
                    anchors.fill: parent; anchors.margins: 10
                    orientation: ListView.Horizontal
                    spacing: 6
                    clip: true
                    model: root.items
                    currentIndex: root.index
                    highlightRangeMode: ListView.ApplyRange
                    preferredHighlightBegin: width / 2 - 40; preferredHighlightEnd: width / 2 + 40
                    highlightMoveDuration: 200
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: 80; height: 64; radius: 10
                        color: ShellState.s2
                        border.width: index === root.index ? 2 : 0
                        border.color: ShellState.accent
                        clip: true
                        Image {
                            anchors.fill: parent; anchors.margins: parent.index === root.index ? 2 : 0
                            source: "file://" + parent.modelData.path
                            sourceSize.width: 160
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            autoTransform: true
                            opacity: parent.index === root.index ? 1 : 0.6
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.index = parent.index; view.fit() } }
                    }
                }
            }
        }

        // Apresentação: aviso discreto
        Rectangle {
            visible: root.slideshow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 16
            width: ssT.implicitWidth + 28; height: 32; radius: 16; color: "#99000000"
            Text { id: ssT; anchors.centerIn: parent; text: I18n.t("Apresentação · Espaço ou Esc para parar"); color: "#ccffffff"; font.family: ShellState.uiFont; font.pixelSize: 12 }
        }
        Rectangle {
            visible: root.toast !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 100
            width: toT.implicitWidth + 32; height: 36; radius: 18
            color: ShellState.s2; z: 30
            Text { id: toT; anchors.centerIn: parent; text: root.toast; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        }
    }
}
