// Orbe Jogos: vitrine dos jogos do RetroArch com as capas. Em cima, o jogo
// escolhido (fundo com a imagem do jogo desfocada, título, tempo jogado e
// "Jogar"); embaixo, a fileira de capas. Abas por console, "Recentes" e busca.
// Ao abrir, procura jogos novos nas pastas, descobre o console e baixa as
// capas sozinho; nas configurações ficam as pastas, o emulador de cada console
// (com "Instalar" para os que faltam) e as opções de tela cheia.
// Bastidor: hypr/scripts/orbe-jogos (lista | atualizar | plataformas | definir | instalar).
//   qs ipc call games toggle | open | settings | search "texto" | state
// Teclado: ← → escolhe · Enter joga · Tab troca a aba · digitar ou Ctrl+F busca
//          Ctrl+, configurações · Esc limpa a busca / fecha
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../services"

Scope {
    id: root

    property bool shown: false
    property var consoles: []            // [{ id, name, games: [...] }]
    property int tab: 0
    property bool loading: true
    property string query: ""
    property bool settingsOpen: false
    property var cfg: ({ pastas: [], procurarAoAbrir: true, baixarImagens: true, jogoTelaCheia: true, appTelaCheia: false })
    property var plats: []
    property var lastScan: ({})
    property bool scanning: false
    property string scanStep: ""
    property string toast: ""
    property string installing: ""       // núcleo sendo baixado
    property bool showOtherPlats: false
    property bool showUnknown: false
    property bool padConnected: false
    readonly property string scripts: Paths.lib + "/"
    readonly property string windowCfg: Quickshell.env("HOME") + "/.config/orbe/jogos-janela.cfg"

    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown }
        function open(): void { root.shown = true }
        function settings(): void { root.shown = true; root.settingsOpen = true }
        function search(q: string): void { root.shown = true; root.query = q }
        function select(i: int): void { list.currentIndex = i }
        function setTab(i: int): void { root.tab = i }
        function state(): string {
            return JSON.stringify({ tabs: root.tabs.map(t => t.name + ":" + t.games.length), loading: root.loading,
                                    tab: root.tab, query: root.query, results: root.games.length, sel: list.currentIndex,
                                    game: root.game?.title ?? "", scanning: root.scanning, settings: root.settingsOpen,
                                    plats: root.plats.length })
        }
    }

    // ---------- dados ----------
    readonly property var allGames: {
        // laços simples: listas vindas do JSON nem sempre têm flatMap no QML
        const todos = []
        for (let i = 0; i < consoles.length; i++)
            for (let j = 0; j < consoles[i].games.length; j++)
                todos.push(Object.assign({ console: consoles[i].name }, consoles[i].games[j]))
        return todos
    }
    readonly property var tabs: {
        const t = []
        const recentes = allGames.filter(g => g.last).sort((a, b) => b.last.localeCompare(a.last)).slice(0, 12)
        if (recentes.length) t.push({ name: I18n.t("Recentes"), games: recentes })
        for (let i = 0; i < consoles.length; i++)
            t.push({ name: consoles[i].name, games: allGames.filter(g => g.console === consoles[i].name) })
        if (consoles.length > 1) t.push({ name: I18n.t("Todos"), games: allGames.slice().sort((a, b) => a.title.localeCompare(b.title)) })
        return t
    }
    function plain(s) { return (s || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase() }
    readonly property var games: {
        if (query.trim()) {
            const termos = plain(query).split(/\s+/).filter(x => x)
            return allGames.filter(g => { const t = plain(g.title + " " + g.label + " " + g.console); return termos.every(x => t.includes(x)) })
                           .sort((a, b) => a.title.localeCompare(b.title))
        }
        return tabs[Math.min(tab, tabs.length - 1)]?.games ?? []
    }
    readonly property var game: games[list.currentIndex] ?? null
    onTabChanged: list.currentIndex = 0
    onQueryChanged: list.currentIndex = 0

    Process {
        id: loader
        command: [root.scripts + "orbe-jogos", "lista"]
        stdout: StdioCollector {
            onStreamFinished: {
                // mantém o jogo escolhido quando a lista recarrega
                const antes = root.game?.path
                try { root.consoles = JSON.parse(text).consoles } catch (e) { root.consoles = [] }
                root.loading = false
                if (antes) { const i = root.games.findIndex(g => g.path === antes); if (i >= 0) list.currentIndex = i }
            }
        }
    }
    Process {
        id: cfgJob
        command: [root.scripts + "orbe-jogos", "config"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.cfg = JSON.parse(text) } catch (e) {}
                if (root.cfg.procurarAoAbrir && !root.scanning) root.scan()
                if (root.cfg.appTelaCheia) fullscreenJob.running = true
            }
        }
    }
    Process {
        id: platsJob
        command: [root.scripts + "orbe-jogos", "plataformas"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const d = JSON.parse(text); root.plats = d.plataformas; root.lastScan = d.ultimaBusca } catch (e) {}
            }
        }
    }
    // busca de jogos novos: cada linha é um passo; a última traz o resumo
    Process {
        id: scanner
        command: [root.scripts + "orbe-jogos", "atualizar"]
        stdout: SplitParser {
            onRead: line => {
                let d = null
                try { d = JSON.parse(line) } catch (e) { return }
                if (d.etapa) root.scanStep = d.etapa
                if (d.fim) {
                    root.lastScan = d
                    if (d.novos.length) {
                        root.say(d.novos.length === 1 ? I18n.t("Jogo novo: %1").arg(d.novos[0].title)
                                 : I18n.t("%1 jogos novos").arg(d.novos.length))
                    }
                }
            }
        }
        onExited: { root.scanning = false; root.scanStep = ""; loader.running = true; platsJob.running = true }
    }
    function scan() { if (scanner.running) return; scanning = true; scanStep = I18n.t("Procurando jogos novos"); scanner.running = true }

    Process {
        id: setter
        property var queue: []
        onExited: { if (queue.length) next(); else { cfgReload.running = true; platsJob.running = true; loader.running = true } }
        function next() { const c = queue.shift(); command = [root.scripts + "orbe-jogos", "definir", c[0], JSON.stringify(c[1])]; running = true }
    }
    Process { id: cfgReload; command: [root.scripts + "orbe-jogos", "config"]; stdout: StdioCollector { onStreamFinished: { try { root.cfg = JSON.parse(text) } catch (e) {} } } }
    function set(key, value) {
        // mostra na hora; o script grava
        if (!key.startsWith("nucleos.")) { const c = Object.assign({}, cfg); c[key] = value; cfg = c }
        setter.queue.push([key, value])
        if (!setter.running) setter.next()
    }

    Process {
        id: installer
        property string core: ""
        command: [root.scripts + "orbe-jogos", "instalar", core]
        stdout: StdioCollector {
            onStreamFinished: {
                let d = {}
                try { d = JSON.parse(text) } catch (e) {}
                root.say(d.ok ? I18n.t("Emulador instalado") : I18n.t("Não consegui instalar o emulador. Confira a internet e tente de novo."))
            }
        }
        onExited: { root.installing = ""; platsJob.running = true; loader.running = true }
    }
    function install(core) { if (installer.running || !core) return; installing = core; installer.core = core; installer.running = true }

    Process {
        id: folderPicker
        command: ["zenity", "--file-selection", "--directory", "--title=" + I18n.t("Escolha a pasta dos jogos")]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim()
                if (p && !root.cfg.pastas.includes(p)) { root.set("pastas", root.cfg.pastas.concat([p])); root.scan() }
            }
        }
    }
    Process {
        id: fullscreenJob
        // só a vitrine, e só se ainda não estiver em tela cheia
        command: ["sh", "-c", "sleep 0.35; w=$(hyprctl activewindow -j); echo \"$w\" | grep -q '\"title\": \"Orbe \\(Jogos\\|Games\\)\"' && echo \"$w\" | grep -q '\"fullscreen\": 0' && hyprctl dispatch 'hl.dsp.window.fullscreen()'"]
    }
    FileView {
        path: root.windowCfg
        printErrors: false
        onLoadFailed: setText('video_fullscreen = "false"\n')
    }

    // Controle (DualSense, Xbox…): só lê enquanto a vitrine está aberta, assim o
    // RetroArch fica com o controle sozinho quando o jogo abre
    Process {
        id: pad
        running: root.shown
        command: [root.scripts + "orbe-jogos-controle"]
        stdout: SplitParser { onRead: acao => root.padAction(acao.trim()) }
        onRunningChanged: if (!running) root.padConnected = false
    }
    function padAction(a) {
        if (a === "conectado") { padConnected = true; return }
        if (a === "desconectado") { padConnected = false; return }
        padConnected = true
        if (settingsOpen) {
            if (a === "voltar" || a === "config") settingsOpen = false
            else if (a === "baixo") settingsFlick.contentY = Math.min(Math.max(0, settingsFlick.contentHeight - settingsFlick.height), settingsFlick.contentY + 140)
            else if (a === "cima") settingsFlick.contentY = Math.max(0, settingsFlick.contentY - 140)
            return
        }
        const abas = Math.max(1, tabs.length)
        switch (a) {
        case "esquerda": list.decrementCurrentIndex(); break
        case "direita": list.incrementCurrentIndex(); break
        case "aba-": case "cima": if (query) query = ""; else tab = (tab - 1 + abas) % abas; break
        case "aba+": case "baixo": if (query) query = ""; else tab = (tab + 1) % abas; break
        case "ok": play(game); break
        case "voltar": if (query) query = ""; else shown = false; break
        case "config": settingsOpen = true; break
        case "busca": searchInput.forceActiveFocus(); break
        }
        if (a !== "busca") list.forceActiveFocus()
    }

    onShownChanged: {
        if (!shown) { settingsOpen = false; return }
        loader.running = false; loader.running = true
        cfgJob.running = true
        platsJob.running = true
    }

    function play(g) {
        if (!g) return
        if (!g.core) { settingsOpen = true; say(I18n.t("Falta o emulador deste console: instale nas configurações.")); return }
        const cmd = ["retroarch", "-L", g.core, g.path]
        if (!cfg.jogoTelaCheia) cmd.push("--appendconfig", windowCfg)
        ShellState.launch(cmd)
        root.shown = false
    }
    function say(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 4500; onTriggered: root.toast = "" }

    function horas(s) {
        if (!s) return I18n.t("Nunca jogado")
        const h = Math.floor(s / 3600), m = Math.round((s % 3600) / 60)
        return h ? I18n.t("%1 h %2 min jogados").arg(h).arg(m) : I18n.t("%1 min jogados").arg(Math.max(1, m))
    }
    function quando(txt) {
        if (!txt) return ""
        const d = new Date(txt.replace(" ", "T"))
        const hoje = new Date(); hoje.setHours(0, 0, 0, 0)
        const dias = Math.round((hoje - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000)
        if (dias === 0) return I18n.t("hoje")
        if (dias === 1) return I18n.t("ontem")
        if (dias < 7) return I18n.t("há %1 dias").arg(dias)
        return d.toLocaleDateString(Qt.locale(), "dd/MM")
    }

    // ---------- peças ----------
    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Jogos")
        implicitWidth: 1280
        implicitHeight: 800
        color: "#07080c"
        onVisibleChanged: if (!visible) root.shown = false; else list.forceActiveFocus()

        Shortcut { sequence: "Escape"; onActivated: root.settingsOpen ? root.settingsOpen = false : root.query ? (root.query = "", list.forceActiveFocus()) : root.shown = false }
        Shortcut { sequence: "Tab"; enabled: !root.query && !root.settingsOpen; onActivated: root.tab = (root.tab + 1) % Math.max(1, root.tabs.length) }
        Shortcut { sequence: "Backtab"; enabled: !root.query && !root.settingsOpen; onActivated: root.tab = (root.tab - 1 + root.tabs.length) % Math.max(1, root.tabs.length) }
        Shortcut { sequence: "Ctrl+F"; onActivated: { root.settingsOpen = false; searchInput.forceActiveFocus() } }
        Shortcut { sequence: "Ctrl+,"; onActivated: root.settingsOpen = !root.settingsOpen }

        // ---- Fundo: a imagem do jogo, grande e desfocada ----
        Item {
            anchors.fill: parent
            Image {
                id: bgImg
                anchors.fill: parent
                source: root.game ? "file://" + (root.game.snap || root.game.titleImg || root.game.box) : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(480, 360)
                asynchronous: true
                visible: false
            }
            MultiEffect {
                anchors.fill: parent
                source: bgImg
                blurEnabled: true
                blur: 1.0
                blurMax: 64
                saturation: 0.55
                brightness: -0.12
                opacity: bgImg.status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 400 } }
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#2207080c" }
                    GradientStop { position: 0.55; color: "#6607080c" }
                    GradientStop { position: 1.0; color: "#f207080c" }
                }
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#a007080c" }
                    GradientStop { position: 0.6; color: "#0007080c" }
                }
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 32
            anchors.bottomMargin: 24
            spacing: 18

            // ---- Topo: título, abas, busca e configurações ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                Text {
                    text: I18n.t("Jogos")
                    color: "#ffffff"
                    font.family: ShellState.uiFont; font.pixelSize: 26; font.bold: true
                }
                Flickable {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    contentWidth: tabsRow.implicitWidth
                    clip: true
                    interactive: contentWidth > width
                    boundsBehavior: Flickable.StopAtBounds
                    Row {
                        id: tabsRow
                        spacing: 6
                        visible: !root.query
                        Repeater {
                            model: root.tabs
                            GamePill {
                                required property var modelData
                                required property int index
                                label: modelData.name
                                checked: root.tab === index
                                onClicked: { root.tab = index; list.forceActiveFocus() }
                            }
                        }
                    }
                    Text {
                        visible: !!root.query
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.games.length ? I18n.t("%1 resultados").arg(root.games.length) : I18n.t("Nenhum jogo com esse nome")
                        color: "#ccffffff"
                        font.family: ShellState.uiFont; font.pixelSize: 14
                    }
                }
                // busca
                Rectangle {
                    Layout.preferredWidth: searchInput.activeFocus || root.query ? 260 : 190
                    Behavior on Layout.preferredWidth { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    implicitHeight: 36
                    radius: 18
                    color: searchInput.activeFocus ? "#33ffffff" : "#1fffffff"
                    border.width: searchInput.activeFocus ? 1 : 0
                    border.color: "#59ffffff"
                    Text {
                        id: lupa
                        anchors.left: parent.left; anchors.leftMargin: 13
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰍉"
                        color: "#b3ffffff"
                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                    }
                    TextInput {
                        id: searchInput
                        anchors.left: lupa.right; anchors.leftMargin: 8
                        anchors.right: limpar.left; anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.query
                        onTextEdited: root.query = text
                        color: "#ffffff"
                        clip: true
                        selectByMouse: true
                        font.family: ShellState.uiFont; font.pixelSize: 14
                        Keys.onDownPressed: list.forceActiveFocus()
                        Keys.onReturnPressed: list.forceActiveFocus()
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !parent.text
                            text: I18n.t("Procurar jogo")
                            color: "#80ffffff"
                            font: parent.font
                        }
                    }
                    Text {
                        id: limpar
                        anchors.right: parent.right; anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !!root.query
                        text: "✕"
                        color: "#b3ffffff"
                        font.pixelSize: 13
                        MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: { root.query = ""; list.forceActiveFocus() } }
                    }
                }
                // configurações
                Rectangle {
                    implicitWidth: 36; implicitHeight: 36; radius: 18
                    color: root.settingsOpen ? "#ffffff" : gearArea.containsMouse ? "#33ffffff" : "#1fffffff"
                    Text {
                        anchors.centerIn: parent
                        text: "󰒓"
                        color: root.settingsOpen ? "#07080c" : "#ffffff"
                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 17
                    }
                    MouseArea { id: gearArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.settingsOpen = !root.settingsOpen }
                }
            }

            // ---- Destaque: o jogo escolhido ----
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 36

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignBottom
                    spacing: 10
                    Text {
                        text: root.game ? (root.game.console + (root.game.coreName ? "  ·  " + root.game.coreName : "")).toUpperCase() : ""
                        color: ShellState.accent
                        font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                        font.letterSpacing: 2.5
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.game?.title ?? (root.loading ? I18n.t("Carregando…")
                              : root.query ? I18n.t("Nada encontrado para “%1”").arg(root.query) : I18n.t("Nenhum jogo encontrado"))
                        color: "#ffffff"
                        wrapMode: Text.WordWrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        font.family: ShellState.uiFont; font.pixelSize: 44; font.bold: true
                        lineHeight: 1.05
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: !root.game && !root.loading && !root.query
                        text: I18n.t("Coloque os jogos numa pasta (ex.: Jogos/ROMs/PlayStation) e adicione a pasta nas configurações.")
                        color: "#ccffffff"
                        wrapMode: Text.WordWrap
                        font.family: ShellState.uiFont; font.pixelSize: 15
                    }
                    Text {
                        visible: !!root.game
                        text: root.game ? root.horas(root.game.runtime)
                              + (root.game.last ? "  ·  " + I18n.t("última vez %1").arg(root.quando(root.game.last)) : "") : ""
                        color: "#ccffffff"
                        font.family: ShellState.uiFont; font.pixelSize: 15
                    }
                    Item { implicitHeight: 6 }
                    Rectangle {
                        visible: !!root.game
                        readonly property bool missing: !!root.game && !root.game.core
                        implicitWidth: playRow.implicitWidth + 44
                        implicitHeight: 50
                        radius: 25
                        color: missing ? "#33ffffff" : playArea.containsMouse ? Qt.lighter(ShellState.accent, 1.12) : ShellState.accent
                        scale: playArea.pressed ? 0.96 : 1
                        Behavior on scale { NumberAnimation { duration: 120 } }
                        Row {
                            id: playRow
                            anchors.centerIn: parent
                            spacing: 10
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: parent.parent.missing ? "󰇚" : "▶"
                                color: parent.parent.missing ? "#ffffff" : ShellState.onAccent
                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: parent.parent.missing ? I18n.t("Instalar emulador") : I18n.t("Jogar")
                                color: parent.parent.missing ? "#ffffff" : ShellState.onAccent
                                font.family: ShellState.uiFont; font.pixelSize: 17; font.bold: true
                            }
                        }
                        MouseArea {
                            id: playArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.play(root.game)
                        }
                    }
                }

                // imagem do jogo, nítida, com cantos arredondados
                ClippingRectangle {
                    Layout.preferredWidth: Math.min(parent.width * 0.48, (parent.height - 10) * 4 / 3)
                    Layout.preferredHeight: Layout.preferredWidth * 3 / 4
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    visible: !!root.game && shot.source != ""
                    radius: 18
                    color: "#20ffffff"
                    Image {
                        id: shot
                        anchors.fill: parent
                        source: root.game && (root.game.snap || root.game.titleImg) ? "file://" + (root.game.snap || root.game.titleImg) : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(960, 720)
                        asynchronous: true
                        smooth: false             // pixel art fica nítida
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 250 } }
                    }
                    Rectangle { anchors.fill: parent; radius: 18; color: "transparent"; border.width: 1; border.color: "#26ffffff" }
                }
            }

            // ---- Fileira de capas ----
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(220, win.height * 0.36)
                orientation: ListView.Horizontal
                spacing: 18
                clip: false
                focus: true
                model: root.games
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: 24
                preferredHighlightEnd: width * 0.62
                highlightMoveDuration: 260
                boundsBehavior: Flickable.StopAtBounds
                Keys.onReturnPressed: root.play(root.game)
                Keys.onEnterPressed: root.play(root.game)
                Keys.onSpacePressed: root.play(root.game)
                // digitar uma letra começa a busca
                Keys.onPressed: ev => {
                    if (ev.text && /^[A-Za-z0-9À-ÿ]$/.test(ev.text) && !(ev.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                        root.query += ev.text
                        searchInput.forceActiveFocus()
                        searchInput.cursorPosition = searchInput.text.length
                        ev.accepted = true
                    }
                }
                WheelHandler {
                    onWheel: ev => {
                        const d = (ev.angleDelta.y || ev.angleDelta.x) > 0 ? -1 : 1
                        list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + d))
                    }
                }

                delegate: Item {
                    id: card
                    required property var modelData
                    required property int index
                    readonly property bool sel: ListView.isCurrentItem
                    readonly property real coverH: list.height - 40
                    height: list.height
                    width: Math.round(coverH * (cover.status === Image.Ready && cover.implicitHeight > 0
                                                ? Math.min(1.45, Math.max(0.62, cover.implicitWidth / cover.implicitHeight)) : 0.72))

                    Item {
                        id: coverBox
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 16
                        width: parent.width
                        height: card.coverH
                        scale: card.sel ? 1.0 : 0.88
                        opacity: card.sel ? 1 : coverArea.containsMouse ? 0.9 : 0.62
                        transformOrigin: Item.Bottom
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 200 } }

                        Rectangle {
                            anchors.fill: parent
                            anchors.topMargin: 10
                            anchors.leftMargin: 6; anchors.rightMargin: -6; anchors.bottomMargin: -10
                            radius: 14
                            color: "#000000"
                            opacity: card.sel ? 0.55 : 0.3
                        }
                        ClippingRectangle {
                            anchors.fill: parent
                            radius: 12
                            color: "#1d2030"
                            Image {
                                id: cover
                                anchors.fill: parent
                                source: card.modelData.box ? "file://" + card.modelData.box : ""
                                fillMode: Image.PreserveAspectCrop
                                sourceSize.height: 520
                                asynchronous: true
                            }
                            Text {
                                anchors.fill: parent
                                anchors.margins: 12
                                visible: cover.status !== Image.Ready
                                text: card.modelData.title
                                color: "#ffffff"
                                wrapMode: Text.WordWrap
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true
                            }
                            // console sem emulador: aviso no canto
                            Rectangle {
                                visible: !card.modelData.core
                                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8
                                width: 26; height: 26; radius: 13
                                color: "#cc000000"
                                Text { anchors.centerIn: parent; text: "󰇚"; color: "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                            }
                        }
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -5
                            radius: 16
                            color: "transparent"
                            border.width: 3
                            border.color: ShellState.accent
                            opacity: card.sel ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 180 } }
                        }
                        MouseArea {
                            id: coverArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { list.currentIndex = card.index; list.forceActiveFocus() }
                            onDoubleClicked: root.play(card.modelData)
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                // procurando jogos novos
                Row {
                    spacing: 8
                    visible: root.scanning
                    Text {
                        text: "󰑐"
                        color: "#b3ffffff"
                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13
                        RotationAnimation on rotation { running: root.scanning; loops: Animation.Infinite; from: 0; to: 360; duration: 900 }
                    }
                    Text { text: root.scanStep + "…"; color: "#b3ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12 }
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.padConnected
                          ? I18n.t("󰊴  ← →  escolher    ·    ✕  jogar    ·    ◯  voltar    ·    L1 R1  trocar de aba    ·    △  configurações")
                          : I18n.t("← →  escolher    ·    Enter  jogar    ·    digite para procurar    ·    Tab  trocar de aba")
                    color: "#73ffffff"
                    font.family: ShellState.uiFont; font.pixelSize: 12
                }
                Item { Layout.fillWidth: true }
            }
        }

        // ---- Aviso rápido ----
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 56
            visible: opacity > 0
            opacity: root.toast ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            implicitWidth: toastTxt.implicitWidth + 36
            implicitHeight: 42
            radius: 21
            color: "#ffffff"
            Text { id: toastTxt; anchors.centerIn: parent; text: root.toast; color: "#07080c"; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
        }

        // ---- Configurações (painel que entra pela direita) ----
        Rectangle {
            anchors.fill: parent
            color: "#80000000"
            visible: opacity > 0
            opacity: root.settingsOpen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            MouseArea { anchors.fill: parent; onClicked: root.settingsOpen = false }
        }
        Rectangle {
            id: panel
            width: Math.min(460, win.width - 40)
            height: parent.height
            x: root.settingsOpen ? parent.width - width : parent.width + 10
            Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            color: "#f2101218"
            border.width: 1
            border.color: "#1fffffff"
            MouseArea { anchors.fill: parent }   // não deixa o clique passar para trás

            Flickable {
                id: settingsFlick
                anchors.fill: parent
                anchors.margins: 26
                contentHeight: setCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: setCol
                    width: parent.width
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: I18n.t("Configurações"); color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true }
                        Text {
                            text: "✕"; color: "#b3ffffff"; font.pixelSize: 16
                            MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: root.settingsOpen = false }
                        }
                    }

                    // pastas
                    GameSection { text: I18n.t("PASTAS DE JOGOS") }
                    Repeater {
                        model: root.cfg.pastas
                        RowLayout {
                            required property string modelData
                            Layout.fillWidth: true
                            spacing: 10
                            Text { text: "󰉋"; color: "#b3ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
                            Text { Layout.fillWidth: true; text: parent.modelData; color: "#ffffff"; elide: Text.ElideMiddle; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            Text {
                                text: "✕"; color: "#8cffffff"; font.pixelSize: 13
                                visible: root.cfg.pastas.length > 1
                                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: root.set("pastas", root.cfg.pastas.filter(p => p !== parent.parent.modelData)) }
                            }
                        }
                    }
                    GamePill { label: "+  " + I18n.t("Adicionar pasta"); strong: true; onClicked: folderPicker.running = true }
                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("Dica: separe os jogos em subpastas com o nome do console (PlayStation, Mega Drive, GBA…). Cartuchos e arcade são reconhecidos mesmo sem isso.")
                        color: "#8cffffff"; wrapMode: Text.WordWrap
                        font.family: ShellState.uiFont; font.pixelSize: 12
                    }

                    // jogos novos
                    GameSection { text: I18n.t("JOGOS NOVOS") }
                    GameSwitch { label: I18n.t("Procurar jogos novos ao abrir"); hint: I18n.t("Descobre o console e já liga o emulador certo"); checked: !!root.cfg.procurarAoAbrir; onToggled: root.set("procurarAoAbrir", !root.cfg.procurarAoAbrir) }
                    GameSwitch { label: I18n.t("Baixar capas e imagens"); hint: I18n.t("Do acervo oficial da libretro"); checked: !!root.cfg.baixarImagens; onToggled: root.set("baixarImagens", !root.cfg.baixarImagens) }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        GamePill { label: root.scanning ? I18n.t("Procurando…") : I18n.t("Procurar agora"); strong: true; onClicked: root.scan() }
                        Text {
                            Layout.fillWidth: true
                            text: root.lastScan.quando ? I18n.t("Última busca: %1 · %2 novos").arg(root.lastScan.quando.slice(8, 10) + "/" + root.lastScan.quando.slice(5, 7) + " " + root.lastScan.quando.slice(11)).arg((root.lastScan.novos || []).length) : ""
                            color: "#8cffffff"; elide: Text.ElideRight
                            font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                    }
                    // arquivos que não deu para reconhecer
                    Text {
                        Layout.fillWidth: true
                        visible: (root.lastScan.naoReconhecidos || []).length > 0
                        text: (root.showUnknown ? "▾ " : "▸ ") + I18n.t("%1 arquivos não reconhecidos").arg((root.lastScan.naoReconhecidos || []).length)
                        color: "#e6c27a"
                        font.family: ShellState.uiFont; font.pixelSize: 13
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.showUnknown = !root.showUnknown }
                    }
                    Repeater {
                        model: root.showUnknown ? (root.lastScan.naoReconhecidos || []) : []
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            spacing: 0
                            Text { Layout.fillWidth: true; text: parent.modelData.arquivo; color: "#ffffff"; elide: Text.ElideMiddle; font.family: ShellState.uiFont; font.pixelSize: 12 }
                            Text { Layout.fillWidth: true; text: parent.modelData.motivo; color: "#8cffffff"; wrapMode: Text.WordWrap; font.family: ShellState.uiFont; font.pixelSize: 11 }
                        }
                    }

                    // ao jogar
                    GameSection { text: I18n.t("TELA") }
                    GameSwitch { label: I18n.t("Abrir os jogos em tela cheia"); checked: !!root.cfg.jogoTelaCheia; onToggled: root.set("jogoTelaCheia", !root.cfg.jogoTelaCheia) }
                    GameSwitch { label: I18n.t("Abrir a vitrine em tela cheia"); checked: !!root.cfg.appTelaCheia; onToggled: { root.set("appTelaCheia", !root.cfg.appTelaCheia); if (!root.cfg.appTelaCheia) fullscreenJob.running = true } }

                    // emuladores
                    GameSection { text: I18n.t("EMULADORES") }
                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("Cada console usa um núcleo do RetroArch. Os que faltam são baixados do servidor oficial da libretro.")
                        color: "#8cffffff"; wrapMode: Text.WordWrap
                        font.family: ShellState.uiFont; font.pixelSize: 12
                    }
                    Repeater {
                        model: root.plats.filter(p => p.games > 0 || p.installed.length > 0 || root.showOtherPlats)
                        ColumnLayout {
                            id: platRow
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.topMargin: 6
                            spacing: 6
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: platRow.modelData.name; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                                Text {
                                    Layout.fillWidth: true
                                    text: platRow.modelData.games === 1 ? I18n.t("1 jogo") : platRow.modelData.games ? I18n.t("%1 jogos").arg(platRow.modelData.games) : ""
                                    color: "#8cffffff"; font.family: ShellState.uiFont; font.pixelSize: 12
                                }
                            }
                            Flow {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                spacing: 6
                                Repeater {
                                    model: platRow.modelData.installed
                                    GamePill {
                                        required property var modelData
                                        label: modelData.name
                                        checked: platRow.modelData.current === modelData.id
                                        onClicked: root.set("nucleos." + platRow.modelData.id, modelData.id)
                                    }
                                }
                                GamePill {
                                    visible: !platRow.modelData.recommendedInstalled
                                    label: root.installing === platRow.modelData.recommended ? I18n.t("Baixando…")
                                           : "󰇚  " + I18n.t("Instalar %1").arg(platRow.modelData.recommendedName)
                                    strong: true
                                    onClicked: root.install(platRow.modelData.recommended)
                                }
                            }
                        }
                    }
                    Text {
                        Layout.topMargin: 6
                        text: (root.showOtherPlats ? "▾ " : "▸ ") + (root.showOtherPlats ? I18n.t("Mostrar só os consoles em uso") : I18n.t("Mostrar todos os consoles"))
                        color: "#b3ffffff"
                        font.family: ShellState.uiFont; font.pixelSize: 13
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.showOtherPlats = !root.showOtherPlats }
                    }
                    Item { implicitHeight: 20 }
                }
            }
        }
    }
}
