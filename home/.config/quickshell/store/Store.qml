// Orbe Loja: destaques por categoria (aulas, escritório, criação…), busca no
// repositório do sistema, no AUR e no Flathub, os apps instalados e as
// atualizações. Instalar e remover abrem um terminal (você vê o que acontece
// e confirma a senha se precisar); quando termina, a loja se atualiza sozinha.
// Motor: hypr/scripts/orbe-store.
//   qs ipc call store toggle | search TEXTO
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Scope {
    id: root

    property bool shown: false
    property string tab: "featured"        // featured | search | installed | updates
    property string query: ""
    property var featured: []
    property var results: []
    property var installed: []
    property bool loading: false
    property var detail: null              // app aberto
    property var detailInfo: null
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-store"

    // Comandos (`qs ipc call store …`): o IpcHandler fica no shell.qml, que carrega
    // este app só quando é aberto (common/AppSlot)
    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown }
        function search(text: string): void { root.shown = true; search.text = text; root.doSearch() }
    }
    onShownChanged: if (shown) { load(["featured"], r => root.featured = r); if (tab === "installed") loadInstalled() }

    // Uma consulta de cada vez (a mais nova vale)
    Process {
        id: q
        property var then: null
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false
                let r = null
                try { r = JSON.parse(text) } catch (e) {}
                if (q.then && r !== null) q.then(r)
            }
        }
    }
    function load(args, then) {
        if (q.running) q.running = false
        q.then = then
        q.command = [script].concat(args)
        loading = true
        q.running = true
    }
    function doSearch() {
        const t = search.text.trim()
        if (!t) { tab = "featured"; return }
        query = t; tab = "search"; results = []
        load(["search", t], r => root.results = r)
    }
    function loadInstalled() { tab = "installed"; load(["installed"], r => root.installed = r) }
    function openDetail(a) {
        detail = a; detailInfo = null
        infoProc.command = [script, "info", a.source, a.id]
        infoProc.running = true
    }
    Process {
        id: infoProc
        stdout: StdioCollector { onStreamFinished: { try { root.detailInfo = JSON.parse(text) } catch (e) {} } }
    }
    function act(kind, a) {
        Quickshell.execDetached([script, kind, a.source, a.id])
        watch.left = 40          // confere por até ~2 min se terminou
        watch.restart()
    }
    // Depois de instalar/remover no terminal: atualiza os botões
    Timer {
        id: watch
        property int left: 0
        interval: 3000; repeat: true
        onTriggered: {
            if (--left <= 0) stop()
            if (root.tab === "featured") root.load(["featured"], r => root.featured = r)
            else if (root.tab === "installed") root.load(["installed"], r => root.installed = r)
            else if (root.tab === "search") root.load(["search", root.query], r => root.results = r)
        }
    }
    function sourceLabel(s) { return ({ repo: I18n.t("Repositório"), aur: "AUR", flatpak: "Flathub" })[s] ?? s }
    function iconOf(a) {
        if (a.icon && a.icon.startsWith("/")) return "file://" + a.icon
        return Quickshell.iconPath(a.icon || a.id, "package-x-generic")
    }
    function launch(a) {
        const e = DesktopEntries.applications.values.find(x => x.id === a.icon || x.id.toLowerCase().includes(a.id.toLowerCase()))
        if (e) ShellState.launch(e.command, e.workingDirectory)
        else if (a.source === "flatpak") ShellState.launch(["flatpak", "run", a.id])
    }

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Loja")
        implicitWidth: 1100
        implicitHeight: 720
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false
        Shortcut { sequence: "Escape"; onActivated: root.detail ? root.detail = null : root.shown = false }
        Shortcut { sequence: "Ctrl+F"; onActivated: search.forceActiveFocus() }

        readonly property int cols: Math.max(1, Math.floor((width - 44) / 300))

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 16

            // ---- Topo ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { text: I18n.t("Loja"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 24; font.bold: true }
                Item { implicitWidth: 6 }
                Tab { text: I18n.t("Destaques"); selected: root.tab === "featured"; onClicked: { root.tab = "featured"; search.text = "" } }
                Tab { text: I18n.t("Instalados"); selected: root.tab === "installed"; onClicked: root.loadInstalled() }
                Tab {
                    text: I18n.t("Atualizações") + (Updates.count > 0 ? "  " + Updates.count : "")
                    selected: root.tab === "updates"
                    onClicked: { root.tab = "updates"; if (Updates.count < 0) Updates.check() }
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.preferredWidth: Math.min(360, win.width * 0.32)
                    implicitHeight: 38; radius: 19
                    color: ShellState.s1
                    Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
                    TextInput {
                        id: search
                        anchors.fill: parent; anchors.leftMargin: 38; anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                        clip: true
                        onAccepted: root.doSearch()
                        Text { anchors.verticalCenter: parent.verticalCenter; visible: !search.text; text: I18n.t("Buscar apps (Enter)"); color: ShellState.textFaint; font: search.font }
                    }
                }
            }

            // ================= Destaques =================
            Flickable {
                visible: root.tab === "featured"
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: featCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: featCol
                    width: parent.width
                    spacing: 22
                    Repeater {
                        model: root.featured
                        Column {
                            required property var modelData
                            width: featCol.width
                            spacing: 10
                            Text { text: modelData.category; color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                            Grid {
                                columns: win.cols
                                columnSpacing: 10; rowSpacing: 10
                                Repeater {
                                    model: modelData.apps
                                    AppCard { required property var modelData; app: modelData; width: (featCol.width - 10 * (win.cols - 1)) / win.cols }
                                }
                            }
                        }
                    }
                }
            }

            // ================= Busca e instalados =================
            ListView {
                visible: root.tab === "search" || root.tab === "installed"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: root.tab === "search" ? root.results : root.installed
                boundsBehavior: Flickable.StopAtBounds
                delegate: AppRow { required property var modelData; app: modelData; width: ListView.view.width }
                Text {
                    anchors.centerIn: parent
                    visible: parent.count === 0
                    text: root.loading ? I18n.t("Procurando…") : root.tab === "search" ? I18n.t("Nada encontrado") : ""
                    color: ShellState.textFaint
                    font.family: ShellState.uiFont; font.pixelSize: 14
                }
            }

            // ================= Atualizações =================
            ColumnLayout {
                visible: root.tab === "updates"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14
                Item { Layout.fillHeight: true }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Updates.updating ? "󰚰" : Updates.count > 0 ? "󰚰" : "󰄬"
                    color: Updates.count > 0 ? ShellState.accent : ShellState.green
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 54
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Updates.updating ? I18n.t("Atualizando no terminal…") : Updates.checking ? I18n.t("Conferindo…")
                        : Updates.count > 0 ? Updates.count + " " + I18n.t("atualizações disponíveis") : I18n.t("Tudo em dia")
                    color: ShellState.fg
                    font.family: ShellState.uiFont; font.pixelSize: 20; font.bold: true
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: I18n.t("Repositório, AUR e Flathub de uma vez. Antes, um ponto de restauração é criado sozinho.")
                    color: ShellState.textDim
                    font.family: ShellState.uiFont; font.pixelSize: 13
                }
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    visible: Updates.count > 0 && !Updates.updating
                    implicitWidth: upText.implicitWidth + 36; implicitHeight: 42; radius: 21
                    color: upArea.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent
                    Text { id: upText; anchors.centerIn: parent; text: I18n.t("Atualizar tudo"); color: ShellState.onAccent; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                    MouseArea { id: upArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Updates.run() }
                }
                Item { Layout.fillHeight: true }
            }
        }

        // ---- Detalhes do app ----
        Rectangle {
            anchors.fill: parent
            visible: root.detail !== null
            color: "#cc000000"
            MouseArea { anchors.fill: parent; onClicked: root.detail = null }
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(560, parent.width - 60)
                height: dCol.implicitHeight + 48
                radius: 26
                color: ShellState.s1
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    id: dCol
                    x: 24; y: 24
                    width: parent.width - 48
                    spacing: 12
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 16
                        Image { source: root.detail ? root.iconOf(root.detail) : ""; sourceSize: Qt.size(128, 128); Layout.preferredWidth: 64; Layout.preferredHeight: 64 }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text { text: root.detail?.name ?? ""; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true }
                            Text { text: root.sourceLabel(root.detail?.source) + (root.detailInfo?.version ? "  ·  " + root.detailInfo.version : ""); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: root.detail?.desc || root.detailInfo?.desc || ""
                        color: ShellState.fgSoft
                        font.family: ShellState.uiFont; font.pixelSize: 14
                    }
                    Repeater {
                        model: [
                            [I18n.t("Tamanho"), root.detailInfo?.size ?? ""],
                            [I18n.t("Licença"), root.detailInfo?.license ?? ""],
                            [I18n.t("Site"), root.detailInfo?.url ?? ""]
                        ].filter(x => x[1])
                        RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            Text { text: modelData[0]; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12; Layout.preferredWidth: 90 }
                            Text { Layout.fillWidth: true; elide: Text.ElideRight; text: modelData[1]; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
                        }
                    }
                    Text { visible: root.detailInfo === null; text: I18n.t("Carregando detalhes…"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Item { Layout.fillWidth: true }
                        Btn { text: I18n.t("Fechar"); onClicked: root.detail = null }
                        Btn { visible: root.detail?.installed ?? false; text: I18n.t("Abrir"); onClicked: { root.launch(root.detail); root.detail = null } }
                        Btn {
                            primary: !(root.detail?.installed ?? false)
                            danger: root.detail?.installed ?? false
                            text: root.detail?.installed ? I18n.t("Remover") : I18n.t("Instalar")
                            onClicked: { root.act(root.detail.installed ? "remove" : "install", root.detail); root.detail = null }
                        }
                    }
                }
            }
        }
    }

    // ---- Cartão dos destaques ----
    component AppCard: Rectangle {
        id: ac
        property var app
        height: 92; radius: 20
        color: acArea.containsMouse ? ShellState.s1 : ShellState.s0
        MouseArea { id: acArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openDetail(ac.app) }
        Image {
            id: acIcon
            x: 16; anchors.verticalCenter: parent.verticalCenter
            width: 48; height: 48
            source: root.iconOf(ac.app)
            sourceSize: Qt.size(96, 96)
            asynchronous: true
        }
        Column {
            anchors.left: acIcon.right; anchors.leftMargin: 14
            anchors.right: acBtn.left; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Text { width: parent.width; elide: Text.ElideRight; text: ac.app.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
            Text { width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; text: ac.app.desc; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11 }
        }
        Btn {
            id: acBtn
            anchors.right: parent.right; anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            small: true
            primary: !ac.app.installed
            text: ac.app.installed ? I18n.t("Abrir") : I18n.t("Instalar")
            onClicked: ac.app.installed ? root.launch(ac.app) : root.act("install", ac.app)
        }
    }
    // ---- Linha da busca / instalados ----
    component AppRow: Rectangle {
        id: ar
        property var app
        height: 60; radius: 16
        color: arArea.containsMouse ? ShellState.s1 : "transparent"
        MouseArea { id: arArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openDetail(ar.app) }
        Image {
            id: arIcon
            x: 14; anchors.verticalCenter: parent.verticalCenter
            width: 36; height: 36
            source: root.iconOf(ar.app)
            sourceSize: Qt.size(72, 72)
            asynchronous: true
        }
        Column {
            anchors.left: arIcon.right; anchors.leftMargin: 14
            anchors.right: arBadge.left; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text { width: parent.width; elide: Text.ElideRight; text: ar.app.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
            Text { width: parent.width; elide: Text.ElideRight; visible: text !== ""; text: ar.app.desc ?? ""; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
        }
        Text {
            id: arBadge
            anchors.right: arBtn.left; anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: root.sourceLabel(ar.app.source)
            color: ShellState.textFaint
            font.family: ShellState.uiFont; font.pixelSize: 11
        }
        Btn {
            id: arBtn
            anchors.right: parent.right; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            small: true
            primary: !ar.app.installed
            danger: ar.app.installed && root.tab === "installed"
            text: !ar.app.installed ? I18n.t("Instalar") : root.tab === "installed" ? I18n.t("Remover") : I18n.t("Instalado")
            onClicked: !ar.app.installed ? root.act("install", ar.app) : root.tab === "installed" ? root.act("remove", ar.app) : root.launch(ar.app)
        }
    }
    component Btn: Rectangle {
        id: b
        property string text
        property bool primary: false
        property bool danger: false
        property bool small: false
        signal clicked()
        implicitWidth: bText.implicitWidth + (small ? 26 : 34); implicitHeight: small ? 32 : 40; radius: height / 2
        width: implicitWidth; height: implicitHeight
        color: danger ? (bArea.containsMouse ? ShellState.red : ShellState.red)
             : primary ? (bArea.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent)
             : (bArea.containsMouse ? "#2c2c2e" : "#1c1c1e")
        Text { id: bText; anchors.centerIn: parent; text: b.text; color: b.primary && !b.danger ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: b.small ? 12 : 13; font.bold: true }
        MouseArea { id: bArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
    component Tab: Rectangle {
        id: tb
        property string text
        property bool selected: false
        signal clicked()
        implicitWidth: tbText.implicitWidth + 28; implicitHeight: 32; radius: 16
        color: selected ? ShellState.accent : tbArea.containsMouse ? ShellState.s3 : ShellState.s1
        Text { id: tbText; anchors.centerIn: parent; text: tb.text; color: tb.selected ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: tb.selected }
        MouseArea { id: tbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tb.clicked() }
    }
}
