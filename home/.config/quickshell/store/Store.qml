// Orbe Loja (no estilo da Deepin Store): menu lateral com início, mais populares,
// categorias, meus apps e atualizações; início com banners, seções do Orbe e os
// mais instalados; página de cada app com capturas, estrelas e descrição. Busca no
// repositório do sistema, no AUR, no Flathub e em AppImage (AppImageHub ou link do GitHub). Instalar e remover abrem um terminal
// (você vê o que acontece e confirma a senha); quando termina, o botão vira "Abrir".
// Motor: hypr/scripts/orbe-store (dados do Flathub e estrelas do ODRS, com cache).
//   qs ipc call store toggle | search TEXTO | go PÁGINA ARG | app FONTE ID NOME
//   (páginas: home, ranking, category CATEGORIA, installed, updates)
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../services"
import "../kit"

Scope {
    id: root

    property bool shown: false
    property string page: "home"           // home | ranking | category | search | installed | updates | detail
    property string cat: ""                // categoria aberta (id do Flathub)
    property string from: "home"           // de onde a página do app foi aberta (para voltar)
    property string query: ""
    property string mineFilter: ""
    property var homeData: null
    property var list: []                  // mais populares, categoria, busca ou meus apps
    property bool loading: false
    property var detail: null              // app aberto
    property var info: null                // detalhes dele (capturas, descrição…)
    property var related: []
    property var busy: ({})                // id -> { kind, source, left }: esperando o terminal
    property var done: ({})                // id -> instalado? (depois do terminal)
    property int shot: -1                  // captura aberta em tela cheia
    readonly property string script: Paths.lib + "/orbe-store"
    readonly property string iconFont: "JetBrainsMono Nerd Font"

    function ic(c) { return String.fromCodePoint(c) }

    // Categorias (cores de propósito: cada categoria tem a sua)
    readonly property var cats: [
        { id: "Education",   name: I18n.t("Educação"),            icon: 0xF0474, color: "#3b82f6" },
        { id: "Office",      name: I18n.t("Escritório"),          icon: 0xF00D6, color: "#f59e0b" },
        { id: "Network",     name: I18n.t("Internet e conversa"), icon: 0xF059F, color: "#10b981" },
        { id: "AudioVideo",  name: I18n.t("Música e vídeo"),      icon: 0xF075A, color: "#ec4899" },
        { id: "Graphics",    name: I18n.t("Imagem e design"),     icon: 0xF03D8, color: "#8b5cf6" },
        { id: "Game",        name: I18n.t("Jogos"),               icon: 0xF02B4, color: "#ef4444" },
        { id: "Development", name: I18n.t("Programação"),         icon: 0xF0169, color: "#0ea5e9" },
        { id: "Science",     name: I18n.t("Ciência"),             icon: 0xF0093, color: "#14b8a6" },
        { id: "Utility",     name: I18n.t("Utilitários"),         icon: 0xF1064, color: "#64748b" }
    ]
    function catName(id) { return (cats.find(c => c.id === id) || { name: id }).name }

    // Comandos (`qs ipc call store …`): o IpcHandler fica no shell.qml, que carrega
    // este app só quando é aberto (common/AppSlot)
    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown }
        function search(text: string): void { root.shown = true; searchInput.text = text; root.doSearch(text) }
        function go(page: string, arg: string): void { root.shown = true; root.go(page, arg) }
        function app(source: string, id: string, name: string): void { root.shown = true; root.openDetail({ source: source, id: id, name: name }) }
    }
    onShownChanged: if (shown && !homeData) loadHome()

    // ---------------------------------------------------------------- dados
    component Fetch: Process {
        id: fetch
        property var then: null
        stdout: StdioCollector {
            onStreamFinished: {
                let r = null
                try { r = JSON.parse(text) } catch (e) {}
                if (fetch.then && r !== null) fetch.then(r)
            }
        }
        function get(args, cb) {
            if (running) running = false
            then = cb
            command = [root.script].concat(args)
            running = true
        }
    }
    Fetch { id: homeF }
    Fetch { id: listF }
    Fetch { id: infoF }
    Fetch { id: relF }
    Fetch { id: statF }

    function loadHome() { homeF.get(["home"], r => root.homeData = r) }
    function loadList(args) {
        list = []
        loading = true
        listF.get(args, r => { root.list = r; root.loading = false })
    }
    function go(p, extra) {
        detail = null
        page = p
        if (p === "home") { if (!homeData) loadHome() }
        else if (p === "ranking") loadList(["ranking"])
        else if (p === "category") { cat = extra; loadList(["category", extra]) }
        else if (p === "installed") { mineFilter = ""; loadList(["installed"]) }
        else if (p === "updates") { if (Updates.count < 0) Updates.check() }
    }
    function doSearch(t) {
        t = (t || "").trim()
        if (!t) return
        query = t
        detail = null
        page = "search"
        loadList(["search", t])
    }
    function openDetail(a) {
        if (page !== "detail") from = page
        detail = a
        info = null
        related = []
        shot = -1
        page = "detail"
        infoF.get(["info", a.source, a.id, a.name || a.id], r => {
            if (!root.detail || root.detail.id !== a.id) return
            root.info = r
            if (r.category)
                relF.get(["category", r.category], l => root.related = l.filter(x => x.id !== a.id && x.name !== a.name).slice(0, 6))
        })
    }
    function back() {
        detail = null
        page = from
    }

    // ---------------------------------------------------------------- instalar / remover
    function installed(a) { return !!a && (a.id in done ? done[a.id] : !!a.installed) }
    function act(kind, a) {
        Quickshell.execDetached([script, kind, a.source, a.id])
        const b = Object.assign({}, busy)
        b[a.id] = { kind: kind, source: a.source, left: 60 }        // confere por até ~3 min
        busy = b
        watch.start()
    }
    // Enquanto o terminal trabalha: pergunta ao motor se já instalou/removeu
    Timer {
        id: watch
        property int turn: 0
        interval: 3000
        repeat: true
        onTriggered: {
            const ids = Object.keys(root.busy)
            if (!ids.length) { stop(); return }
            const id = ids[turn++ % ids.length]
            const job = root.busy[id]
            statF.get(["status", job.source, id], r => {
                const ok = job.kind === "install" ? r.installed : !r.installed
                const b = Object.assign({}, root.busy)
                if (!b[id]) return
                if (ok || --b[id].left <= 0) {
                    delete b[id]
                    if (ok) {
                        const d = Object.assign({}, root.done)
                        d[id] = r.installed
                        root.done = d
                        if (root.page === "installed") root.loadList(["installed"])
                    }
                }
                root.busy = b
            })
        }
    }
    function launch(a) {
        const e = DesktopEntries.applications.values.find(x => x.id === a.icon || x.id.toLowerCase().includes(a.id.toLowerCase()))
        if (e) ShellState.launch(e.command, e.workingDirectory)
        else if (a.source === "flatpak") ShellState.launch(["flatpak", "run", a.id])
        else if (a.source === "appimage") ShellState.launch(["gtk-launch", "orbe-appimage-" + a.id])
    }

    // ---------------------------------------------------------------- formatação
    function sourceLabel(s) { return ({ repo: I18n.t("Repositório do sistema"), aur: "AUR", flatpak: "Flathub", appimage: "AppImage" })[s] ?? (s || "") }
    function iconOf(a) {
        if (!a) return ""
        const i = a.icon || ""
        if (i.startsWith("http")) return i
        if (i.startsWith("/")) return "file://" + i
        return Quickshell.iconPath(i || a.id, "package-x-generic")
    }
    function installsText(n) {
        if (!n) return ""
        const v = n >= 1000000 ? (n / 1000000).toFixed(1) + " " + I18n.t("mi") : n >= 1000 ? Math.round(n / 1000) + " " + I18n.t("mil") : String(n)
        return v + " " + I18n.t("instalações no mês")
    }

    // ================================================================ janela
    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Loja")
        implicitWidth: 1240
        implicitHeight: 820
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false
        Shortcut {
            sequence: "Escape"
            onActivated: root.shot >= 0 ? root.shot = -1 : root.page === "detail" ? root.back() : root.shown = false
        }
        Shortcut { sequence: "Ctrl+F"; onActivated: searchInput.forceActiveFocus() }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ------------------------------------------------ menu lateral
            Rectangle {   // painel flutuante no estilo do macOS
                Layout.fillHeight: true
                Layout.preferredWidth: 228
                Layout.margins: 8
                Layout.rightMargin: 0
                radius: ShellState.rLg
                color: Qt.alpha(ShellState.fg, ShellState.light ? 0.035 : 0.045)
                border.width: 1
                border.color: Qt.alpha(ShellState.fg, 0.07)
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    anchors.topMargin: 12
                    spacing: 1
                    RowLayout {
                        visible: false   // macOS: sem título na lateral
                        Layout.leftMargin: 4
                        Layout.bottomMargin: 12
                        spacing: 10
                        Rectangle {
                            implicitWidth: 34; implicitHeight: 34; radius: ShellState.rSm
                            color: ShellState.accent
                            Text { anchors.centerIn: parent; text: root.ic(0xF003B); color: ShellState.onAccent; font.family: root.iconFont; font.pixelSize: 18 }
                        }
                        Text { text: I18n.t("Loja"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 21; font.bold: true }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 10
                        implicitHeight: 30; radius: 8
                        color: Qt.alpha(ShellState.fg, 0.07)
                        border.width: searchInput.activeFocus ? 2 : 0
                        border.color: Qt.alpha(ShellState.accent, 0.6)
                        Text { x: 9; anchors.verticalCenter: parent.verticalCenter; text: root.ic(0xF0349); color: ShellState.textFaint; font.family: root.iconFont; font.pixelSize: 15 }
                        TextInput {
                            id: searchInput
                            anchors.fill: parent; anchors.leftMargin: 36; anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            color: ShellState.fg
                            font.family: ShellState.uiFont; font.pixelSize: 13
                            clip: true
                            onAccepted: root.doSearch(text)
                            Text { anchors.verticalCenter: parent.verticalCenter; visible: !parent.text; text: I18n.t("Buscar apps"); color: ShellState.textFaint; font: parent.font }
                        }
                    }
                    Nav { icon: 0xF02DC; text: I18n.t("Início"); selected: root.page === "home" || (root.page === "detail" && root.from === "home"); onClicked: root.go("home") }
                    Nav { icon: 0xF0538; text: I18n.t("Mais populares"); selected: root.page === "ranking" || (root.page === "detail" && root.from === "ranking"); onClicked: root.go("ranking") }
                    Text {
                        Layout.topMargin: 16; Layout.bottomMargin: 4; Layout.leftMargin: 12
                        text: I18n.t("Categorias")
                        color: ShellState.textFaint
                        font.family: ShellState.uiFont; font.pixelSize: 12; font.weight: Font.DemiBold
                    }
                    Repeater {
                        model: root.cats
                        Nav {
                            required property var modelData
                            icon: modelData.icon
                            text: modelData.name
                            selected: (root.page === "category" || (root.page === "detail" && root.from === "category")) && root.cat === modelData.id
                            onClicked: root.go("category", modelData.id)
                        }
                    }
                    Item { Layout.fillHeight: true }
                    Nav { icon: 0xF01DA; text: I18n.t("Meus apps"); selected: root.page === "installed" || (root.page === "detail" && root.from === "installed"); onClicked: root.go("installed") }
                    Nav { icon: 0xF06B0; text: I18n.t("Atualizações"); badge: Math.max(0, Updates.count); selected: root.page === "updates"; onClicked: root.go("updates") }
                }
            }

            // ------------------------------------------------ conteúdo
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                // As listas continuam carregadas atrás da página do app (voltar mantém a rolagem)
                Loader {
                    anchors.fill: parent
                    active: root.page === "home" || (root.page === "detail" && root.from === "home")
                    visible: root.page === "home"
                    sourceComponent: homePage
                }
                Loader {
                    anchors.fill: parent
                    readonly property var pages: ["ranking", "search", "installed"]
                    active: pages.includes(root.page) || (root.page === "detail" && pages.includes(root.from))
                    visible: pages.includes(root.page)
                    sourceComponent: listPage
                }
                Loader {
                    anchors.fill: parent
                    active: root.page === "category" || (root.page === "detail" && root.from === "category")
                    visible: root.page === "category"
                    sourceComponent: categoryPage
                }
                Loader { anchors.fill: parent; active: root.page === "updates"; sourceComponent: updatesPage }
                Loader { anchors.fill: parent; active: root.page === "detail"; sourceComponent: detailPage }
            }
        }

        // ------------------------------------------------ captura em tela cheia
        Rectangle {
            id: viewer
            anchors.fill: parent
            visible: root.shot >= 0
            color: Qt.alpha(ShellState.bg, 0.96)
            readonly property var shots: root.info?.shotsBig?.length ? root.info.shotsBig : (root.info?.screens ?? [])
            MouseArea { anchors.fill: parent; onClicked: root.shot = -1 }
            Image {
                anchors.centerIn: parent
                width: parent.width - 180; height: parent.height - 120
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                source: root.shot >= 0 ? (viewer.shots[root.shot] ?? "") : ""
            }
            RoundBtn { anchors.left: parent.left; anchors.leftMargin: 30; anchors.verticalCenter: parent.verticalCenter; icon: 0xF0141; visible: root.shot > 0; onClicked: root.shot-- }
            RoundBtn { anchors.right: parent.right; anchors.rightMargin: 30; anchors.verticalCenter: parent.verticalCenter; icon: 0xF0142; visible: root.shot < viewer.shots.length - 1; onClicked: root.shot++ }
            RoundBtn { anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 24; icon: 0xF0156; onClicked: root.shot = -1 }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 26
                text: (root.shot + 1) + " / " + viewer.shots.length
                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
            }
        }
    }

    // ================================================================ páginas
    Component {
        id: homePage
        Flickable {
            id: hf
            contentHeight: hcol.implicitHeight + 56
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            readonly property int cols: Math.max(2, Math.floor((width - 56 + 14) / 320))
            Text {
                anchors.centerIn: parent
                visible: !root.homeData
                text: I18n.t("Carregando a loja…")
                color: ShellState.textFaint
                font.family: ShellState.uiFont; font.pixelSize: 15
            }
            ColumnLayout {
                id: hcol
                visible: !!root.homeData
                x: 28; y: 24
                width: hf.width - 56
                spacing: 18

                Banner { Layout.fillWidth: true; banners: root.homeData?.banners ?? [] }

                SectionTitle { Layout.topMargin: 12; text: I18n.t("Categorias") }
                GridLayout {
                    Layout.fillWidth: true
                    columns: Math.max(3, Math.floor(hcol.width / 190))
                    columnSpacing: 12; rowSpacing: 12
                    Repeater {
                        model: root.cats
                        CatTile { required property var modelData; Layout.fillWidth: true; cat: modelData }
                    }
                }

                Repeater {
                    model: root.homeData?.sections ?? []
                    ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.topMargin: 12
                        spacing: 14
                        SectionTitle { text: modelData.category }
                        TileGrid { apps: modelData.apps; cols: hf.cols }
                    }
                }

                SectionTitle { Layout.topMargin: 12; text: I18n.t("Mais populares"); link: I18n.t("Ver ranking completo"); onLinkClicked: root.go("ranking") }
                GridLayout {
                    Layout.fillWidth: true
                    columns: hcol.width > 900 ? 2 : 1
                    columnSpacing: 14; rowSpacing: 2
                    Repeater {
                        model: root.homeData?.popular ?? []
                        RankRow { required property var modelData; required property int index; Layout.fillWidth: true; app: modelData; rank: index + 1 }
                    }
                }

                SectionTitle { Layout.topMargin: 12; text: I18n.t("Em alta"); visible: (root.homeData?.trending ?? []).length > 0 }
                TileGrid { apps: root.homeData?.trending ?? []; cols: hf.cols }

                SectionTitle { Layout.topMargin: 12; text: I18n.t("Novidades"); visible: (root.homeData?.new ?? []).length > 0 }
                TileGrid { apps: root.homeData?.new ?? []; cols: hf.cols }
            }
        }
    }

    Component {
        id: listPage
        ListView {
            id: lv
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            topMargin: 24; bottomMargin: 24
            spacing: 2
            model: root.page === "installed" && root.mineFilter
                ? root.list.filter(a => a.name.toLowerCase().includes(root.mineFilter.toLowerCase()))
                : root.list
            header: ColumnLayout {
                x: 28
                width: lv.width - 56
                spacing: 4
                Text {
                    text: root.page === "ranking" ? I18n.t("Mais populares")
                        : root.page === "installed" ? I18n.t("Meus apps")
                        : I18n.t("Resultados para") + " “" + root.query + "”"
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 26; font.bold: true
                }
                Text {
                    text: root.page === "ranking" ? I18n.t("Os apps mais instalados no Flathub no último mês")
                        : root.page === "installed" ? root.list.length + " " + I18n.t("apps instalados por você")
                        : I18n.t("No repositório do sistema, no AUR, no Flathub e em AppImage")
                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                }
                Rectangle {
                    visible: root.page === "installed"
                    Layout.topMargin: 10
                    Layout.preferredWidth: 320
                    implicitHeight: 36; radius: ShellState.rSm
                    color: ShellState.s1
                    TextInput {
                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                        clip: true
                        onTextChanged: root.mineFilter = text
                        Text { anchors.verticalCenter: parent.verticalCenter; visible: !parent.text; text: I18n.t("Filtrar meus apps"); color: ShellState.textFaint; font: parent.font }
                    }
                }
                Item { implicitHeight: 14 }
            }
            delegate: RankRow {
                required property var modelData
                required property int index
                x: 28
                width: lv.width - 56
                app: modelData
                rank: root.page === "ranking" ? index + 1 : 0
                mine: root.page === "installed"
            }
            Text {
                anchors.centerIn: parent
                visible: lv.count === 0
                text: root.loading ? I18n.t("Procurando…") : root.page === "search" ? I18n.t("Nada encontrado") : ""
                color: ShellState.textFaint
                font.family: ShellState.uiFont; font.pixelSize: 15
            }
        }
    }

    Component {
        id: categoryPage
        GridView {
            id: gv
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            readonly property int cols: Math.max(2, Math.floor((width - 56 + 14) / 320))
            leftMargin: 28; rightMargin: 28; topMargin: 24; bottomMargin: 24
            cellWidth: (width - 56) / cols
            cellHeight: 126
            model: root.list
            header: ColumnLayout {
                width: gv.width - 56
                spacing: 4
                RowLayout {
                    spacing: 14
                    Rectangle {
                        readonly property var c: root.cats.find(x => x.id === root.cat)
                        implicitWidth: 46; implicitHeight: 46; radius: ShellState.rMd
                        color: c ? c.color : ShellState.accent
                        Text { anchors.centerIn: parent; text: root.ic(parent.c ? parent.c.icon : 0xF003B); color: "#ffffff"; font.family: root.iconFont; font.pixelSize: 24 }
                    }
                    ColumnLayout {
                        spacing: 2
                        Text { text: root.catName(root.cat); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 26; font.bold: true }
                        Text { text: root.list.length + " " + I18n.t("apps do Flathub"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13 }
                    }
                }
                Item { implicitHeight: 18 }
            }
            delegate: Item {
                required property var modelData
                width: gv.cellWidth; height: gv.cellHeight
                AppTile { anchors.fill: parent; anchors.rightMargin: 14; anchors.bottomMargin: 14; app: modelData }
            }
            Text {
                anchors.centerIn: parent
                visible: gv.count === 0
                text: root.loading ? I18n.t("Carregando…") : I18n.t("Sem conexão com o Flathub")
                color: ShellState.textFaint
                font.family: ShellState.uiFont; font.pixelSize: 15
            }
        }
    }

    Component {
        id: updatesPage
        ColumnLayout {
            spacing: 14
            Item { Layout.fillHeight: true }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.ic(Updates.count > 0 || Updates.updating ? 0xF06B0 : 0xF012C)
                color: Updates.count > 0 ? ShellState.accent : ShellState.green
                font.family: root.iconFont; font.pixelSize: 58
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Updates.updating ? I18n.t("Atualizando no terminal…") : Updates.checking ? I18n.t("Conferindo…")
                    : Updates.count > 0 ? Updates.count + " " + I18n.t("atualizações disponíveis") : I18n.t("Tudo em dia")
                color: ShellState.fg
                font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: I18n.t("Repositório, AUR e Flathub de uma vez. Antes, um ponto de restauração é criado sozinho.")
                color: ShellState.textDim
                font.family: ShellState.uiFont; font.pixelSize: 13
            }
            Pill {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                visible: Updates.count > 0 && !Updates.updating
                text: I18n.t("Atualizar tudo")
                primary: true
                onClicked: Updates.run()
            }
            Item { Layout.fillHeight: true }
        }
    }

    Component {
        id: detailPage
        Rectangle {
            color: ShellState.bg
            readonly property var a: root.detail
            readonly property var inf: root.info
            readonly property color brand: inf?.color ? inf.color : ShellState.accent
            Flickable {
                id: df
                anchors.fill: parent
                contentHeight: dcol.implicitHeight + 60
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ColumnLayout {
                    id: dcol
                    x: 28; y: 20
                    width: df.width - 56
                    spacing: 22

                    Pill { icon: 0xF004D; text: I18n.t("Voltar"); onClicked: root.back() }

                    // ---- cabeçalho
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: head.implicitHeight + 52
                        radius: ShellState.rXl
                        color: ShellState.s0
                        Rectangle {
                            anchors.fill: parent
                            radius: ShellState.rXl
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: Qt.alpha(brand, 0.38) }
                                GradientStop { position: 0.75; color: Qt.alpha(brand, 0.0) }
                            }
                        }
                        RowLayout {
                            id: head
                            x: 26; y: 26
                            width: parent.width - 52
                            spacing: 24
                            AppIcon { app: a; size: 112; Layout.preferredWidth: 112; Layout.preferredHeight: 112 }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: a?.name ?? ""; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 30; font.bold: true }
                                Text {
                                    Layout.fillWidth: true; elide: Text.ElideRight
                                    text: inf?.summary || a?.desc || ""
                                    color: ShellState.fgSoft; font.family: ShellState.uiFont; font.pixelSize: 15
                                }
                                Stars { value: inf?.rating ?? a?.rating ?? 0; count: inf?.ratingCount ?? a?.ratingCount ?? 0; visible: count > 0 }
                                Flow {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    spacing: 8
                                    Chip { text: root.sourceLabel(a?.source) }
                                    Chip { visible: !!inf?.dev; text: inf?.dev ?? "" }
                                    Chip { visible: !!inf?.version; text: "v" + (inf?.version ?? "") }
                                    Chip { visible: !!inf?.size; text: inf?.size ?? "" }
                                }
                            }
                            ColumnLayout {
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 10
                                InstallBtn { app: a; large: true; Layout.preferredWidth: 150 }
                                Pill {
                                    Layout.preferredWidth: 150
                                    visible: root.installed(a) && !(a?.id in root.busy)
                                    danger: true
                                    text: I18n.t("Remover")
                                    onClicked: root.act("remove", a)
                                }
                            }
                        }
                    }
                    Text {
                        visible: inf === null
                        text: I18n.t("Carregando detalhes…")
                        color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 13
                    }

                    // ---- capturas
                    SectionTitle { visible: (inf?.screens ?? []).length > 0; text: I18n.t("Capturas de tela") }
                    ListView {
                        id: shots
                        visible: (inf?.screens ?? []).length > 0
                        Layout.fillWidth: true
                        implicitHeight: 300
                        orientation: ListView.Horizontal
                        spacing: 14
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: inf?.screens ?? []
                        // roda do mouse rola para o lado
                        WheelHandler {
                            onWheel: e => shots.contentX = Math.max(0, Math.min(shots.contentWidth - shots.width,
                                         shots.contentX - (e.angleDelta.y || e.angleDelta.x)))
                        }
                        delegate: ClippingRectangle {
                            required property string modelData
                            required property int index
                            width: 534; height: 300; radius: ShellState.rMd
                            color: ShellState.s1
                            Image {
                                anchors.fill: parent
                                source: modelData
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize.width: 752
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.shot = index }
                        }
                    }

                    // ---- descrição
                    SectionTitle { visible: !!(inf?.descHtml || inf?.summary); text: I18n.t("Sobre o app") }
                    Item {
                        id: descBox
                        visible: !!(inf?.descHtml || inf?.summary)
                        property bool open: false
                        Layout.fillWidth: true
                        implicitHeight: open ? desc.implicitHeight : Math.min(desc.implicitHeight, 150)
                        clip: true
                        Text {
                            id: desc
                            width: parent.width
                            wrapMode: Text.WordWrap
                            textFormat: inf?.descHtml ? Text.RichText : Text.PlainText
                            text: inf?.descHtml || inf?.summary || ""
                            color: ShellState.fgSoft
                            font.family: ShellState.uiFont; font.pixelSize: 14
                            lineHeight: 1.3
                        }
                    }
                    Text {
                        visible: descBox.visible && desc.implicitHeight > 150
                        text: descBox.open ? I18n.t("Mostrar menos") : I18n.t("Mostrar mais")
                        color: ShellState.accent
                        font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: descBox.open = !descBox.open }
                    }

                    // ---- informações
                    SectionTitle { visible: inf !== null; text: I18n.t("Informações") }
                    GridLayout {
                        visible: inf !== null
                        Layout.fillWidth: true
                        columns: dcol.width > 760 ? 3 : 2
                        columnSpacing: 14; rowSpacing: 14
                        Repeater {
                            model: [
                                [I18n.t("Versão"), inf?.version ?? ""],
                                [I18n.t("Tamanho"), inf?.size ?? ""],
                                [I18n.t("Licença"), inf?.license ?? ""],
                                [I18n.t("Desenvolvedor"), inf?.dev ?? ""],
                                [I18n.t("Fonte"), root.sourceLabel(a?.source)],
                                [I18n.t("Site"), inf?.url ?? ""]
                            ].filter(x => x[1])
                            Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: infoCol.implicitHeight + 24
                                radius: ShellState.rMd
                                color: ShellState.s0
                                ColumnLayout {
                                    id: infoCol
                                    x: 14; y: 12
                                    width: parent.width - 28
                                    spacing: 3
                                    Text { text: modelData[0]; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: modelData[1]
                                        color: modelData[0] === I18n.t("Site") ? ShellState.accent : ShellState.fg
                                        font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true
                                        MouseArea {
                                            anchors.fill: parent
                                            enabled: modelData[0] === I18n.t("Site")
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: Qt.openUrlExternally(modelData[1])
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---- parecidos
                    SectionTitle { visible: root.related.length > 0; text: I18n.t("Você também pode gostar") }
                    TileGrid { apps: root.related; cols: Math.max(2, Math.floor((dcol.width + 14) / 320)) }
                }
            }
        }
    }

    // ================================================================ peças
    component Nav: Rectangle {
        id: nv
        property int icon: 0
        property string text
        property bool selected: false
        property int badge: 0
        signal clicked()
        Layout.fillWidth: true
        implicitHeight: 30
        radius: 8
        color: selected ? Qt.alpha(ShellState.fg, ShellState.light ? 0.10 : 0.12) : nvArea.containsMouse ? Qt.alpha(ShellState.fg, 0.05) : "transparent"
        Behavior on color { ColorAnimation { duration: Kit.durFast } }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8; anchors.rightMargin: 8
            spacing: 9
            Text {
                Layout.preferredWidth: 20
                horizontalAlignment: Text.AlignHCenter
                text: root.ic(nv.icon)
                color: "#0a84ff"
                font.family: root.iconFont; font.pixelSize: 15
            }
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: nv.text
                color: ShellState.fg
                font.family: ShellState.uiFont; font.pixelSize: 13; font.weight: nv.selected ? Font.Medium : Font.Normal
            }
            Rectangle {
                visible: nv.badge > 0
                implicitWidth: Math.max(20, badgeText.implicitWidth + 12); implicitHeight: 20; radius: 10
                color: ShellState.red
                Text { id: badgeText; anchors.centerIn: parent; text: nv.badge; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
            }
        }
        MouseArea { id: nvArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: nv.clicked() }
    }

    component SectionTitle: RowLayout {
        id: stt
        property string text
        property string link: ""
        signal linkClicked()
        Layout.fillWidth: true
        Text { text: stt.text; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 19; font.bold: true }
        Item { Layout.fillWidth: true }
        Text {
            visible: stt.link !== ""
            text: stt.link + "  " + root.ic(0xF0142)
            color: ShellState.accent
            font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: stt.linkClicked() }
        }
    }

    component TileGrid: GridLayout {
        id: tg
        property var apps: []
        property int cols: 3
        Layout.fillWidth: true
        columns: cols
        columnSpacing: 14; rowSpacing: 14
        Repeater {
            model: tg.apps
            AppTile { required property var modelData; Layout.fillWidth: true; Layout.preferredWidth: 1; app: modelData }
        }
    }

    component AppIcon: Image {
        property var app
        property int size: 48
        width: size; height: size
        source: root.iconOf(app)
        sourceSize: Qt.size(128, 128)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true; mipmap: true
        onStatusChanged: if (status === Image.Error) source = Quickshell.iconPath("package-x-generic")
    }

    component Stars: Row {
        id: st
        property real value: 0
        property int count: 0
        property bool small: false
        spacing: 1
        Repeater {
            model: 5
            Text {
                required property int index
                readonly property real f: st.value - index
                anchors.verticalCenter: parent.verticalCenter
                text: root.ic(f >= 0.75 ? 0xF04CE : f >= 0.25 ? 0xF04D0 : 0xF04D2)
                color: ShellState.yellow
                font.family: root.iconFont; font.pixelSize: st.small ? 12 : 17
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: 6
            text: st.value.toFixed(1) + (st.small ? "" : "   ·   " + st.count + " " + I18n.t("avaliações"))
            color: ShellState.textDim
            font.family: ShellState.uiFont; font.pixelSize: st.small ? 11 : 13
        }
    }

    component AppTile: Rectangle {
        id: t
        property var app
        implicitHeight: 112
        radius: ShellState.rLg
        color: tArea.containsMouse ? ShellState.s1 : ShellState.s0
        Behavior on color { ColorAnimation { duration: Kit.durFast } }
        MouseArea { id: tArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openDetail(t.app) }
        AppIcon { id: tIcon; x: 16; anchors.verticalCenter: parent.verticalCenter; app: t.app; size: 60 }
        ColumnLayout {
            anchors.left: tIcon.right; anchors.leftMargin: 14
            anchors.right: parent.right; anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Text { Layout.fillWidth: true; elide: Text.ElideRight; text: t.app?.name ?? ""; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
            Text { Layout.fillWidth: true; elide: Text.ElideRight; text: t.app?.desc ?? ""; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 8
                Stars { value: t.app?.rating ?? 0; count: t.app?.ratingCount ?? 0; small: true; visible: count > 0 }
                Item { Layout.fillWidth: true }
                InstallBtn { app: t.app; small: true }
            }
        }
    }

    component RankRow: Rectangle {
        id: rr
        property var app
        property int rank: 0          // 0 = sem número
        property bool mine: false      // meus apps: abrir e remover
        implicitHeight: 78
        radius: ShellState.rMd
        color: rrArea.containsMouse ? ShellState.s1 : "transparent"
        MouseArea { id: rrArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openDetail(rr.app) }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12; anchors.rightMargin: 14
            spacing: 14
            Text {
                visible: rr.rank > 0
                Layout.preferredWidth: 32
                horizontalAlignment: Text.AlignHCenter
                text: rr.rank
                color: rr.rank <= 3 ? ShellState.accent : ShellState.textFaint
                font.family: ShellState.uiFont; font.pixelSize: rr.rank <= 3 ? 24 : 18; font.bold: true
            }
            AppIcon { app: rr.app; size: 52; Layout.preferredWidth: 52; Layout.preferredHeight: 52 }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: rr.app?.name ?? ""; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                Text { Layout.fillWidth: true; elide: Text.ElideRight; visible: text !== ""; text: rr.app?.desc ?? ""; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                RowLayout {
                    spacing: 12
                    Stars { value: rr.app?.rating ?? 0; count: rr.app?.ratingCount ?? 0; small: true; visible: count > 0 }
                    Text { visible: text !== ""; text: root.installsText(rr.app?.installs ?? 0); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                    Text { text: root.sourceLabel(rr.app?.source); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                }
            }
            InstallBtn { app: rr.app; small: true; visible: !rr.mine }
            Pill { visible: rr.mine && !(rr.app?.id in root.busy); small: true; text: I18n.t("Abrir"); onClicked: root.launch(rr.app) }
            Pill { visible: rr.mine; small: true; danger: true; text: rr.app?.id in root.busy ? I18n.t("Removendo…") : I18n.t("Remover"); onClicked: if (!(rr.app.id in root.busy)) root.act("remove", rr.app) }
        }
    }

    component InstallBtn: Rectangle {
        id: ib
        property var app
        property bool small: false
        property bool large: false
        readonly property bool inst: root.installed(app)
        readonly property var job: app ? root.busy[app.id] : undefined
        implicitWidth: ibText.implicitWidth + (small ? 28 : 44)
        implicitHeight: small ? 30 : large ? 44 : 38
        radius: height / 2
        color: job ? ShellState.s3
             : inst ? (ibArea.containsMouse ? ShellState.s4 : ShellState.s2)
             : (ibArea.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent)
        Behavior on color { ColorAnimation { duration: Kit.durFast } }
        Text {
            id: ibText
            anchors.centerIn: parent
            text: ib.job ? (ib.job.kind === "install" ? I18n.t("Instalando…") : I18n.t("Removendo…"))
                : ib.inst ? I18n.t("Abrir") : I18n.t("Instalar")
            color: !ib.job && !ib.inst ? ShellState.onAccent : ShellState.fg
            font.family: ShellState.uiFont; font.pixelSize: ib.small ? 12 : ib.large ? 15 : 13; font.bold: true
        }
        MouseArea {
            id: ibArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: !ib.job
            cursorShape: Qt.PointingHandCursor
            onClicked: ib.inst ? root.launch(ib.app) : root.act("install", ib.app)
        }
    }

    component Pill: Rectangle {
        id: pl
        property string text
        property int icon: 0
        property bool primary: false
        property bool danger: false
        property bool small: false
        signal clicked()
        implicitWidth: plRow.implicitWidth + (small ? 26 : 34)
        implicitHeight: small ? 30 : 38
        radius: height / 2
        color: danger ? (plArea.containsMouse ? Qt.alpha(ShellState.red, 0.3) : Qt.alpha(ShellState.red, 0.16))
             : primary ? (plArea.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent)
             : (plArea.containsMouse ? ShellState.s3 : ShellState.s1)
        Row {
            id: plRow
            anchors.centerIn: parent
            spacing: 8
            Text { visible: pl.icon !== 0; anchors.verticalCenter: parent.verticalCenter; text: pl.icon ? root.ic(pl.icon) : ""; color: pl.danger ? ShellState.red : pl.primary ? ShellState.onAccent : ShellState.fg; font.family: root.iconFont; font.pixelSize: 15 }
            Text { anchors.verticalCenter: parent.verticalCenter; text: pl.text; color: pl.danger ? ShellState.red : pl.primary ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: pl.small ? 12 : 13; font.bold: true }
        }
        MouseArea { id: plArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pl.clicked() }
    }

    component Chip: Rectangle {
        property string text
        implicitWidth: chipText.implicitWidth + 20; implicitHeight: 26; radius: 13
        color: ShellState.s2
        Text { id: chipText; anchors.centerIn: parent; text: parent.text; color: ShellState.fgSoft; font.family: ShellState.uiFont; font.pixelSize: 12 }
    }

    component RoundBtn: Rectangle {
        id: rb
        property int icon
        signal clicked()
        width: 48; height: 48; radius: 24
        color: rbArea.containsMouse ? ShellState.s3 : ShellState.s1
        Text { anchors.centerIn: parent; text: root.ic(rb.icon); color: ShellState.fg; font.family: root.iconFont; font.pixelSize: 22 }
        MouseArea { id: rbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: rb.clicked() }
    }

    component CatTile: Rectangle {
        id: ct
        property var cat
        implicitHeight: 88
        radius: ShellState.rLg
        gradient: Gradient {
            GradientStop { position: 0; color: ct.cat.color }
            GradientStop { position: 1; color: Qt.darker(ct.cat.color, 1.35) }
        }
        scale: ctArea.containsMouse ? 1.03 : 1
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Text { x: 16; y: 14; text: root.ic(ct.cat.icon); color: "#ffffff"; font.family: root.iconFont; font.pixelSize: 26 }
        Text { x: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 12; width: parent.width - 32; elide: Text.ElideRight; text: ct.cat.name; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
        MouseArea { id: ctArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.go("category", ct.cat.id) }
    }

    // Banner da página inicial: troca sozinho; cores do app (sobre a captura, texto claro ou escuro)
    component Banner: ClippingRectangle {
        id: bn
        property var banners: []
        property int cur: 0
        Layout.preferredHeight: 300
        radius: ShellState.rXl
        color: ShellState.s1
        HoverHandler { id: bnHover }
        Timer {
            interval: 6500
            repeat: true
            running: bn.banners.length > 1 && root.shown && root.page === "home" && !bnHover.hovered
            onTriggered: bn.cur = (bn.cur + 1) % bn.banners.length
        }
        Repeater {
            model: bn.banners
            Item {
                id: slide
                required property var modelData
                required property int index
                anchors.fill: parent
                opacity: index === bn.cur ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 450 } }
                readonly property color base: modelData.color ? modelData.color : ShellState.s3
                readonly property color ink: ShellState.luminance(base) > 0.55 ? "#16161a" : "#ffffff"
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: slide.base }
                        GradientStop { position: 1; color: Qt.darker(slide.base, 1.6) }
                    }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.openDetail(slide.modelData) }
                ClippingRectangle {
                    visible: !!slide.modelData.shot
                    anchors.right: parent.right; anchors.rightMargin: 40
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(parent.width * 0.48, 470)
                    height: width * 9 / 16
                    radius: ShellState.rMd
                    color: Qt.alpha("#000000", 0.2)
                    Image {
                        anchors.fill: parent
                        source: slide.modelData.shot
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 752
                    }
                }
                ColumnLayout {
                    anchors.left: parent.left; anchors.leftMargin: 66
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * 0.42
                    spacing: 10
                    Rectangle {
                        implicitWidth: tag.implicitWidth + 20; implicitHeight: 24; radius: 12
                        color: Qt.alpha(slide.ink, 0.16)
                        Text { id: tag; anchors.centerIn: parent; text: I18n.t("Destaque do Orbe"); color: slide.ink; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
                    }
                    RowLayout {
                        spacing: 14
                        AppIcon { app: slide.modelData; size: 58; Layout.preferredWidth: 58; Layout.preferredHeight: 58 }
                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: slide.modelData.name; color: slide.ink; font.family: ShellState.uiFont; font.pixelSize: 32; font.bold: true }
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                        text: slide.modelData.desc
                        color: Qt.alpha(slide.ink, 0.85)
                        font.family: ShellState.uiFont; font.pixelSize: 15
                    }
                    Row {
                        visible: (slide.modelData.ratingCount ?? 0) > 0
                        spacing: 1
                        Repeater {
                            model: 5
                            Text {
                                required property int index
                                readonly property real f: (slide.modelData.rating ?? 0) - index
                                text: root.ic(f >= 0.75 ? 0xF04CE : f >= 0.25 ? 0xF04D0 : 0xF04D2)
                                color: ShellState.yellow
                                font.family: root.iconFont; font.pixelSize: 16
                            }
                        }
                        Text { leftPadding: 6; text: (slide.modelData.rating ?? 0).toFixed(1); color: Qt.alpha(slide.ink, 0.8); font.family: ShellState.uiFont; font.pixelSize: 13 }
                    }
                    RowLayout {
                        Layout.topMargin: 6
                        spacing: 10
                        InstallBtn { app: slide.modelData; large: true }
                        Rectangle {
                            implicitWidth: more.implicitWidth + 36; implicitHeight: 32; radius: 9
                            color: moreArea.containsMouse ? Qt.alpha(slide.ink, 0.22) : Qt.alpha(slide.ink, 0.12)
                            Text { id: more; anchors.centerIn: parent; text: I18n.t("Ver detalhes"); color: slide.ink; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                            MouseArea { id: moreArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openDetail(slide.modelData) }
                        }
                    }
                }
            }
        }
        // setas e bolinhas
        RoundBtn {
            anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
            visible: bnHover.hovered && bn.banners.length > 1
            width: 38; height: 38; icon: 0xF0141
            onClicked: bn.cur = (bn.cur - 1 + bn.banners.length) % bn.banners.length
        }
        RoundBtn {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            visible: bnHover.hovered && bn.banners.length > 1
            width: 38; height: 38; icon: 0xF0142
            onClicked: bn.cur = (bn.cur + 1) % bn.banners.length
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 14
            spacing: 6
            Repeater {
                model: bn.banners.length
                Rectangle {
                    required property int index
                    width: index === bn.cur ? 24 : 8; height: 8; radius: 4
                    color: Qt.alpha("#ffffff", index === bn.cur ? 0.95 : 0.45)
                    Behavior on width { NumberAnimation { duration: 220 } }
                    MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: bn.cur = parent.index }
                }
            }
        }
    }
}
