// Widgets na área de trabalho: relógio grande, próximos compromissos, próximo
// jogo do Flamengo (e onde assistir), o celular (bateria, temperatura e uso,
// pela ponte orbe-celular), tarefas de hoje e o player de música (capa
// desfocada de fundo e barrinhas que dançam com o som). Ficam por baixo das
// janelas e só aparecem quando a área de trabalho está vazia (o terminal é
// transparente e eles apareceriam por trás). Desligar: Configurações ›
// Aparência › Widgets na área de trabalho.
//
// Modo edição (clique direito num widget, Configurações › Aparência ›
// Editar, ou `qs ipc call widgets edit`): arrastar para mover, puxar o canto
// para mudar o tamanho, olhinho para esconder. Grade com ímã (G liga/desliga,
// Shift solta o ímã na hora); também gruda nas bordas e no centro da tela.
// Esc ou "Pronto" sai. Widget que nunca foi movido fica na coluna da esquerda,
// como antes. Posições (em fração da tela): ~/.local/state/quickshell/…/desktop-widgets.json
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets
import "../services"

Scope {
    id: root

    // Estado do celular, gravado pelo serviço orbe-celular (só na rede de casa)
    property var phone: null
    readonly property bool phoneFresh: !!phone && (Today.now / 1000 - phone.recv) < 1800
    FileView {
        path: Quickshell.env("HOME") + "/.cache/orbe/celular.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.phone = JSON.parse(text()) } catch (e) { root.phone = null } }
        onLoadFailed: root.phone = null
    }
    function hm(s) { return Math.floor(s / 3600) + "h" + String(Math.floor(s % 3600 / 60)).padStart(2, "0") }
    function pct(p10) { return (p10 / 10).toLocaleString(I18n.locale, "f", 1) + "%" }

    // ---------- Layout (posição, largura e escondidos) ----------
    readonly property var order: ["clock", "relogio", "media", "agenda", "futebol", "phone"]
    readonly property var names: ({
        clock: I18n.t("Relógio"), relogio: I18n.t("Relógio estiloso"), media: I18n.t("Música"), agenda: I18n.t("Próximos"),
        futebol: I18n.t("Futebol"), phone: I18n.t("Celular"), tasks: I18n.t("Tarefas")
    })
    readonly property var defaultW: ({ relogio: 400, clock: 330, media: 330, agenda: 330, futebol: 330, phone: 330, tasks: 330 })
    readonly property int minW: 240
    readonly property int maxW: 640
    property var layout: ({})            // { id: { x, y (frações), w, hidden } }
    property bool editing: false
    property bool grid: true
    readonly property int gridStep: 16

    FileView {
        id: layoutFile
        path: Quickshell.statePath("desktop-widgets.json")
        printErrors: false   // ainda não existe até mexer pela primeira vez
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.layout = JSON.parse(text() || "{}") } catch (e) { root.layout = {} } }
    }
    function patch(wid, p) {
        const l = Object.assign({}, layout)
        l[wid] = Object.assign({}, l[wid] ?? {}, p)
        layout = l
        layoutFile.setText(JSON.stringify(layout))
    }
    function resetLayout() { layout = {}; layoutFile.setText("{}") }

    function startEdit() {
        if (!ShellState.widgets) ShellState.setWidgets(true)
        // Os widgets ficam por baixo das janelas: vai para uma área de trabalho vazia
        const ws = Hyprland.focusedMonitor?.activeWorkspace
        if ((ws?.toplevels?.values?.length ?? 0) > 0) Hyprland.dispatch("hl.dsp.focus({ workspace = 'empty' })")
        editing = true
    }

    IpcHandler {
        target: "widgets"
        function edit(): void { root.startEdit() }
        function done(): void { root.editing = false }
        function toggleEdit(): void { if (root.editing) root.editing = false; else root.startEdit() }
        function reset(): void { root.resetLayout() }
    }

    // ---------- Visualizador (cava, 24 barras; só com a música na tela) ----------
    property var bars: []
    property var mediaScreens: ({})       // telas que mostram o player agora
    function mediaOn(name, on) { const m = Object.assign({}, mediaScreens); if (on) m[name] = true; else delete m[name]; mediaScreens = m }
    Process {
        running: Object.keys(root.mediaScreens).length > 0 && Media.playing
        command: ["cava", "-p", Quickshell.shellPath("today/cava-desktop.conf")]
        stdout: SplitParser {
            onRead: line => {
                const v = line.split(";").filter(x => x !== "").map(x => Math.min(1, parseInt(x) / 100))
                if (v.length === 24) root.bars = v
            }
        }
        onRunningChanged: if (!running) root.bars = []
    }

    Variants {
        model: ShellState.widgets ? Quickshell.screens : []
        PanelWindow {
            id: w
            required property var modelData
            readonly property var hmon: Hyprland.monitors.values.find(m => m.name === modelData.name) ?? null
            readonly property bool empty: (hmon?.activeWorkspace?.toplevels?.values?.length ?? 0) === 0
            readonly property bool shown: empty || root.editing
            screen: modelData
            visible: shown || box.opacity > 0
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "orbe-widgets"
            WlrLayershell.keyboardFocus: root.editing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            color: "transparent"

            property alias boxItem: box
            function guides(v, h) { vGuide.visible = v; hGuide.visible = h }
            // Itens por id (para a coluna automática somar as alturas)
            property var items: ({})
            function autoY(wid) {
                // No modo edição abre espaço para a etiqueta com o nome de cada um
                const gap = root.editing ? 50 : 14
                let y = root.editing ? 150 : 96
                for (const k of root.order) {
                    if (k === wid) return y
                    const it = items[k]
                    if (it && it.visible && !it.placed) y += it.height + gap
                }
                return y
            }

            Item {
                id: box
                anchors.fill: parent
                opacity: w.shown ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                focus: root.editing
                Keys.onPressed: e => {
                    if (!root.editing) return
                    if (e.key === Qt.Key_Escape) { root.editing = false; e.accepted = true }
                    else if (e.key === Qt.Key_G) { root.grid = !root.grid; e.accepted = true }
                }

                // ---- Fundo do modo edição: escurece e mostra a grade ----
                Rectangle {
                    anchors.fill: parent
                    visible: root.editing
                    color: "#59000000"
                    Canvas {
                        id: gridCanvas
                        anchors.fill: parent
                        visible: root.grid
                        onPaint: {
                            const c = getContext("2d")
                            c.clearRect(0, 0, width, height)
                            c.fillStyle = "rgba(255,255,255,0.16)"
                            for (let x = 0; x < width; x += root.gridStep * 2)
                                for (let y = 0; y < height; y += root.gridStep * 2)
                                    c.fillRect(x, y, 2, 2)
                        }
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()
                    }
                    // Guias do centro (aparecem ao arrastar perto)
                    Rectangle { id: vGuide; visible: false; width: 1; height: parent.height; x: parent.width / 2; color: ShellState.accent }
                    Rectangle { id: hGuide; visible: false; height: 1; width: parent.width; y: parent.height / 2; color: ShellState.accent }
                    MouseArea { anchors.fill: parent; onClicked: box.forceActiveFocus() }
                }

                // ---- Widgets ----
                Movable {
                    win: w
                    ctl: root
                    wid: "clock"
                    Column {
                        readonly property real k: parent.width / 330
                        spacing: -4 * k
                        Text {
                            text: { const d = new Date(Today.now); return ShellState.clock24 ? d.toLocaleTimeString(I18n.locale, "HH:mm") : ((d.getHours() % 12) || 12) + d.toLocaleTimeString(I18n.locale, ":mm") }
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: Math.round(76 * parent.k); font.weight: Font.Light
                            style: Text.Raised; styleColor: "#40000000"
                        }
                        Text {
                            text: { const t = new Date(Today.now).toLocaleDateString(I18n.locale, I18n.locale.name.startsWith("pt") ? "dddd, d 'de' MMMM" : "dddd, MMMM d"); return t.charAt(0).toUpperCase() + t.slice(1) }
                            color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: Math.round(17 * parent.k); font.weight: Font.Medium
                            style: Text.Raised; styleColor: "#40000000"
                        }
                    }
                }

                // Relógio estiloso (5 visuais; setinhas no modo edição)
                Movable {
                    id: styledW
                    win: w
                    ctl: root
                    wid: "relogio"
                    styles: [
                        { id: "stack", name: I18n.t("Empilhado") }, { id: "analog", name: I18n.t("Analógico") },
                        { id: "rings", name: I18n.t("Anéis") }, { id: "words", name: I18n.t("Por extenso") },
                        { id: "line", name: I18n.t("Elegante") }
                    ]
                    StyledClock {
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        style: styledW.style
                        live: w.shown
                    }
                }

                // Música: capa desfocada de fundo, controles, progresso e barrinhas
                Movable {
                    win: w
                    ctl: root
                    id: mediaW
                    wid: "media"
                    readonly property var p: Media.player
                    has: p !== null && (p.trackTitle ?? "") !== ""
                    readonly property bool onScreen: visible && w.shown && has
                    onOnScreenChanged: root.mediaOn(w.modelData.name, onScreen)
                    Component.onCompleted: root.mediaOn(w.modelData.name, onScreen)
                    Component.onDestruction: root.mediaOn(w.modelData.name, false)
                    ClippingRectangle {
                        id: mediaCard
                        Layout.fillWidth: true
                        implicitHeight: 176
                        radius: ShellState.rXl
                        color: Qt.rgba(0, 0, 0, 0.42)
                        readonly property string art: Media.artOf(mediaW.p)

                        // Fundo: a capa grande, desfocada e escurecida
                        Image {
                            id: artBg
                            anchors.fill: parent
                            source: mediaCard.art
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(256, 256)
                            asynchronous: true
                            visible: false
                        }
                        MultiEffect {
                            anchors.fill: parent
                            source: artBg
                            visible: artBg.status === Image.Ready
                            blurEnabled: true; blur: 1.0; blurMax: 64
                            brightness: -0.28; saturation: 0.25
                            opacity: 0.9
                        }

                        // Barrinhas no pé do cartão
                        Row {
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 3
                            opacity: 0.35
                            Repeater {
                                model: 24
                                Rectangle {
                                    required property int index
                                    width: (mediaW.width - 24 - 23 * 3) / 24
                                    height: Math.max(3, (root.bars[index] ?? 0) * 70)
                                    anchors.bottom: parent.bottom
                                    radius: 2
                                    color: "#ffffff"
                                    Behavior on height { SpringAnimation { spring: ShellState.springPop; damping: 0.5; epsilon: 0.5 } }
                                }
                            }
                        }

                        ColumnLayout {
                            x: 14; y: 14; width: parent.width - 28
                            spacing: 10
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12
                                ClippingRectangle {
                                    implicitWidth: 72; implicitHeight: 72
                                    radius: ShellState.rMd
                                    color: ShellState.s2
                                    Image { anchors.fill: parent; source: artBg.source; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(144, 144); asynchronous: true }
                                    Text { anchors.centerIn: parent; visible: artBg.source.toString() === ""; text: "󰝚"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 28 }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text { Layout.fillWidth: true; elide: Text.ElideRight; text: mediaW.p?.trackTitle ?? ""; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 16; font.bold: true }
                                    Text { Layout.fillWidth: true; elide: Text.ElideRight; text: mediaW.p?.trackArtist ?? ""; color: "#ccffffff"; font.family: ShellState.uiFont; font.pixelSize: 13 }
                                    RowLayout {
                                        spacing: 4
                                        Layout.topMargin: 4
                                        MediaBtn { glyph: "󰒮"; enabled: mediaW.p?.canGoPrevious ?? false; onActivated: mediaW.p.previous() }
                                        MediaBtn { glyph: Media.playing ? "󰏤" : "󰐊"; big: true; onActivated: mediaW.p?.togglePlaying() }
                                        MediaBtn { glyph: "󰒭"; enabled: mediaW.p?.canGoNext ?? false; onActivated: mediaW.p.next() }
                                    }
                                }
                            }
                            // Progresso (clique para pular)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: Media.fmt(mediaW.p?.position ?? 0); color: "#b3ffffff"; font.family: ShellState.uiFont; font.pixelSize: 11 }
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 4; radius: 2
                                    color: "#33ffffff"
                                    Rectangle { width: parent.width * Media.progress; height: parent.height; radius: 2; color: "#ffffff" }
                                    MouseArea {
                                        anchors.fill: parent; anchors.margins: -8
                                        enabled: mediaW.p?.canSeek ?? false
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: m => mediaW.p.position = mediaW.p.length * Math.max(0, Math.min(1, (m.x - 8) / parent.width))
                                    }
                                }
                                Text { text: Media.fmt(mediaW.p?.length ?? 0); color: "#b3ffffff"; font.family: ShellState.uiFont; font.pixelSize: 11 }
                            }
                        }
                    }
                }

                // Próximos compromissos
                Movable {
                    win: w
                    ctl: root
                    wid: "agenda"
                    Card {
                        glyph: "󰃭"
                        title: I18n.t("Próximos")
                        onClicked: Qt.openUrlExternally("https://calendar.google.com")
                        Text {
                            visible: Today.upcoming.length === 0
                            text: Info.calendarConfigured ? I18n.t("Nada mais hoje") : I18n.t("Agenda não conectada")
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                        }
                        Repeater {
                            model: Today.upcoming.slice(0, 3)
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 10
                                Rectangle { implicitWidth: 4; implicitHeight: 18; radius: 2; color: Today.isClass(parent.modelData) ? ShellState.accent : "#8e8e93" }
                                Text { text: Today.time(parent.modelData.start); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true }
                                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: Today.title(parent.modelData); color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            }
                        }
                    }
                }

                // Próximo jogo do Flamengo e onde assistir (services/Futebol)
                Movable {
                    win: w
                    ctl: root
                    wid: "futebol"
                    has: !!Futebol.game
                    Card {
                        glyph: "󰒸"
                        title: (Futebol.game?.team ?? "") + "  ·  " + (Futebol.game?.competition ?? "")
                        onClicked: if (Futebol.game?.url) Qt.openUrlExternally(Futebol.game.url)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            Rectangle { implicitWidth: 4; implicitHeight: 18; radius: 2; color: Futebol.live ? ShellState.red : "#e5383b" }
                            Text {
                                text: Futebol.live ? I18n.t("AO VIVO") + (Futebol.game.clock ? " " + Futebol.game.clock : "") : Futebol.when(Futebol.game)
                                color: Futebol.live ? ShellState.red : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true; elide: Text.ElideRight
                                text: {
                                    const g = Futebol.game
                                    if (!g) return ""
                                    if (Futebol.live && g.score) return g.home ? `${g.team} ${g.score[0]} x ${g.score[1]} ${g.opponent}` : `${g.opponent} ${g.score[1]} x ${g.score[0]} ${g.team}`
                                    return Futebol.match(g)
                                }
                                color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13
                            }
                        }
                        Text {
                            Layout.fillWidth: true; elide: Text.ElideRight
                            text: "󰐹  " + (Futebol.channelNames(Futebol.game).join(" · ") || I18n.t("Canais ainda não divulgados"))
                            color: Futebol.channelNames(Futebol.game).length ? ShellState.fg : ShellState.textDim
                            font.family: ShellState.uiFont; font.pixelSize: 13
                        }
                        Text {
                            visible: !!Futebol.game?.venue
                            Layout.fillWidth: true; elide: Text.ElideRight
                            text: "󰍎  " + (Futebol.game?.venue ?? "")
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                    }
                }

                // Celular: bateria, temperatura e uso da tela desde que saiu da tomada
                Movable {
                    win: w
                    ctl: root
                    wid: "phone"
                    has: root.phoneFresh
                    Card {
                        glyph: "󰄜"
                        title: (root.phone?.model ?? I18n.t("Celular")) + "  ·  " + (root.phone && root.phone.state === "charging" ? I18n.t("Carregando") : I18n.t("Na bateria"))
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14
                            Text {
                                text: (root.phone?.capacity ?? 0) + "%"
                                color: (root.phone?.capacity ?? 100) <= 15 ? ShellState.red : ShellState.fg
                                font.family: ShellState.uiFont; font.pixelSize: 26; font.bold: true
                            }
                            Text {
                                text: "󰔏 " + ((root.phone?.temp ?? 0) / 10).toLocaleString(I18n.locale, "f", 1) + "°C"
                                color: (root.phone?.temp ?? 0) >= 420 ? ShellState.orange : "#e6ffffff"
                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
                            }
                            Item { Layout.fillWidth: true }
                        }
                        Text {
                            visible: root.phone?.state !== "charging"
                            Layout.fillWidth: true; elide: Text.ElideRight
                            text: "󰛩  " + I18n.t("Tela ligada") + " " + root.hm(root.phone?.on_s ?? 0) + " · " + root.pct(root.phone?.on_p10 ?? 0)
                            color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13
                        }
                        Text {
                            visible: root.phone?.state !== "charging"
                            Layout.fillWidth: true; elide: Text.ElideRight
                            text: "󰤄  " + I18n.t("Tela desligada") + " " + root.hm(root.phone?.off_s ?? 0) + " · " + root.pct(root.phone?.off_p10 ?? 0)
                            color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13
                        }
                        Text {
                            text: {
                                const m = Math.max(0, Math.round((Today.now / 1000 - (root.phone?.recv ?? 0)) / 60))
                                return m < 1 ? I18n.t("atualizado agora") : I18n.t("atualizado há %1 min").arg(m)
                            }
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                    }
                }

                // Tarefas de hoje
                Movable {
                    win: w
                    ctl: root
                    wid: "tasks"
                    has: Today.tasksToday.length > 0
                    Card {
                        glyph: "󰄲"
                        title: I18n.t("Tarefas") + "  ·  " + Today.tasksToday.length
                        onClicked: Quickshell.execDetached(["qs", "ipc", "call", "tasks", "toggle"])
                        Repeater {
                            model: Today.tasksToday.slice(0, 3)
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 10
                                Text { text: "󰄱"; color: Today.overdue(parent.modelData) ? ShellState.orange : ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: parent.modelData.text; color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            }
                        }
                    }
                }

                // ---- Barra do modo edição ----
                Rectangle {
                    visible: root.editing
                    z: 100
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 64
                    width: toolRow.implicitWidth + 24
                    height: 48
                    radius: height / 2
                    color: ShellState.panel
                    border.width: 1; border.color: ShellState.s4
                    RowLayout {
                        id: toolRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text { text: I18n.t("Editando widgets"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true; Layout.rightMargin: 6 }
                        EditBtn { label: (root.grid ? "󰕰  " : "󰝤  ") + I18n.t("Grade"); active: root.grid; onActivated: root.grid = !root.grid }
                        // Escondidos: clique para trazer de volta
                        Repeater {
                            model: root.order.filter(k => root.layout[k]?.hidden)
                            delegate: Component {
                                EditBtn { label: "+ " + root.names[modelData]; onActivated: root.patch(modelData, { hidden: false }) }
                            }
                        }
                        EditBtn { label: I18n.t("Restaurar"); onActivated: root.resetLayout() }
                        EditBtn { label: I18n.t("Pronto"); active: true; onActivated: root.editing = false }
                    }
                }
                Text {
                    visible: root.editing
                    z: 100
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 120
                    text: I18n.t("Arraste para mover · canto para o tamanho · G: grade · Shift: sem ímã · Esc: sair")
                    color: "#b3ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12
                    style: Text.Raised; styleColor: "#80000000"
                }
            }

            // Ímã: grade, bordas (24 px) e centro da tela
            function snap(x, y, ww, hh, free) {
                let gv = false, gh = false
                x = Math.max(0, Math.min(width - ww, x))
                y = Math.max(0, Math.min(height - hh, y))
                if (free) { guides(false, false); return { x: x, y: y } }
                const t = 12
                if (Math.abs(x + ww / 2 - width / 2) < t) { x = width / 2 - ww / 2; gv = true }
                else if (Math.abs(x - 24) < t) x = 24
                else if (Math.abs(x + ww - (width - 24)) < t) x = width - 24 - ww
                else if (root.grid) x = Math.round(x / root.gridStep) * root.gridStep
                if (Math.abs(y + hh / 2 - height / 2) < t) { y = height / 2 - hh / 2; gh = true }
                else if (Math.abs(y - 24) < t) y = 24
                else if (Math.abs(y + hh - (height - 24)) < t) y = height - 24 - hh
                else if (root.grid) y = Math.round(y / root.gridStep) * root.gridStep
                guides(gv, gh)
                return { x: x, y: y }
            }
        }
    }

    component Card: Rectangle {
        id: card
        default property alias content: inner.data
        property string glyph
        property string title
        signal clicked()
        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight + 28
        radius: ShellState.rXl
        color: Qt.rgba(0, 0, 0, 0.42)
        ColumnLayout {
            id: inner
            x: 16; y: 14; width: parent.width - 32
            spacing: 8
            Text { text: card.glyph + "  " + card.title; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.clicked() }
    }
}
