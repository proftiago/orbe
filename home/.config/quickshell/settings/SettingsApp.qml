// App de Configurações do Hyprland (inspirado no HyprMod), com a cara da
// barra: preto, minimalista, estilo Android. Abre com
// `qs ipc call settings open` (botão no menu rápido e atalho no lançador).
//
// Tudo muda na hora e fica salvo no ~/.config/hypr/modules/settings.lua
// (gerado; os outros módulos ficam intactos). Os atalhos são editados no
// binds.lua. Ctrl+Z desfaz, Ctrl+F busca. O trabalho pesado fica no
// ~/.config/hypr/scripts/hyprsettings.py.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"
import "../theme"

Scope {
    id: app
    property bool open: false
    // Referência para passar adiante: `app: app` dentro de um filho que também
    // tem uma propriedade `app` apontaria para ela mesma
    readonly property var appRef: app

    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/hyprsettings.py"
    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"

    IpcHandler {
        target: "settings"
        function open(): void { app.open = true }
        function toggle(): void { app.open = !app.open }
        // `qs ipc call settings openPage about` (ids: connections, look, fonts, …)
        function openPage(id: string): void { app.page = id; app.open = true }
        // Abre a página já numa ação (ex.: `openPageAction printers add` = procurar impressoras)
        function openPageAction(id: string, action: string): void { app.pageAction = action; app.page = id; app.open = true }
        // Rola a página aberta (capturas de tela e testes)
        function scroll(y: int): void { content.contentY = Math.max(0, Math.min(y, content.contentHeight - content.height)) }
        // Chamado pelo Esc do submapa de gravação de atalho
        function cancelCapture(): void { if (bindsLoader.item) bindsLoader.item.stopCapture() }
    }

    // ---------- Dados ----------
    property var sections: []
    property bool railSearch: false        // busca aberta no topo (lateral estreita)
    property string pageAction: ""     // ação pedida ao abrir a página (a página consome e limpa)
    property string page: "connections"
    property string query: ""
    onOpenChanged: if (open) { reload(); loadCursors() }

    function reload() { schemaJob.running = true }
    Process {
        id: schemaJob
        command: ["python3", app.script, "schema"]
        stdout: StdioCollector {
            onStreamFinished: { try { app.sections = JSON.parse(text) } catch (e) { app.showToast(I18n.t("Não consegui ler as opções")) } }
        }
    }
    readonly property var allOptions: {
        const out = []
        for (const s of sections) for (const g of (s.groups ?? [])) for (const o of g.options)
            out.push(Object.assign({ section: s.title, group: g.title }, o))
        return out
    }
    function plain(t) { return (t ?? "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase() }
    readonly property var searchResults: {
        const q = plain(query.trim())
        if (!q) return []
        return allOptions.filter(o => plain(o.label + " " + o.group + " " + o.section).includes(q))
    }

    // Texto do valor
    function fmt(o, v) {
        if (v === undefined || v === null) return ""
        switch (o.type) {
        case "alpha": return Math.round(v / 255 * 100) + "%"
        case "float": return o.unit === "%" ? Math.round(v * 100) + "%" : o.unit === "×" ? v.toFixed(1) + "×" : v.toFixed(2)
        default:      return v + (o.unit ? (o.unit === "/s" ? "/s" : " " + o.unit) : "")
        }
    }
    function choiceLabel(o) {
        const c = (o.choices ?? []).find(c => String(c[0]) === String(o.value))
        return c ? c[1] : String(o.value || I18n.t("Padrão"))
    }

    // Atualiza o valor mostrado sem esperar o script
    function patchLocal(key, value, custom) {
        const s2 = JSON.parse(JSON.stringify(sections))
        for (const s of s2) for (const g of (s.groups ?? [])) for (const o of g.options)
            if (o.key === key) { o.value = value; o.custom = custom }
        sections = s2
    }

    // ---------- Mudanças (fila agrupada) + desfazer ----------
    property var pending: ({})
    property var undoStack: []
    property string lastKey: ""
    property real lastTime: 0

    function setOption(o, value) {
        // Um arraste contínuo vira uma entrada só no desfazer
        const now = Date.now()
        if (!(o.key === lastKey && now - lastTime < 1500))
            undoStack = undoStack.concat([{ type: "option", key: o.key, old: o.value, wasCustom: o.custom, label: o.label }])
        lastKey = o.key; lastTime = now
        patchLocal(o.key, value, true)
        const p = Object.assign({}, pending); p[o.key] = value; pending = p
        flush.restart()
    }
    Timer {
        id: flush
        interval: 120
        onTriggered: {
            if (setJob.running) { restart(); return }
            if (!Object.keys(app.pending).length) return
            setJob.relayout = "input:kb_layout" in app.pending
            setJob.command = ["python3", app.script, "set-many", JSON.stringify(app.pending)]
            app.pending = {}
            setJob.running = true
        }
    }
    Process {
        id: setJob
        property bool relayout: false
        stderr: StdioCollector { onStreamFinished: if (text.trim()) app.showToast(text.trim()) }
        onExited: code => { if (code !== 0 || relayout) app.reload() }
    }
    function resetOption(key) {
        lastKey = ""
        resetJob.command = ["python3", app.script, "reset", key]
        resetJob.running = true
    }
    Process { id: resetJob; onExited: app.reload() }

    function undo() {
        if (!undoStack.length) return
        const u = undoStack[undoStack.length - 1]
        undoStack = undoStack.slice(0, -1)
        lastKey = ""
        if (u.type === "option") {
            if (!u.wasCustom) { resetOption(u.key); showToast(I18n.t("Desfeito: ") + u.label); return }
            patchLocal(u.key, u.old, true)
            const p = Object.assign({}, pending); p[u.key] = u.old; pending = p
            flush.restart()
        } else if (u.type === "bind") {
            bindJob.command = ["python3", app.script, "bind-set", String(u.line), u.text, u.old]
            bindJob.after = () => { if (bindsLoader.item) bindsLoader.item.reload() }
            bindJob.running = true
        } else if (u.type === "cursor") {
            applyCursor(u.theme, u.size, false)
        }
        showToast(I18n.t("Desfeito: ") + u.label)
    }

    // Atalhos (chamado pela página)
    function setBind(b, combo, after) {
        bindJob.command = ["python3", app.script, "bind-set", String(b.line), b.text, combo]
        bindJob.after = after
        bindJob.pendingUndo = { type: "bind", line: b.line, old: b.combo, label: b.label }
        bindJob.running = true
    }
    Process {
        id: bindJob
        property var after: null
        property var pendingUndo: null
        stdout: StdioCollector {
            id: bindOut
            onStreamFinished: {
                try {
                    const r = JSON.parse(text)
                    if (bindJob.pendingUndo) {
                        app.undoStack = app.undoStack.concat([Object.assign({ text: r.text }, bindJob.pendingUndo)])
                        app.showToast(bindJob.pendingUndo.label + ": " + r.combo)
                    }
                } catch (e) {}
                bindJob.pendingUndo = null
            }
        }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) app.showToast(text.trim()) }
        onExited: if (after) after()
    }

    // Cursor
    property var cursorInfo: ({ themes: [], current: "", size: 24 })
    function loadCursors() { cursorJob.running = true }
    Process {
        id: cursorJob
        command: ["python3", app.script, "cursors"]
        stdout: StdioCollector { onStreamFinished: { try { app.cursorInfo = JSON.parse(text) } catch (e) {} } }
    }
    function applyCursor(theme, size, withUndo) {
        if (withUndo !== false)
            undoStack = undoStack.concat([{ type: "cursor", theme: cursorInfo.current, size: cursorInfo.size, label: "Cursor" }])
        cursorInfo = { themes: cursorInfo.themes, current: theme, size: size }
        cursorSet.command = ["python3", app.script, "cursor-set", theme, String(size)]
        cursorSet.running = true
    }
    Process { id: cursorSet }

    // Aviso na parte de baixo
    property string toast: ""
    function showToast(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 4000; onTriggered: app.toast = "" }

    // ---------- Janela ----------
    FloatingWindow {
        id: win
        visible: app.open
        onVisibleChanged: if (!visible) { app.open = false; if (bindsLoader.item) bindsLoader.item.stopCapture() }
        title: I18n.t("Orbe Configurações")
        implicitWidth: 980
        implicitHeight: 700
        color: ShellState.bg

        Item {
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => {
                if (e.modifiers & Qt.ControlModifier && e.key === Qt.Key_Z) { app.undo(); e.accepted = true }
                else if (e.modifiers & Qt.ControlModifier && e.key === Qt.Key_F) {
                    if (side.rail) { app.railSearch = true; railSearchInput.forceActiveFocus() } else searchInput.forceActiveFocus()
                    e.accepted = true
                }
                else if (e.key === Qt.Key_Escape && app.query) { searchInput.text = ""; app.query = ""; app.railSearch = false; e.accepted = true }
            }

            RowLayout {
                anchors.fill: parent
                spacing: 0

                // ---- Barra lateral ----
                // Larga: grupos com nomes. Estreita (meia tela): só ícones, nome ao passar o mouse.
                ColumnLayout {
                    id: side
                    readonly property bool rail: win.width < 820
                    Layout.preferredWidth: rail ? 52 : win.width >= 1000 ? 240 : 210
                    Layout.maximumWidth: rail ? 52 : win.width >= 1000 ? 240 : 210
                    Layout.fillWidth: false
                    Layout.fillHeight: true
                    Layout.topMargin: 18; Layout.bottomMargin: 18
                    Layout.leftMargin: rail ? 10 : 16; Layout.rightMargin: rail ? 4 : 12
                    spacing: 4

                    Text {
                        visible: !side.rail
                        Layout.leftMargin: 10
                        Layout.bottomMargin: 8
                        text: I18n.t("Configurações")
                        color: ShellState.fg
                        font.family: app.font; font.pixelSize: 20; font.bold: true
                    }
                    // Busca (na lateral estreita, vira um botão que abre a busca no topo da página)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 8
                        implicitHeight: 38; radius: 19
                        color: side.rail && searchBtn.containsMouse ? ShellState.s2 : ShellState.s1
                        Text {
                            x: side.rail ? (parent.width - width) / 2 : 14; anchors.verticalCenter: parent.verticalCenter
                            text: "󰍉"
                            color: ShellState.textFaint
                            font.family: app.iconFont; font.pixelSize: 16
                        }
                        TextInput {
                            id: searchInput
                            visible: !side.rail
                            anchors.fill: parent
                            anchors.leftMargin: 38; anchors.rightMargin: 14
                            verticalAlignment: TextInput.AlignVCenter
                            color: ShellState.fg
                            font.family: app.font; font.pixelSize: 13
                            clip: true
                            onTextChanged: if (app.query !== text) app.query = text
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !searchInput.text
                                text: I18n.t("Buscar")
                                color: ShellState.textFaint
                                font: searchInput.font
                            }
                        }
                        MouseArea {
                            id: searchBtn
                            visible: side.rail
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { app.railSearch = true; railSearchInput.forceActiveFocus() }
                        }
                    }
                    // Páginas: rola quando a janela é baixa (desfazer/salvo ficam embaixo)
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    ListView {
                        id: nav
                        anchors.fill: parent
                        clip: true
                        spacing: 2
                        boundsBehavior: Flickable.StopAtBounds
                        model: [
                            { header: I18n.t("Personalização") },
                            { id: "look", title: I18n.t("Aparência"), icon: "󰏘" },
                            { id: "lockscreen", title: I18n.t("Tela de bloqueio"), icon: "󰌾" },
                            { id: "fonts", title: I18n.t("Fontes"), icon: "󰛖" },
                            { header: I18n.t("Sistema") },
                            { id: "connections", title: I18n.t("Conexões"), icon: "󰌘" },
                            { id: "monitors", title: I18n.t("Monitores"), icon: "󰍹" },
                            { id: "input", title: I18n.t("Teclado e mouse"), icon: "󰌌" },
                            { id: "printers", title: I18n.t("Impressoras"), icon: "󰐪" },
                            { id: "camera", title: I18n.t("Câmera"), icon: "󰄀" },
                            { header: I18n.t("Apps e dados") },
                            { id: "apps", title: "Apps", icon: "󰀻" },
                            { id: "storage", title: I18n.t("Armazenamento"), icon: "󰋊" },
                            { id: "binds", title: I18n.t("Atalhos"), icon: "󰌓" },
                            { id: "snippets", title: I18n.t("Textos rápidos"), icon: "󰅌" },
                            { id: "screentime", title: I18n.t("Tempo de uso"), icon: "󱎫" },
                            { header: I18n.t("Geral") },
                            { id: "language", title: I18n.t("Idioma"), icon: "󰗊" },
                            { id: "time", title: I18n.t("Data e hora"), icon: "󰥔" },
                            { id: "privacy", title: I18n.t("Privacidade"), icon: "󰒃" },
                            { id: "doctor", title: I18n.t("Diagnóstico"), icon: "󰓙" },
                            { id: "about", title: I18n.t("Sobre"), icon: "󰋼" }
                        ]
                        delegate: Item {
                            id: navItem
                            required property var modelData
                            required property int index
                            readonly property bool isHeader: modelData.header !== undefined
                            readonly property bool sel: !isHeader && !app.query && app.page === modelData.id
                            width: nav.width
                            // Títulos dos grupos: na lateral estreita viram um risquinho
                            height: isHeader ? (side.rail ? (index === 0 ? 0 : 14) : (index === 0 ? 22 : 34)) : 36
                            Text {
                                visible: navItem.isHeader && !side.rail
                                x: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 5
                                text: navItem.modelData.header ?? ""
                                color: ShellState.textFaint
                                font.family: app.font; font.pixelSize: 11; font.bold: true
                            }
                            Rectangle {
                                visible: navItem.isHeader && side.rail && navItem.index > 0
                                anchors.centerIn: parent
                                width: 16; height: 1; color: ShellState.s4
                            }
                            Rectangle {
                                visible: !navItem.isHeader
                                anchors.fill: parent
                                radius: 18
                                color: navItem.sel ? ShellState.accent : navArea.containsMouse ? ShellState.s1 : "transparent"
                                Behavior on color { ColorAnimation { duration: 150 } }
                                Text {
                                    id: navIcon
                                    x: side.rail ? (parent.width - width) / 2 : 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: navItem.modelData.icon ?? ""
                                    color: navItem.sel ? ShellState.onAccent : ShellState.fg
                                    font.family: app.iconFont; font.pixelSize: 17
                                }
                                Text {
                                    visible: !side.rail
                                    anchors.left: navIcon.right; anchors.leftMargin: 11
                                    anchors.right: parent.right; anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: navItem.modelData.title ?? ""
                                    elide: Text.ElideRight
                                    color: navItem.sel ? ShellState.onAccent : ShellState.fg
                                    font.family: app.font; font.pixelSize: 13; font.bold: navItem.sel
                                }
                                MouseArea {
                                    id: navArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { app.page = navItem.modelData.id; searchInput.text = ""; app.query = ""; app.railSearch = false }
                                }
                            }
                            // Nome ao passar o mouse (lateral estreita)
                            Rectangle {
                                visible: side.rail && !navItem.isHeader && navArea.containsMouse
                                x: parent.width + 8; anchors.verticalCenter: parent.verticalCenter
                                width: tipT.implicitWidth + 18; height: 28; radius: 14
                                color: ShellState.s4; z: 100
                                Text { id: tipT; anchors.centerIn: parent; text: navItem.modelData.title ?? ""; color: ShellState.fg; font.family: app.font; font.pixelSize: 12 }
                            }
                        }
                    }
                    // Degradê embaixo quando ainda há páginas para rolar
                    Rectangle {
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 30
                        visible: !nav.atYEnd
                        gradient: Gradient {
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 1; color: ShellState.bg }
                        }
                    }
                    }
                    // Desfazer
                    Rectangle {
                        Layout.fillWidth: true
                        visible: app.undoStack.length > 0
                        implicitHeight: 38; radius: 19
                        color: undoArea.containsMouse ? ShellState.s2 : ShellState.s1
                        Row {
                            anchors.centerIn: parent
                            spacing: 8
                            Text { text: "󰕌"; color: ShellState.fg; font.family: app.iconFont; font.pixelSize: 16; anchors.verticalCenter: parent.verticalCenter }
                            Text { visible: !side.rail; text: I18n.t("Desfazer  (Ctrl+Z)"); color: ShellState.fg; font.family: app.font; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea { id: undoArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.undo() }
                    }
                    Text {
                        Layout.leftMargin: side.rail ? 0 : 10
                        Layout.alignment: side.rail ? Qt.AlignHCenter : Qt.AlignLeft
                        Layout.topMargin: 8
                        text: side.rail ? "󰄬" : I18n.t("󰄬  Salvo automaticamente")
                        color: ShellState.textFaint
                        font.family: app.font; font.pixelSize: 11
                    }
                }

                // ---- Conteúdo ----
                Flickable {
                    id: content
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: pageCol.implicitHeight + 60
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: pageCol
                        x: 12; y: 22
                        width: content.width - 40
                        spacing: 14

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            Text {
                                Layout.leftMargin: 8
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: app.query ? I18n.t("Resultados para “") + app.query + "”"
                                : ({ connections: I18n.t("Conexões"), look: I18n.t("Aparência"), fonts: I18n.t("Fontes"), input: I18n.t("Teclado, mouse e touchpad"), monitors: I18n.t("Monitores"),
                                     binds: I18n.t("Atalhos de teclado"), apps: "Apps", storage: I18n.t("Armazenamento"),
                                     language: I18n.t("Idioma e região"), time: I18n.t("Data e hora"), about: I18n.t("Sobre"), screentime: I18n.t("Tempo de uso"), doctor: I18n.t("Diagnóstico"), privacy: I18n.t("Privacidade"), camera: I18n.t("Câmera"), snippets: I18n.t("Textos rápidos"), lockscreen: I18n.t("Tela de bloqueio"), printers: I18n.t("Impressoras") })[app.page]
                                color: ShellState.fg
                                font.family: app.font; font.pixelSize: 22; font.bold: true
                            }
                            // Busca no topo quando a lateral é só de ícones
                            Rectangle {
                                visible: side.rail && (app.railSearch || app.query !== "")
                                Layout.preferredWidth: 200
                                implicitHeight: 34; radius: 17
                                color: ShellState.s1
                                TextInput {
                                    id: railSearchInput
                                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: ShellState.fg; font.family: app.font; font.pixelSize: 13
                                    clip: true
                                    text: app.query
                                    onTextChanged: if (app.query !== text) app.query = text
                                    Keys.onEscapePressed: { app.query = ""; app.railSearch = false }
                                    Text { anchors.verticalCenter: parent.verticalCenter; visible: !railSearchInput.text; text: I18n.t("Buscar"); color: ShellState.textFaint; font: railSearchInput.font }
                                }
                            }
                        }

                        // Estilo do sistema (na Aparência): Orbe (ilha) ou Mac (barra de menu + dock)
                        ColumnLayout {
                            visible: !app.query && app.page === "look"
                            Layout.fillWidth: true
                            spacing: 8
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: 8; Layout.rightMargin: 8
                                Text { text: I18n.t("Estilo do sistema"); color: ShellState.accent; font.family: app.font; font.pixelSize: 13; font.bold: true; Layout.fillWidth: true }
                                Text { text: I18n.t("Super + T: também no menu de temas"); color: ShellState.textFaint; font.family: app.font; font.pixelSize: 11 }
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: layoutRow.implicitHeight + 32
                                radius: 24
                                color: ShellState.s1
                                Row {
                                    id: layoutRow
                                    x: 16; y: 16
                                    width: parent.width - 32
                                    spacing: 14
                                    Repeater {
                                        model: [{ id: "orbe", name: "Orbe", desc: I18n.t("Ilha no topo, sem barras de título") },
                                                { id: "mac", name: "Orbe Mac", desc: I18n.t("Barra de menu, dock e botões coloridos") }]
                                        Rectangle {
                                            id: lc
                                            required property var modelData
                                            readonly property bool sel: ShellState.layout === modelData.id
                                            width: (layoutRow.width - 14) / 2
                                            height: 150
                                            radius: 18
                                            color: lcA.containsMouse ? ShellState.s2 : "transparent"
                                            border.width: sel ? 2 : 1
                                            border.color: sel ? ShellState.accent : ShellState.s3
                                            // Miniatura: área de trabalho com a barra de cada estilo
                                            Rectangle {
                                                id: mini
                                                x: 12; y: 12
                                                width: parent.width - 24; height: 92
                                                radius: 10
                                                clip: true
                                                gradient: Gradient {
                                                    GradientStop { position: 0; color: Qt.tint(ShellState.s2, Qt.alpha(ShellState.accent, 0.25)) }
                                                    GradientStop { position: 1; color: ShellState.s0 }
                                                }
                                                // Orbe: ilha e bolinhas
                                                Row {
                                                    visible: lc.modelData.id === "orbe"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 6; spacing: 4
                                                    Rectangle { width: 10; height: 10; radius: 5; color: ShellState.bg }
                                                    Rectangle { width: 46; height: 10; radius: 5; color: ShellState.bg }
                                                    Rectangle { width: 10; height: 10; radius: 5; color: ShellState.bg }
                                                }
                                                // Mac: barra de menu, janela com os 3 botões e dock
                                                Rectangle {
                                                    visible: lc.modelData.id === "mac"
                                                    width: parent.width; height: 8
                                                    color: Qt.alpha(ShellState.bg, 0.8)
                                                    Rectangle { x: 6; anchors.verticalCenter: parent.verticalCenter; width: 5; height: 5; radius: 2.5; color: ShellState.fg }
                                                    Rectangle { x: 15; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 3; radius: 1.5; color: ShellState.fgSoft }
                                                    Rectangle { anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 3; radius: 1.5; color: ShellState.fgSoft }
                                                }
                                                Rectangle {
                                                    x: parent.width * 0.16; y: lc.modelData.id === "mac" ? 16 : 22
                                                    width: parent.width * 0.68; height: lc.modelData.id === "mac" ? 50 : 60
                                                    radius: 6
                                                    color: ShellState.s1
                                                    border.width: 1; border.color: ShellState.s3
                                                    Rectangle {
                                                        visible: lc.modelData.id === "mac"
                                                        width: parent.width; height: 9; radius: 6
                                                        color: ShellState.s2
                                                        Row {
                                                            x: 5; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                                                            Rectangle { width: 4; height: 4; radius: 2; color: "#ff5f57" }
                                                            Rectangle { width: 4; height: 4; radius: 2; color: "#febc2e" }
                                                            Rectangle { width: 4; height: 4; radius: 2; color: "#28c840" }
                                                        }
                                                    }
                                                }
                                                Rectangle {
                                                    visible: lc.modelData.id === "mac"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                                                    width: 70; height: 14; radius: 5
                                                    color: Qt.alpha(ShellState.bg, 0.6)
                                                    border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.15)
                                                    Row {
                                                        anchors.centerIn: parent; spacing: 3
                                                        Repeater { model: 6; Rectangle { width: 8; height: 8; radius: 2.5; color: [ShellState.blue, ShellState.green, ShellState.orange, ShellState.red, ShellState.magenta, ShellState.cyan][index] } }
                                                    }
                                                }
                                            }
                                            Text {
                                                x: 14; y: mini.y + mini.height + 8
                                                text: lc.modelData.name
                                                color: ShellState.fg
                                                font.family: app.font; font.pixelSize: 13; font.bold: true
                                            }
                                            Text {
                                                x: 14; y: mini.y + mini.height + 26
                                                width: parent.width - 28
                                                elide: Text.ElideRight
                                                text: lc.modelData.desc
                                                color: ShellState.textDim
                                                font.family: app.font; font.pixelSize: 11
                                            }
                                            MouseArea { id: lcA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ShellState.setLayout(lc.modelData.id) }
                                        }
                                    }
                                }
                            }
                        }

                        // Tema (na Aparência): as paletas de services/themes.json
                        ColumnLayout {
                            visible: !app.query && app.page === "look"
                            Layout.fillWidth: true
                            spacing: 8
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: 8; Layout.rightMargin: 8
                                Text { text: I18n.t("Tema"); color: ShellState.accent; font.family: app.font; font.pixelSize: 13; font.bold: true; Layout.fillWidth: true }
                                Text { text: I18n.t("Super + T: temas na ilha"); color: ShellState.textFaint; font.family: app.font; font.pixelSize: 11 }
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: themeFlow.implicitHeight + 32
                                radius: 24
                                color: ShellState.s1
                                Flow {
                                    id: themeFlow
                                    x: 16; y: 16
                                    width: parent.width - 32
                                    spacing: 14
                                    readonly property int cardW: Math.floor((width - spacing * (cols - 1)) / cols)
                                    readonly property int cols: width > 700 ? 4 : width > 480 ? 3 : 2
                                    Repeater {
                                        model: ShellState.themeOrder
                                        ThemeCard {
                                            required property string modelData
                                            themeId: modelData
                                            width: themeFlow.cardW
                                            selected: ShellState.theme === modelData
                                            onClicked: ShellState.setTheme(modelData)
                                        }
                                    }
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                Layout.leftMargin: 8
                                text: I18n.t("Muda a ilha, os menus, os apps do Orbe, o terminal e os apps GTK/Qt. A cor de destaque volta à do tema; dá para trocá-la depois no painel de estilo.")
                                color: ShellState.textDim
                                wrapMode: Text.WordWrap
                                font.family: app.font; font.pixelSize: 12
                            }
                        }

                        // Páginas de opções (grupos em cartões)
                        Repeater {
                            model: app.query ? [] : (app.sections.find(s => s.id === app.page)?.groups ?? [])
                            OptionGroup {
                                required property var modelData
                                title: modelData.title
                                options: modelData.options
                            }
                        }

                        // Busca
                        OptionGroup {
                            visible: app.query !== ""
                            title: app.searchResults.length ? "" : I18n.t("Nada encontrado")
                            options: app.searchResults
                            showPath: true
                        }

                        // Leitura (na Aparência): tamanho da interface e contraste
                        ColumnLayout {
                            visible: !app.query && app.page === "look"
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                Layout.leftMargin: 8
                                text: I18n.t("Leitura")
                                color: ShellState.accent
                                font.family: app.font; font.pixelSize: 13; font.bold: true
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: readCol.implicitHeight + 28
                                radius: 24
                                color: ShellState.s1
                                ColumnLayout {
                                    id: readCol
                                    x: 20; y: 14
                                    width: parent.width - 40
                                    spacing: 12
                                    Text { text: I18n.t("Tamanho da interface"); color: ShellState.fg; font.family: app.font; font.pixelSize: 14 }
                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Repeater {
                                            model: [
                                                { v: 0.9, name: I18n.t("Menor") },
                                                { v: 1.0, name: I18n.t("Padrão") },
                                                { v: 1.15, name: I18n.t("Maior") },
                                                { v: 1.3, name: I18n.t("Muito maior") }
                                            ]
                                            Rectangle {
                                                required property var modelData
                                                readonly property bool sel: Math.abs(modelData.v - ShellState.uiScale) < 0.01
                                                width: usText.implicitWidth + 28; height: 34; radius: 17
                                                color: sel ? ShellState.accent : usArea.containsMouse ? ShellState.s3 : ShellState.s2
                                                Text {
                                                    id: usText
                                                    anchors.centerIn: parent
                                                    text: parent.modelData.name
                                                    color: parent.sel ? ShellState.onAccent : ShellState.fg
                                                    font.family: app.font; font.pixelSize: 12; font.bold: parent.sel
                                                }
                                                MouseArea {
                                                    id: usArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: ShellState.setUiScale(parent.modelData.v)
                                                }
                                            }
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: I18n.t("A ilha, os menus e os apps do Orbe. A interface reinicia ao trocar.")
                                        color: ShellState.textDim
                                        wrapMode: Text.WordWrap
                                        font.family: app.font; font.pixelSize: 12
                                    }
                                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text { text: I18n.t("Mais contraste"); color: ShellState.fg; font.family: app.font; font.pixelSize: 14 }
                                            Text {
                                                Layout.fillWidth: true
                                                text: I18n.t("Legendas e textos cinza ficam mais claros")
                                                color: ShellState.textDim
                                                wrapMode: Text.WordWrap
                                                font.family: app.font; font.pixelSize: 12
                                            }
                                        }
                                        Rectangle {
                                            implicitWidth: 48; implicitHeight: 28; radius: 14
                                            color: ShellState.contrast ? ShellState.accent : ShellState.s4
                                            Behavior on color { ColorAnimation { duration: 150 } }
                                            Rectangle {
                                                width: 22; height: 22; radius: 11
                                                y: 3; x: ShellState.contrast ? parent.width - width - 3 : 3
                                                color: ShellState.contrast ? ShellState.onAccent : "#ffffff"
                                                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: ShellState.setContrast(!ShellState.contrast)
                                            }
                                        }
                                    }
                                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text { text: I18n.t("Barra de apps"); color: ShellState.fg; font.family: app.font; font.pixelSize: 14 }
                                            Text {
                                                Layout.fillWidth: true
                                                text: I18n.t("Aparece ao encostar o mouse embaixo da tela (Super + Shift + D)")
                                                color: ShellState.textDim
                                                wrapMode: Text.WordWrap
                                                font.family: app.font; font.pixelSize: 12
                                            }
                                        }
                                        Rectangle {
                                            implicitWidth: 48; implicitHeight: 28; radius: 14
                                            color: ShellState.dock ? ShellState.accent : ShellState.s4
                                            Behavior on color { ColorAnimation { duration: 150 } }
                                            Rectangle {
                                                width: 22; height: 22; radius: 11
                                                y: 3; x: ShellState.dock ? parent.width - width - 3 : 3
                                                color: ShellState.dock ? ShellState.onAccent : "#ffffff"
                                                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: ShellState.setDock(!ShellState.dock)
                                            }
                                        }
                                    }
                                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text { text: I18n.t("Widgets na área de trabalho"); color: ShellState.fg; font.family: app.font; font.pixelSize: 14 }
                                            Text {
                                                Layout.fillWidth: true
                                                text: I18n.t("Relógio, próximos compromissos e tarefas, quando a área de trabalho está vazia")
                                                color: ShellState.textDim
                                                wrapMode: Text.WordWrap
                                                font.family: app.font; font.pixelSize: 12
                                            }
                                        }
                                        Rectangle {
                                            implicitWidth: 48; implicitHeight: 28; radius: 14
                                            color: ShellState.widgets ? ShellState.accent : ShellState.s4
                                            Behavior on color { ColorAnimation { duration: 150 } }
                                            Rectangle {
                                                width: 22; height: 22; radius: 11
                                                y: 3; x: ShellState.widgets ? parent.width - width - 3 : 3
                                                color: ShellState.widgets ? ShellState.onAccent : "#ffffff"
                                                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: ShellState.setWidgets(!ShellState.widgets)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Cursor (na Aparência)
                        ColumnLayout {
                            visible: !app.query && app.page === "look"
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                Layout.leftMargin: 8
                                text: "Cursor"
                                color: ShellState.accent
                                font.family: app.font; font.pixelSize: 13; font.bold: true
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: curCol.implicitHeight + 28
                                radius: 24
                                color: ShellState.s1
                                ColumnLayout {
                                    id: curCol
                                    x: 20; y: 14
                                    width: parent.width - 40
                                    spacing: 12
                                    Text { text: I18n.t("Tema"); color: ShellState.fg; font.family: app.font; font.pixelSize: 14 }
                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Repeater {
                                            model: app.cursorInfo.themes
                                            Rectangle {
                                                required property string modelData
                                                readonly property bool sel: modelData === app.cursorInfo.current
                                                width: ctText.implicitWidth + 28; height: 34; radius: 17
                                                color: sel ? ShellState.accent : ctArea.containsMouse ? ShellState.s3 : ShellState.s2
                                                Text {
                                                    id: ctText
                                                    anchors.centerIn: parent
                                                    text: parent.modelData
                                                    color: parent.sel ? ShellState.onAccent : ShellState.fg
                                                    font.family: app.font; font.pixelSize: 12; font.bold: parent.sel
                                                }
                                                MouseArea {
                                                    id: ctArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: app.applyCursor(parent.modelData, app.cursorInfo.size)
                                                }
                                            }
                                        }
                                    }
                                    Text { text: I18n.t("Tamanho"); color: ShellState.fg; font.family: app.font; font.pixelSize: 14 }
                                    Row {
                                        spacing: 6
                                        Repeater {
                                            model: [16, 20, 24, 32, 40, 48]
                                            Rectangle {
                                                required property int modelData
                                                readonly property bool sel: modelData === app.cursorInfo.size
                                                width: 52; height: 34; radius: 17
                                                color: sel ? ShellState.accent : csArea.containsMouse ? ShellState.s3 : ShellState.s2
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: parent.modelData
                                                    color: parent.sel ? ShellState.onAccent : ShellState.fg
                                                    font.family: app.font; font.pixelSize: 12
                                                }
                                                MouseArea {
                                                    id: csArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: app.applyCursor(app.cursorInfo.current, parent.modelData)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Páginas especiais (carregadas ao abrir)
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "printers"
                            visible: active
                            sourceComponent: PrintersPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "lockscreen"
                            visible: active
                            sourceComponent: LockPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "monitors"
                            visible: active
                            sourceComponent: MonitorsPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "connections"
                            visible: active
                            sourceComponent: ConnectionsPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "fonts"
                            visible: active
                            sourceComponent: FontsPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "apps"
                            visible: active
                            sourceComponent: AppsPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "camera"
                            visible: active
                            sourceComponent: CameraPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "privacy"
                            visible: active
                            sourceComponent: PrivacyPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "snippets"
                            visible: active
                            sourceComponent: SnippetsPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "doctor"
                            visible: active
                            sourceComponent: DoctorPage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "storage"
                            visible: active
                            sourceComponent: StoragePage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "language"
                            visible: active
                            sourceComponent: LanguagePage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "time"
                            visible: active
                            sourceComponent: TimePage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "screentime"
                            visible: active
                            sourceComponent: ScreenTimePage { app: appRef }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "about"
                            visible: active
                            sourceComponent: AboutPage { app: appRef }
                        }
                        Loader {
                            id: bindsLoader
                            Layout.fillWidth: true
                            active: app.open && !app.query && app.page === "binds"
                            visible: active
                            sourceComponent: BindsPage { app: appRef }
                        }
                    }
                }
            }

            // Aviso
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom; anchors.bottomMargin: 24
                visible: opacity > 0
                opacity: app.toast ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
                width: Math.min(toastText.implicitWidth + 40, parent.width - 80); height: 44; radius: 22
                color: ShellState.s2
                Text {
                    id: toastText
                    anchors.centerIn: parent
                    width: parent.width - 40
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: app.toast
                    color: ShellState.fg
                    font.family: app.font; font.pixelSize: 13
                }
            }
        }
    }

    // Grupo de opções num cartão arredondado
    component OptionGroup: ColumnLayout {
        id: grp
        property string title
        property var options: []
        property bool showPath: false
        Layout.fillWidth: true
        spacing: 8
        Text {
            visible: grp.title !== ""
            Layout.leftMargin: 8
            text: grp.title
            color: grp.options.length ? ShellState.accent : ShellState.textDim
            font.family: app.font; font.pixelSize: 13; font.bold: grp.options.length > 0
        }
        Rectangle {
            Layout.fillWidth: true
            visible: grp.options.length > 0
            implicitHeight: optCol.implicitHeight
            radius: 24
            color: ShellState.s1
            Column {
                id: optCol
                width: parent.width
                Repeater {
                    model: grp.options
                    Column {
                        required property var modelData
                        required property int index
                        width: optCol.width
                        Rectangle {
                            visible: index > 0
                            x: 20; width: parent.width - 40; height: 1
                            color: ShellState.s2
                        }
                        Text {
                            visible: grp.showPath
                            x: 20; topPadding: 12
                            text: modelData.section + "  ›  " + modelData.group
                            color: ShellState.textFaint
                            font.family: app.font; font.pixelSize: 11
                        }
                        OptionRow {
                            width: parent.width
                            opt: modelData
                            app: appRef
                        }
                    }
                }
            }
        }
    }
}
