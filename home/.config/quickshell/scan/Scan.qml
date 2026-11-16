// Orbe Digitalizar: escaneia uma ou várias páginas (Documento, Colorido ou
// Foto), mostra as miniaturas (girar, apagar, reordenar) e salva em PDF — com
// texto pesquisável (OCR em português e inglês) — ou em JPG, em
// Documentos/Digitalizações. Scanner pela rede ou USB (hypr/scripts/orbe-scan).
//   qs ipc call scan toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Scope {
    id: root

    property bool shown: false
    property var scanners: []
    property string device: ""
    property bool searching: false
    property bool scanning: false
    property bool saving: false
    property string mode: "doc"            // doc | color | photo
    property var pages: []                 // caminhos dos PNGs
    property int version: 0                // força recarregar as miniaturas depois de girar
    property string format: "pdf"
    property bool ocr: true
    property string saved: ""              // último arquivo salvo
    property string toast: ""
    readonly property string script: Paths.lib + "/orbe-scan"
    readonly property string tmp: Quickshell.env("XDG_RUNTIME_DIR") + "/orbe-scan"

    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown; if (root.shown) root.open() }
        function scanPage(): void { root.scan() }
        function state(): string { return JSON.stringify({ device: root.device, pages: root.pages.length, scanning: root.scanning, saved: root.saved }) }
        function saveAs(name: string): void { nameIn.text = name; root.save() }
    }
    function say(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 3000; onTriggered: root.toast = "" }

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
            onExited: code => {
                if (pr.cb) pr.cb(code === 0, code === 0 ? o.text.trim() : (e.text.trim().split("\n").pop() || I18n.t("Não deu certo")))
                pr.destroy()
            }
        }
    }

    function open() {
        saved = ""
        run(["cached"], (ok, t) => { try { root.scanners = JSON.parse(t) } catch (x) {} ; if (!root.device && root.scanners.length) root.device = root.scanners[0].id ; root.search() })
    }
    property bool pendingScan: false       // pediu para digitalizar durante a busca (o scanner fica ocupado)
    function search() {
        searching = true
        run(["devices"], (ok, t) => {
            root.searching = false
            if (root.pendingScan) { root.pendingScan = false; root.scanning = false; Qt.callLater(root.scan) }
            try { root.scanners = JSON.parse(t) } catch (x) {}
            if (!root.scanners.some(s => s.id === root.device)) root.device = root.scanners.length ? root.scanners[0].id : ""
        })
    }
    function scan() {
        if (!device || scanning) return
        scanning = true
        if (searching) { pendingScan = true; return }
        saved = ""
        const out = tmp + "/p" + Date.now() + ".png"
        const m = ({ doc: ["Gray", "300"], color: ["Color", "300"], photo: ["Color", "600"] })[mode]
        run(["sh", "-c", 'mkdir -p "$1"', "sh", tmp], () => {
            run(["scan", device, m[0], m[1], out], (ok, t) => {
                root.scanning = false
                if (ok) root.pages = root.pages.concat([out])
                else root.say(t)
            })
        })
    }
    function rotate(i) {
        run(["sh", "-c", 'magick "$1" -rotate 90 "$1"', "sh", pages[i]], () => root.version++)
    }
    function remove(i) {
        Quickshell.execDetached(["rm", "-f", pages[i]])
        const p = pages.slice(); p.splice(i, 1); pages = p
    }
    function moveLeft(i) { if (i < 1) return; const p = pages.slice(); [p[i - 1], p[i]] = [p[i], p[i - 1]]; pages = p }
    function save() {
        if (!pages.length || saving) return
        saving = true
        run(["save", nameIn.text || nameIn.hint, format, ocr && format === "pdf" ? "1" : "0"].concat(pages), (ok, t) => {
            root.saving = false
            if (!ok) { root.say(t); return }
            root.saved = t
            for (const p of root.pages) Quickshell.execDetached(["rm", "-f", p])
            root.pages = []
            nameIn.text = ""
        })
    }

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Digitalizar")
        implicitWidth: 1000
        implicitHeight: 700
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false
        Shortcut { sequence: "Escape"; onActivated: root.shown = false }
        Shortcut { sequence: "Space"; enabled: !nameIn.activeFocus; onActivated: root.scan() }
        readonly property bool narrow: width < 760

        GridLayout {
            anchors.fill: parent
            anchors.margins: 22
            columns: win.narrow ? 1 : 2
            columnSpacing: 20
            rowSpacing: 16

            // ---- Lado esquerdo: scanner, tipo e botão ----
            ColumnLayout {
                Layout.preferredWidth: win.narrow ? -1 : 280
                Layout.fillWidth: win.narrow
                Layout.alignment: Qt.AlignTop
                spacing: 14
                Text { text: I18n.t("Digitalizar"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 24; font.bold: true }

                // Scanner
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 56; radius: ShellState.rLg; color: ShellState.s1
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 8
                        spacing: 10
                        Text { text: "󰚫"; color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 22 }
                        Column {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 0
                            Text {
                                width: parent.width; elide: Text.ElideRight
                                text: root.scanners.find(s => s.id === root.device)?.name ?? (root.searching ? I18n.t("Procurando scanner…") : I18n.t("Nenhum scanner encontrado"))
                                color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                            }
                            Text {
                                visible: root.scanners.length > 1 || root.searching
                                text: root.searching ? I18n.t("procurando…") : I18n.t("clique para trocar")
                                color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11
                            }
                        }
                        Small { glyph: "󰑓"; onClicked: root.search() }
                    }
                    MouseArea {
                        anchors.fill: parent; anchors.rightMargin: 44
                        enabled: root.scanners.length > 1
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { const i = root.scanners.findIndex(s => s.id === root.device); root.device = root.scanners[(i + 1) % root.scanners.length].id }
                    }
                }

                // Tipo
                Text { text: I18n.t("Tipo"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                Repeater {
                    model: [["doc", "󰈙", I18n.t("Documento"), I18n.t("preto e branco, 300 dpi")],
                            ["color", "󰏘", I18n.t("Colorido"), I18n.t("300 dpi")],
                            ["photo", "󰋩", I18n.t("Foto"), I18n.t("colorido, 600 dpi (mais lento)")]]
                    Rectangle {
                        required property var modelData
                        readonly property bool sel: root.mode === modelData[0]
                        Layout.fillWidth: true
                        implicitHeight: 50; radius: ShellState.rMd
                        color: sel ? Qt.rgba(ShellState.accent.r, ShellState.accent.g, ShellState.accent.b, 0.2) : tA.containsMouse ? ShellState.s1 : ShellState.s0
                        border.width: sel ? 1 : 0; border.color: ShellState.accent
                        Row {
                            anchors.verticalCenter: parent.verticalCenter; x: 14
                            spacing: 12
                            Text { anchors.verticalCenter: parent.verticalCenter; text: parent.parent.modelData[1]; color: parent.parent.sel ? ShellState.accent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                Text { text: parent.parent.parent.modelData[2]; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true }
                                Text { text: parent.parent.parent.modelData[3]; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                            }
                        }
                        MouseArea { id: tA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.mode = parent.modelData[0] }
                    }
                }

                // Botão grande
                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    implicitHeight: 56; radius: 28
                    opacity: root.device ? 1 : 0.4
                    color: sA.containsMouse && !root.scanning ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent
                    Text {
                        anchors.centerIn: parent
                        text: root.scanning ? "󰔟  " + I18n.t("Digitalizando…") : "󰚫  " + (root.pages.length ? I18n.t("Digitalizar mais uma página") : I18n.t("Digitalizar"))
                        color: ShellState.onAccent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15; font.bold: true
                    }
                    MouseArea { id: sA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.scan() }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: I18n.t("Coloque a folha virada para baixo no vidro. Espaço também digitaliza.")
                    color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11
                }
            }

            // ---- Lado direito: páginas e salvar ----
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: ShellState.rXl; color: ShellState.s0
                    GridView {
                        id: grid
                        anchors.fill: parent; anchors.margins: 14
                        clip: true
                        cellWidth: width / Math.max(1, Math.floor(width / 190))
                        cellHeight: cellWidth * 1.414 + 44
                        model: root.pages
                        boundsBehavior: Flickable.StopAtBounds
                        delegate: Item {
                            required property string modelData
                            required property int index
                            width: grid.cellWidth; height: grid.cellHeight
                            Rectangle {
                                id: sheet
                                x: 6; y: 6; width: parent.width - 12; height: width * 1.414
                                radius: ShellState.rXs; color: "#ffffff"
                                Image {
                                    anchors.fill: parent; anchors.margins: 2
                                    source: "file://" + parent.parent.modelData + "?v=" + root.version
                                    fillMode: Image.PreserveAspectFit
                                    sourceSize.width: 360
                                    asynchronous: true; cache: false
                                }
                                Rectangle {
                                    anchors.left: parent.left; anchors.top: parent.top; anchors.margins: 6
                                    width: 24; height: 24; radius: 12; color: "#cc000000"
                                    Text { anchors.centerIn: parent; text: parent.parent.parent.index + 1; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11; font.bold: true }
                                }
                            }
                            Row {
                                anchors.top: sheet.bottom; anchors.topMargin: 4
                                anchors.horizontalCenter: sheet.horizontalCenter
                                spacing: 2
                                Small { glyph: "󰁍"; visible: parent.parent.index > 0; onClicked: root.moveLeft(parent.parent.index) }
                                Small { glyph: "󰑥"; onClicked: root.rotate(parent.parent.index) }
                                Small { glyph: "󰩹"; onClicked: root.remove(parent.parent.index) }
                            }
                        }
                    }
                    Column {
                        anchors.centerIn: parent
                        visible: root.pages.length === 0
                        spacing: 10
                        width: parent.width - 60
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.saved ? "󰄬" : "󰚫"
                            color: root.saved ? ShellState.green : ShellState.textFaint
                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 48
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: root.saved ? I18n.t("Salvo em") + " " + root.saved.replace(Quickshell.env("HOME"), "~") : I18n.t("As páginas digitalizadas aparecem aqui")
                            color: root.saved ? ShellState.fg : ShellState.textFaint
                            font.family: ShellState.uiFont; font.pixelSize: 13
                        }
                        Row {
                            visible: root.saved !== ""
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 8
                            Btn { text: "󰈈  " + I18n.t("Abrir"); onClicked: ShellState.launch(["xdg-open", root.saved]) }
                            Btn { text: "󰉋  " + I18n.t("Mostrar na pasta"); onClicked: Quickshell.execDetached(["qs", "ipc", "call", "files", "open", root.saved.replace(/\/[^\/]*$/, "")]) }
                            Btn { text: "󰄜  " + I18n.t("Celular"); onClicked: { if (Devices.connected) Devices.share([root.saved]); else root.say(I18n.t("Celular não conectado (KDE Connect)")) } }
                        }
                    }
                }

                // Salvar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    enabled: root.pages.length > 0
                    opacity: enabled ? 1 : 0.4
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        implicitHeight: 32; radius: 8; color: ShellState.s2
                        TextInput {
                            id: nameIn
                            readonly property string hint: I18n.t("Digitalização") + " " + new Date().toLocaleString(Qt.locale("C"), "yyyy-MM-dd HH'h'mm")
                            anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                            verticalAlignment: TextInput.AlignVCenter
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14
                            clip: true
                            onAccepted: root.save()
                            Text { anchors.verticalCenter: parent.verticalCenter; visible: !nameIn.text; text: nameIn.hint; color: ShellState.textFaint; font: nameIn.font }
                        }
                    }
                    Opt { text: "PDF"; on: root.format === "pdf"; onClicked: root.format = "pdf" }
                    Opt { text: "JPG"; on: root.format === "jpg"; onClicked: root.format = "jpg" }
                    Opt { visible: root.format === "pdf"; text: (root.ocr ? "󰄲 " : "󰄱 ") + I18n.t("Texto pesquisável"); on: false; onClicked: root.ocr = !root.ocr }
                    Btn {
                        text: root.saving ? I18n.t("Salvando…") : "󰆓  " + I18n.t("Salvar") + (root.pages.length > 1 ? " (" + root.pages.length + ")" : "")
                        primary: true
                        onClicked: root.save()
                    }
                }
            }
        }

        Rectangle {
            visible: root.toast !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            width: Math.min(parent.width - 40, toT.implicitWidth + 32); height: 28; radius: 8
            color: ShellState.s2; z: 30
            Text { id: toT; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 32); elide: Text.ElideRight; text: root.toast; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        }
    }

    component Small: Rectangle {
        id: sm
        property string glyph
        signal clicked()
        width: 30; height: 30; radius: 15
        color: smA.containsMouse ? ShellState.s4 : "transparent"
        Text { anchors.centerIn: parent; text: sm.glyph; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
        MouseArea { id: smA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sm.clicked() }
    }
    component Opt: Rectangle {
        id: op
        property string text
        property bool on: false
        signal clicked()
        implicitWidth: opT.implicitWidth + 26; implicitHeight: 30; radius: 8
        color: on ? ShellState.accent : opA.containsMouse ? Qt.alpha(ShellState.fg, 0.12) : Qt.alpha(ShellState.fg, 0.07)
        Text { id: opT; anchors.centerIn: parent; text: op.text; color: op.on ? ShellState.onAccent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: op.on }
        MouseArea { id: opA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: op.clicked() }
    }
    component Btn: Rectangle {
        id: b
        property string text
        property bool primary: false
        signal clicked()
        implicitWidth: bT.implicitWidth + 30; implicitHeight: 30; radius: 8
        width: implicitWidth; height: implicitHeight
        color: primary ? (bA.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent) : (bA.containsMouse ? ShellState.s4 : ShellState.s2)
        Text { id: bT; anchors.centerIn: parent; text: b.text; color: b.primary ? ShellState.onAccent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; font.bold: true }
        MouseArea { id: bA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
}
