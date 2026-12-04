// Conteúdo da janela do app Arquivos, no jeito do Finder (macOS Tahoe):
// barra lateral flutuante, barra de ferramentas com o nome da pasta,
// visualizações, Agrupar, Compartilhar, Etiquetas, Ação "…" e Busca; barra de
// abas, barra de caminho e barra de status opcionais. Atalhos de teclado aqui
// (Ctrl faz o papel da tecla Command do Mac).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"
import "../kit"

Item {
    id: w
    property var fm
    focus: true

    Connections { target: w.fm; function onFocusMain() { w.forceActiveFocus() } }
    Component.onCompleted: forceActiveFocus()

    readonly property bool listMode: fm.viewMode === "list"
    readonly property var menu: ctx            // testes
    function closePopups() { w.fm.viewOptions = false; w.fm.settingsOpen = false }

    // ================= Atalhos (como no Finder; Ctrl = Command) =================
    // Teclas Ctrl/Alt seguradas (para terminar um arraste que mudou de pasta no meio)
    property int mods: 0
    Keys.onReleased: e => { w.mods = e.modifiers }
    Keys.onPressed: e => {
        w.mods = e.modifiers
        const fm = w.fm
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier, alt = e.modifiers & Qt.AltModifier
        const n = fm.entries.length, i = fm.anchor
        const cols = fm.viewMode === "icons" && !fm.grouped ? Math.max(1, views.columns) : 1
        const k = e.key
        let handled = true
        if (w.dragging && k === Qt.Key_Escape) { w.dragging = false; ghostItem.Drag.cancel(); ghostItem.Drag.active = false }
        else if (fm.markupEntry) { if (k === Qt.Key_Escape) fm.markupEntry = null; else handled = false }
        else if (fm.dialog) { if (k === Qt.Key_Escape) fm.closeDialog(); else handled = false }
        else if (fm.quickLook && (k === Qt.Key_Space || k === Qt.Key_Escape || (ctrl && k === Qt.Key_Y))) fm.quickLook = false
        else if ((fm.viewOptions || fm.settingsOpen) && k === Qt.Key_Escape) w.closePopups()
        // Ir (menu Ir do Finder)
        else if (ctrl && shift && k === Qt.Key_H) fm.navigate(fm.home)
        else if (ctrl && shift && k === Qt.Key_D) fm.navigate(w.placePath("user-desktop") || fm.home + "/Desktop")
        else if (ctrl && shift && k === Qt.Key_O) fm.navigate(w.placePath("folder-documents") || fm.home + "/Documents")
        else if (ctrl && alt && k === Qt.Key_L) fm.navigate(w.placePath("folder-download") || fm.home + "/Downloads")
        else if (ctrl && shift && k === Qt.Key_A) fm.navigate("apps:")
        else if (ctrl && shift && k === Qt.Key_F) fm.navigate("recent:")
        else if (ctrl && shift && k === Qt.Key_C) fm.navigate("/")
        else if (ctrl && shift && k === Qt.Key_K) fm.navigate("network:///")
        else if (ctrl && shift && k === Qt.Key_G) fm.askGoTo()
        else if (ctrl && k === Qt.Key_K) fm.askConnect()
        else if (ctrl && shift && k === Qt.Key_Backspace) { if (!fm.listing.trash) fm.navigate("trash:///"); fm.askDelete("all") }
        // Visualização
        else if (ctrl && alt && k === Qt.Key_S) fm.setPref("showSidebar", !fm.showSidebar)
        else if (ctrl && alt && k === Qt.Key_P) fm.setPref("showPathBar", !fm.showPathBar)
        else if (ctrl && k === Qt.Key_Slash) fm.setPref("showStatusBar", !fm.showStatusBar)
        else if (ctrl && shift && k === Qt.Key_T) fm.setPref("showTabBar", !fm.showTabBar)
        else if (ctrl && shift && k === Qt.Key_P) fm.showPreview = !fm.showPreview
        else if (ctrl && shift && (k === Qt.Key_Period || k === Qt.Key_Greater)) fm.showHidden = !fm.showHidden
        else if (ctrl && k === Qt.Key_J) { fm.settingsOpen = false; fm.viewOptions = !fm.viewOptions }
        else if (ctrl && k === Qt.Key_Comma) { fm.viewOptions = false; fm.settingsOpen = !fm.settingsOpen }
        else if (ctrl && k >= Qt.Key_1 && k <= Qt.Key_4) fm.viewMode = ["icons", "list", "columns", "gallery"][k - Qt.Key_1]
        else if (ctrl && (k === Qt.Key_Plus || k === Qt.Key_Equal)) fm.iconSize = Math.min(256, fm.iconSize + 16)
        else if (ctrl && k === Qt.Key_Minus) fm.iconSize = Math.max(32, fm.iconSize - 16)
        // Arquivo
        else if (ctrl && alt && k === Qt.Key_C) fm.copyPaths(fm.selectedList.length ? fm.selectedList : [])
        else if (ctrl && alt && k === Qt.Key_V) w.moveHere()
        else if (ctrl && alt && k === Qt.Key_A) fm.aliasSel()
        else if (ctrl && alt && k === Qt.Key_N) fm.folderWithSel()
        else if (ctrl && shift && k === Qt.Key_N) fm.newFolder()
        else if (ctrl && k === Qt.Key_C) fm.copySel(false)
        else if (ctrl && k === Qt.Key_X) fm.copySel(true)
        else if (ctrl && k === Qt.Key_V) fm.paste()
        else if (ctrl && k === Qt.Key_A) fm.selectAll()
        else if (ctrl && shift && k === Qt.Key_Z) fm.redo()
        else if (ctrl && k === Qt.Key_Z) fm.undo()
        else if (ctrl && k === Qt.Key_D) fm.duplicateSel()
        else if (ctrl && k === Qt.Key_R) { const f = fm.focusEntry; if (f?.link) fm.showOriginal(f); else if (f && (fm.searching || fm.listing.virtual)) fm.revealPath(f.path) }
        else if (ctrl && k === Qt.Key_E) w.ejectCurrent()
        else if (ctrl && k === Qt.Key_Y) { if (fm.focusEntry) fm.quickLook = true }
        else if (ctrl && k === Qt.Key_N) fm.newTab(fm.newWindowPath || fm.home)
        else if (ctrl && k === Qt.Key_T) fm.newTab(fm.path)
        else if (ctrl && k === Qt.Key_W) fm.closeTab(fm.cur)
        else if (ctrl && k === Qt.Key_Backslash) fm.toggleSplit()
        else if (k === Qt.Key_F5 && fm.split) fm.sendToSplit(false)
        else if (k === Qt.Key_F6 && fm.split) fm.sendToSplit(true)
        else if (ctrl && alt && (k === Qt.Key_Left || k === Qt.Key_Right) && fm.split) { if ((k === Qt.Key_Left) !== fm.splitActiveLeft) fm.focusSplit() }
        else if (ctrl && k === Qt.Key_H) fm.showHidden = !fm.showHidden
        else if (ctrl && k === Qt.Key_F) searchInput.forceActiveFocus()
        else if (ctrl && k === Qt.Key_L) fm.askGoTo()
        else if (ctrl && k === Qt.Key_I) fm.askInfo()
        else if (ctrl && k === Qt.Key_O) fm.openSelected()
        else if (ctrl && k === Qt.Key_Backspace) fm.trashSel()
        else if (ctrl && k === Qt.Key_Tab) fm.setTab((fm.cur + (shift ? fm.tabs.length - 1 : 1)) % fm.tabs.length)
        else if (ctrl && k === Qt.Key_BracketLeft) fm.goBack()
        else if (ctrl && k === Qt.Key_BracketRight) fm.goFwd()
        else if (ctrl && k === Qt.Key_Up) fm.goUp()
        else if (ctrl && k === Qt.Key_Down) fm.openSelected()
        else if (alt && k === Qt.Key_Left) fm.goBack()
        else if (alt && k === Qt.Key_Right) fm.goFwd()
        else if (alt && k === Qt.Key_Up) fm.goUp()
        else if (k === Qt.Key_Backspace) fm.goUp()
        else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
            if (!fm.picking && fm.enterRenames && fm.selectedList.length === 1) fm.startRename(fm.focusEntry)
            else if (!fm.picking && fm.enterRenames && fm.selectedList.length > 1) fm.askBatchRename()
            else fm.openSelected()
        }
        else if (k === Qt.Key_Delete) (shift ? fm.askDelete(fm.selectedList) : fm.trashSel())
        else if (k === Qt.Key_F2 && fm.focusEntry) fm.startRename(fm.focusEntry)
        else if (k === Qt.Key_Space && fm.focusEntry) fm.quickLook = true
        else if (k === Qt.Key_Escape) { if (fm.searching) fm.clearSearch(); else if (fm.picking && !fm.selectedList.length) fm.finishPick(null); else fm.clearSel() }
        // Setas: grade/galeria andam para os lados; colunas: esquerda sobe, direita entra;
        // lista: direita abre o triângulo da pasta, esquerda fecha
        else if (k === Qt.Key_Right) {
            if (fm.viewMode === "columns") { if (fm.focusEntry?.dir) fm.openItem(fm.focusEntry) }
            else if (w.listMode) { if (fm.focusEntry?.dir) fm.toggleExpand(fm.focusEntry, true) }
            else fm.selectIndex(i < 0 ? 0 : Math.min(n - 1, i + 1))
        }
        else if (k === Qt.Key_Left) {
            if (fm.viewMode === "columns") fm.goUp()
            else if (w.listMode) {
                const f = fm.focusEntry
                if (f?.dir && fm.expanded[f.path]) fm.toggleExpand(f, false)
                else if (f?.depth) { const p = f.path.replace(/\/[^\/]*$/, ""); const j = fm.entries.findIndex(x => x.path === p); if (j >= 0) fm.selectIndex(j) }
            }
            else fm.selectIndex(Math.max(0, i - 1))
        }
        else if (k === Qt.Key_Down) fm.selectIndex(i < 0 ? 0 : Math.min(n - 1, i + (fm.viewMode === "gallery" ? 1 : cols)))
        else if (k === Qt.Key_Up) fm.selectIndex(i < 0 ? 0 : Math.max(0, i - (fm.viewMode === "gallery" ? 1 : cols)))
        else if (k === Qt.Key_Home) fm.selectIndex(0)
        else if (k === Qt.Key_End) fm.selectIndex(n - 1)
        // Digitar o começo do nome seleciona
        else if (!ctrl && !alt && e.text.length === 1 && e.text.trim() !== "") fm.typeSelect(e.text)
        else handled = false
        e.accepted = handled
    }
    function placePath(icon) { return (w.fm.places.places.find(p => p.icon === icon) ?? {}).path ?? "" }
    function moveHere() {
        w.fm.request("clip_get", {}, r => {
            const c = r.paths.length ? r : w.fm.clip
            if (c.paths.length) w.fm.transfer(true, c.paths, w.fm.path)
        })
    }
    function ejectCurrent() {
        const v = w.fm.volumes.find(v => v.path && (w.fm.path === v.path || w.fm.path.startsWith(v.path + "/")))
        if (v) w.fm.ejectVolume(v)
    }

    // Espaço livre do disco da pasta atual (barra de status: "12 itens, 80 GB disponíveis")
    property real freeBytes: 0
    Process {
        id: dfProc
        command: ["df", "-B1", "--output=avail", w.fm.path.startsWith("/") ? w.fm.path : w.fm.home]
        stdout: StdioCollector { onStreamFinished: w.freeBytes = Number(text.trim().split("\n").pop()) || 0 }
    }
    Connections { target: w.fm; function onPathChanged() { dfProc.running = true } }
    Timer { interval: 30000; repeat: true; running: w.visible; triggeredOnStart: true; onTriggered: dfProc.running = true }

    // Botão da barra de ferramentas (retângulo suave, ligado = cinza mais claro)
    component ToolBtn: Rectangle {
        id: tb
        property string icon
        property string tip: ""
        property bool on: false
        property bool chevron: false
        signal activated()
        implicitWidth: chevron ? 44 : 32; implicitHeight: 30; radius: 8
        opacity: enabled ? 1 : 0.35
        color: on ? Qt.alpha(Finder.fg, Finder.light ? 0.13 : 0.18) : tbArea.containsMouse ? Qt.alpha(Finder.fg, 0.08) : "transparent"
        Behavior on color { ColorAnimation { duration: Kit.durFast } }
        Text { x: tb.chevron ? 7 : (parent.width - width) / 2; anchors.verticalCenter: parent.verticalCenter; text: tb.icon; color: Finder.fg; font.family: w.fm.iconFont; font.pixelSize: 16 }
        Text { visible: tb.chevron; anchors.right: parent.right; anchors.rightMargin: 7; anchors.verticalCenter: parent.verticalCenter; text: "󰅀"; color: Finder.text2; font.family: w.fm.iconFont; font.pixelSize: 11 }
        MouseArea { id: tbArea; anchors.fill: parent; hoverEnabled: true; onClicked: tb.activated() }
        OTip { text: tb.tip; shown: tbArea.containsMouse && tb.tip !== "" }
    }
    component Chip: Rectangle {
        id: ch
        property string label
        property bool sel: false
        signal activated()
        width: chT.implicitWidth + 22; height: 26; radius: 13
        color: sel ? Finder.accent : chA.containsMouse ? Qt.alpha(Finder.fg, 0.1) : Qt.alpha(Finder.fg, 0.06)
        Text { id: chT; anchors.centerIn: parent; text: ch.label; color: ch.sel ? Finder.accentText : Finder.fg; font.family: w.fm.font; font.pixelSize: 12; font.weight: ch.sel ? Font.DemiBold : Font.Normal }
        MouseArea { id: chA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ch.activated() }
    }
    // Grupo de botões numa cápsula (voltar/avançar, visualizações)
    component Capsule: Rectangle {
        default property alias content: capRow.data
        implicitWidth: capRow.implicitWidth + 4; implicitHeight: 34; radius: 17
        color: Finder.light ? Qt.rgba(1, 1, 1, 0.9) : Qt.rgba(1, 1, 1, 0.08)
        border.width: 1; border.color: Finder.sep
        Row { id: capRow; anchors.centerIn: parent; spacing: 0 }
    }

    Rectangle { anchors.fill: parent; color: Finder.bg }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ================= Barra lateral =================
        Sidebar {
            id: sidebar
            visible: w.fm.showSidebar
            readonly property int wanted: Math.max(160, Math.min(360, w.fm.sidebarWidth))
            Layout.preferredWidth: w.width >= 1000 ? wanted : Math.min(wanted, 190)
            Layout.maximumWidth: Layout.preferredWidth
            Layout.fillWidth: false
            Layout.fillHeight: true
            fm: w.fm
            // Arrastar a borda muda a largura
            MouseArea {
                anchors.right: parent.right; anchors.rightMargin: -6
                width: 10; height: parent.height
                cursorShape: Qt.SplitHCursor
                property real startX: 0
                property int startW: 0
                onPressed: m => { startX = mapToItem(w, m.x, 0).x; startW = sidebar.width }
                onPositionChanged: m => { if (pressed) w.fm.sidebarWidth = Math.round(Math.max(160, Math.min(360, startW + mapToItem(w, m.x, 0).x - startX))) }
            }
        }

        // ================= Conteúdo =================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // ---- Barra de ferramentas (vidro; visualizações no centro, como no Tahoe) ----
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                color: "transparent"
                RowLayout {
                    id: toolbarRow
                    anchors.fill: parent
                    anchors.leftMargin: 12; anchors.rightMargin: 10
                    spacing: 8
                    // Esquerda: semáforo (sem barra lateral), voltar/avançar, nome da pasta
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 100
                        Layout.minimumWidth: 0
                        spacing: 8
                        TrafficLights { visible: !w.fm.showSidebar; fm: w.fm; Layout.rightMargin: 6 }
                        ToolBtn {
                            visible: !w.fm.showSidebar
                            icon: "󰞘"; tip: I18n.t("Mostrar barra lateral (Ctrl+Alt+S)")
                            onActivated: w.fm.setPref("showSidebar", true)
                        }
                        Capsule {
                            ToolBtn { implicitHeight: 30; radius: 15; icon: "󰅁"; tip: I18n.t("Voltar (Ctrl+[)"); enabled: (w.fm.tabs[w.fm.cur]?.back.length ?? 0) > 0; onActivated: w.fm.goBack() }
                            ToolBtn { implicitHeight: 30; radius: 15; icon: "󰅂"; tip: I18n.t("Avançar (Ctrl+])"); enabled: (w.fm.tabs[w.fm.cur]?.fwd.length ?? 0) > 0; onActivated: w.fm.goFwd() }
                        }
                // Nome da pasta (clique: as pastas acima dela, como o Ctrl+clique no título do Finder)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 40
                        implicitHeight: 30; radius: 8
                        color: titleArea.containsMouse ? Qt.alpha(Finder.fg, 0.06) : "transparent"
                        Text {
                            id: titleText
                            x: 8; anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, parent.width - 16); elide: Text.ElideRight
                            text: w.fm.title
                            color: Finder.fg; font.family: w.fm.font; font.pixelSize: 15; font.weight: Font.Bold
                        }
                        MouseArea {
                            id: titleArea
                            width: titleText.width + 16; height: parent.height
                            hoverEnabled: true
                            onClicked: {
                                const cr = w.fm.crumbs.slice().reverse()
                                ctx.openItems(cr.map((c, j) => ({ icon: j === 0 ? "󰉋" : "󰉖", text: c.name, checked: undefined, fn: () => w.fm.navigate(c.path) })),
                                              mapToItem(w, 0, height + 4))
                            }
                        }
                    }

                    }
                // Visualizações
                    Capsule {
                        Repeater {
                            model: [["icons", "󰕰", I18n.t("Ícones (Ctrl+1)")], ["list", "󰉹", I18n.t("Lista (Ctrl+2)")],
                                    ["columns", "󰠵", I18n.t("Colunas (Ctrl+3)")], ["gallery", "󰋩", I18n.t("Galeria (Ctrl+4)")]]
                            ToolBtn {
                                required property var modelData
                                implicitWidth: 36; implicitHeight: 30; radius: 15
                                icon: modelData[1]; tip: modelData[2]
                                on: w.fm.viewMode === modelData[0]
                                onActivated: w.fm.viewMode = modelData[0]
                            }
                        }
                    }
                    // Tela dividida
                    Capsule {
                        ToolBtn {
                            implicitWidth: 36; implicitHeight: 30; radius: 15
                            icon: "󰤼"; on: w.fm.split
                            tip: w.fm.split ? I18n.t("Juntar as telas (Ctrl+\\)") : I18n.t("Dividir a tela (Ctrl+\\)")
                            onActivated: w.fm.toggleSplit()
                        }
                    }
                    // Direita: agrupar, compartilhar, etiquetas, ação, busca
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 100
                        Layout.minimumWidth: 0
                        spacing: 6
                        Item { Layout.fillWidth: true }
                // Agrupar / ordenar
                        ToolBtn {
                            id: groupBtn
                            icon: "󰒺"; chevron: true; tip: I18n.t("Agrupar e ordenar")
                            onActivated: {
                                const g = ctx.groupItems(), s = ctx.sortItems()
                                ctx.openItems([{ text: I18n.t("Agrupar por"), enabled: false }].concat(g, [null, { text: I18n.t("Ordenar por"), enabled: false }], s,
                                              [null, { text: w.fm.sortAsc ? I18n.t("Crescente") : I18n.t("Decrescente"), icon: w.fm.sortAsc ? "󰁝" : "󰁅", fn: () => w.fm.sortAsc = !w.fm.sortAsc },
                                               { icon: "󰘵", text: I18n.t("Opções de visualização…"), key: "Ctrl+J", fn: () => w.fm.viewOptions = true }]),
                                              mapToItem(w, 0, height + 4))
                            }
                        }
                        // Compartilhar
                        ToolBtn {
                            icon: "󰒖"; tip: I18n.t("Compartilhar")
                            enabled: w.fm.selectedList.some(e => !e.dir && e.path.startsWith("/"))
                            onActivated: ctx.openItems(ctx.shareItems(w.fm.selectedList), mapToItem(w, 0, height + 4))
                        }
                        // Etiquetas
                        ToolBtn {
                            icon: "󰓹"; tip: I18n.t("Etiquetas")
                            enabled: w.fm.selectedList.length > 0 && !w.fm.listing.trash
                            onActivated: ctx.openItems([], mapToItem(w, 0, height + 4), true)
                        }
                        // Ação "…": o mesmo menu do clique direito
                        ToolBtn {
                            icon: "󰇘"; chevron: true; tip: I18n.t("Ação")
                            onActivated: {
                                const p = mapToItem(w, 0, height + 4)
                                if (w.fm.selectedList.length) { ctx.openAt(w.fm.focusEntry, p) }
                                else ctx.openAt(null, p)
                            }
                        }
                        // Busca
                        Rectangle {
                            id: searchBox
                            readonly property bool wide: searchInput.activeFocus || w.fm.searching
                            implicitWidth: wide ? 220 : 32
                            Behavior on implicitWidth { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            implicitHeight: 30; radius: 15
                            color: wide ? Qt.alpha(Finder.fg, 0.07) : sbArea.containsMouse ? Qt.alpha(Finder.fg, 0.08) : "transparent"
                            border.width: searchInput.activeFocus ? 1 : 0; border.color: Qt.alpha(Finder.accent, 0.6)
                            clip: true
                            Text { x: 8; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: searchBox.wide ? Finder.text3 : Finder.fg; font.family: w.fm.iconFont; font.pixelSize: 16 }
                            MouseArea { id: sbArea; anchors.fill: parent; hoverEnabled: true; visible: !searchBox.wide; onClicked: searchInput.forceActiveFocus() }
                            TextInput {
                                id: searchInput
                                visible: searchBox.wide
                                anchors.fill: parent; anchors.leftMargin: 30; anchors.rightMargin: 26
                                verticalAlignment: TextInput.AlignVCenter
                                color: Finder.fg; font.family: w.fm.font; font.pixelSize: 13; clip: true
                                selectionColor: Finder.accent; selectedTextColor: Finder.accentText
                                text: w.fm.query
                                onTextEdited: w.fm.query = text
                                Keys.onEscapePressed: { w.fm.clearSearch(); w.forceActiveFocus() }
                                Keys.onDownPressed: { w.forceActiveFocus(); w.fm.selectIndex(0) }
                                Keys.onReturnPressed: { if (w.fm.searchAI) { w.fm.runAISearch(); return } w.forceActiveFocus(); w.fm.selectIndex(0) }
                                Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Buscar"); color: Finder.text3; font: parent.font }
                            }
                            Text {
                                visible: w.fm.searching
                                anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                text: "󰅙"; color: Finder.text3; font.family: w.fm.iconFont; font.pixelSize: 15
                                MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: { w.fm.clearSearch(); w.forceActiveFocus() } }
                            }
                        }
                    }
                }
            }

            // ---- Abas (Finder: largura igual, ocupam a linha toda) ----
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 10; Layout.rightMargin: 10
                Layout.bottomMargin: 6
                visible: w.fm.tabs.length > 1 || w.fm.showTabBar
                implicitHeight: 30; radius: 9
                color: Qt.alpha(Finder.fg, Finder.light ? 0.05 : 0.04)
                RowLayout {
                    anchors.fill: parent; anchors.margins: 2
                    spacing: 2
                    Repeater {
                        model: w.fm.tabs
                        Rectangle {
                            id: tab
                            required property var modelData
                            required property int index
                            readonly property bool sel: index === w.fm.cur
                            Timer { id: tabHover; interval: 1100; onTriggered: if (tabDrop.containsDrag) w.fm.setTab(tab.index) }
                            readonly property string title: modelData.path === w.fm.home ? w.fm.home.split("/").pop()
                                : modelData.path.startsWith("trash") ? I18n.t("Lixeira")
                                : modelData.path === "recent:" ? I18n.t("Recentes")
                                : modelData.path === "apps:" ? I18n.t("Aplicativos")
                                : modelData.path.startsWith("tag:") ? w.fm.tagLabel(modelData.path.slice(4))
                                : (modelData.path.split("/").filter(x => x).pop() || "/")
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 7
                            color: sel ? (Finder.light ? "white" : Qt.alpha(Finder.fg, 0.12)) : tabArea.containsMouse ? Qt.alpha(Finder.fg, 0.05) : "transparent"
                            Text {
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, parent.width - 48); elide: Text.ElideMiddle
                                text: tab.title
                                color: tab.sel ? Finder.fg : Finder.text2
                                font.family: w.fm.font; font.pixelSize: 12; font.weight: tab.sel ? Font.DemiBold : Font.Normal
                            }
                            // Soltar arquivos numa aba: move para a pasta dela (Alt/Ctrl copia)
                            DropArea {
                                id: tabDrop
                                anchors.fill: parent
                                keys: ["files"]
                                enabled: tab.modelData.path.startsWith("/") && !tab.sel
                                onEntered: tabHover.restart()
                                onExited: tabHover.stop()
                                onDropped: { tabHover.stop(); w.fm.transfer(!w.ghost.copyMode, w.dragPaths, tab.modelData.path) }
                                Rectangle { anchors.fill: parent; radius: 7; visible: parent.containsDrag; color: Qt.alpha(Finder.accent, 0.3) }
                            }
                            MouseArea {
                                id: tabArea; anchors.fill: parent; hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                onClicked: m => m.button === Qt.MiddleButton ? w.fm.closeTab(tab.index) : w.fm.setTab(tab.index)
                            }
                            Rectangle {
                                visible: tabArea.containsMouse && w.fm.tabs.length > 1
                                x: 6; anchors.verticalCenter: parent.verticalCenter
                                width: 18; height: 18; radius: 5
                                color: xa.containsMouse ? Qt.alpha(Finder.fg, 0.12) : "transparent"
                                Text { anchors.centerIn: parent; text: "󰅖"; color: Finder.text2; font.family: w.fm.iconFont; font.pixelSize: 12 }
                                MouseArea { id: xa; anchors.fill: parent; hoverEnabled: true; onClicked: w.fm.closeTab(tab.index) }
                            }
                        }
                    }
                    ToolBtn { implicitWidth: 28; implicitHeight: 26; icon: "󰐕"; tip: I18n.t("Nova aba (Ctrl+T)"); onActivated: w.fm.newTab(w.fm.path) }
                }
            }

            // ---- Barra da busca: onde procurar e que tipo ----
            Flow {
                Layout.fillWidth: true
                Layout.leftMargin: 14; Layout.rightMargin: 14; Layout.bottomMargin: 6
                visible: w.fm.searching || searchInput.activeFocus
                spacing: 6
                Text { height: 26; verticalAlignment: Text.AlignVCenter; text: I18n.t("Buscar:"); color: Finder.text2; font.family: w.fm.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                Chip { label: I18n.t("Este computador"); sel: w.fm.searchScope === "computer"; onActivated: w.fm.searchScope = "computer" }
                Chip {
                    visible: w.fm.listing.path.startsWith("/") && w.fm.listing.path !== w.fm.home
                    label: "“" + (w.fm.listing.name || w.fm.listing.path.split("/").pop()) + "”"
                    sel: w.fm.searchScope === "folder"; onActivated: w.fm.searchScope = "folder"
                }
                Rectangle { width: 1; height: 26; color: Qt.alpha(Finder.fg, 0.12) }
                Repeater {
                    model: [["", I18n.t("Tudo")], ["image", I18n.t("Imagens")], ["pdf", "PDF"], ["doc", I18n.t("Documentos")],
                            ["video", I18n.t("Vídeos")], ["audio", I18n.t("Músicas")], ["archive", I18n.t("Compactados")], ["folder", I18n.t("Pastas")]]
                    Chip {
                        required property var modelData
                        label: modelData[1]; sel: w.fm.searchKind === modelData[0]
                        onActivated: w.fm.searchKind = modelData[0]
                    }
                }
                Rectangle { width: 1; height: 26; color: Qt.alpha(Finder.fg, 0.12) }
                Repeater {
                    model: [[-1, I18n.t("Qualquer data")], [0, I18n.t("Modificado hoje")], [7, I18n.t("Últimos 7 dias")], [30, I18n.t("Últimos 30 dias")]]
                    Chip {
                        required property var modelData
                        label: modelData[1]; sel: w.fm.searchDays === modelData[0]
                        onActivated: w.fm.searchDays = modelData[0]
                    }
                }
                Rectangle { width: 1; height: 26; color: Qt.alpha(Finder.fg, 0.12) }
                Chip { label: I18n.t("󰈙  Conteúdo e texto das imagens"); sel: w.fm.searchContent; onActivated: w.fm.searchContent = !w.fm.searchContent }
                Chip {
                    label: w.fm.aiThinking ? I18n.t("󰚩  Entendendo…") : I18n.t("󰚩  Busca inteligente (Enter)")
                    sel: w.fm.searchAI
                    onActivated: { w.fm.searchAI = !w.fm.searchAI; w.fm.searchTerms = []; if (w.fm.searchAI && w.fm.query.trim()) w.fm.runAISearch(); else w.fm.searchTimer_restart() }
                }
                Text {
                    visible: w.fm.searchAI && w.fm.searchTerms.length > 0
                    height: 26; verticalAlignment: Text.AlignVCenter
                    width: Math.min(implicitWidth, 420); elide: Text.ElideRight
                    text: I18n.t("Procurando: ") + w.fm.searchTerms.join(", ")
                    color: Finder.text2; font.family: w.fm.font; font.pixelSize: 12
                }
                Chip { visible: w.fm.searching; label: I18n.t("Salvar busca…"); onActivated: w.fm.askSaveSearch() }
            }

            // ---- Área principal ----
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                SplitPane {
                    visible: w.fm.split && !w.fm.splitActiveLeft
                    Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 100
                    fm: w.fm; root: w
                }
                Rectangle { visible: w.fm.split && !w.fm.splitActiveLeft; Layout.fillHeight: true; Layout.preferredWidth: 1; color: Finder.sep }
                Item {
                    id: views
                    Layout.fillWidth: true
                    Layout.preferredWidth: 100
                    Layout.fillHeight: true
                    clip: true
                    readonly property int columns: iconsLoader.item?.columns ?? 1

                    // Fundo: clique no vazio limpa a seleção; botão direito = menu da pasta
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: m => {
                            w.forceActiveFocus()
                            w.closePopups()
                            w.fm.clearSel()
                            if (m.button === Qt.RightButton) ctx.openAt(null, mapToItem(w, m.x, m.y))
                        }
                    }

                    Loader { id: iconsLoader; anchors.fill: parent; active: w.fm.viewMode === "icons"; sourceComponent: IconsView { fm: w.fm; menu: ctx; root: w } }
                    Loader { anchors.fill: parent; active: w.fm.viewMode === "list"; sourceComponent: ListModeView { fm: w.fm; menu: ctx; root: w } }
                    Loader { anchors.fill: parent; active: w.fm.viewMode === "columns"; sourceComponent: ColumnsView { fm: w.fm; menu: ctx; root: w } }
                    Loader { anchors.fill: parent; active: w.fm.viewMode === "gallery"; sourceComponent: GalleryView { fm: w.fm; menu: ctx; root: w } }

                    // Vazio
                    Column {
                        anchors.centerIn: parent
                        visible: !w.fm.loading && w.fm.entries.length === 0 && w.fm.viewMode !== "columns"
                        spacing: 8
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: w.fm.searching ? "󰍉" : w.fm.listing.trash ? "󰩺" : "󰉋"
                            color: Finder.s4; font.family: w.fm.iconFont; font.pixelSize: 56
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: w.fm.searching ? (w.fm.searchDone ? I18n.t("Nada encontrado") : I18n.t("Procurando..."))
                                : w.fm.listing.trash ? I18n.t("A lixeira está vazia") : I18n.t("Pasta vazia")
                            color: Finder.text3; font.family: w.fm.font; font.pixelSize: 14
                        }
                    }
                }

                Rectangle { visible: w.fm.split && w.fm.splitActiveLeft; Layout.fillHeight: true; Layout.preferredWidth: 1; color: Finder.sep }
                SplitPane {
                    visible: w.fm.split && w.fm.splitActiveLeft
                    Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 100
                    fm: w.fm; root: w
                }
                PreviewPane {
                    visible: (w.fm.showPreview || w.fm.viewMode === "gallery") && w.width >= 900   // Galeria: metadados sempre à direita
                    Layout.preferredWidth: 280
                    Layout.maximumWidth: 280
                    Layout.fillWidth: false
                    Layout.fillHeight: true
                    fm: w.fm
                }
            }

            // ---- Barra de caminho (Ctrl+Alt+P) ----
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                visible: w.fm.showPathBar
                color: "transparent"
                Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Qt.alpha(Finder.fg, 0.08) }
                Flickable {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                    contentWidth: pathRow.implicitWidth
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Row {
                        id: pathRow
                        height: parent.height
                        spacing: 2
                        Repeater {
                            model: {
                                // Caminho completo desde o disco: "Orbe HD › home › tiago › Documentos"
                                const full = p => {
                                    const out = [{ name: w.fm.rootName, path: "/" }]
                                    let acc = ""
                                    for (const part of p.split("/").filter(x => x)) { acc += "/" + part; out.push({ name: part, path: acc }) }
                                    return out
                                }
                                if (w.fm.path.startsWith("/") && !w.fm.searching) {
                                    const c = full(w.fm.path)
                                    const s = w.fm.focusEntry
                                    if (s) c.push({ name: w.fm.label(s), path: s.path, item: true })
                                    return c
                                }
                                const c = w.fm.crumbs.slice()
                                const s = w.fm.focusEntry
                                if (s && !w.fm.searching) c.push({ name: w.fm.label(s), path: s.path, item: true })
                                else if (s && w.fm.searching) {
                                    const base = s.path.startsWith(w.fm.home) ? w.fm.home : "/"
                                    const out = [{ name: base === w.fm.home ? w.fm.home.split("/").pop() : I18n.t("Computador"), path: base }]
                                    let acc = base === "/" ? "" : base
                                    for (const part of s.path.slice(base.length).split("/").filter(x => x)) { acc += "/" + part; out.push({ name: part, path: acc }) }
                                    out[out.length - 1].item = true
                                    return out
                                }
                                return c
                            }
                            Row {
                                required property var modelData
                                required property int index
                                height: pathRow.height
                                spacing: 3
                                Text { visible: index > 0; anchors.verticalCenter: parent.verticalCenter; text: "›"; color: Finder.text3; font.family: w.fm.font; font.pixelSize: 13 }
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: pcRow.implicitWidth + 10; height: 22; radius: 6
                                    color: pcA.containsMouse ? Qt.alpha(Finder.fg, 0.08) : "transparent"
                                    Row {
                                        id: pcRow
                                        anchors.centerIn: parent
                                        spacing: 5
                                        Image {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 15; height: 15; sourceSize: Qt.size(30, 30)
                                            source: Finder.icon(modelData.item && !(w.fm.focusEntry?.dir) ? (w.fm.focusEntry?.icon?.[0] ?? "text-x-generic") : modelData.path === w.fm.home ? "user-home" : modelData.path === "/" ? "drive-harddisk" : "folder", "folder")
                                        }
                                        Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.name; color: Finder.text2; font.family: w.fm.font; font.pixelSize: 12 }
                                    }
                                    MouseArea {
                                        id: pcA; anchors.fill: parent; hoverEnabled: true
                                        onClicked: modelData.item ? null : w.fm.navigate(modelData.path)
                                        onDoubleClicked: if (modelData.item) w.fm.openItem(w.fm.focusEntry)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---- Barra de status (Ctrl+/) ----
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                visible: w.fm.showStatusBar
                Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Qt.alpha(Finder.fg, w.fm.showPathBar ? 0 : 0.08) }
                Text {
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 300); elide: Text.ElideRight
                    text: {
                        const fm = w.fm, n = fm.entries.length, s = fm.selectedList
                        let t = s.length ? s.length + I18n.t(" de ") + n + I18n.t(" selecionado") + (s.length === 1 ? "" : "s")
                              : fm.searching ? n + I18n.t(" resultado") + (n === 1 ? "" : "s") + (fm.searchDone ? "" : "…")
                              : n + (n === 1 ? " item" : I18n.t(" itens"))
                        if (s.length) {
                            const files = s.filter(e => !e.dir)
                            if (files.length) t += " (" + fm.human(files.reduce((a, e) => a + e.size, 0)) + ")"
                        }
                        if (w.freeBytes > 0 && fm.path.startsWith("/")) t += ", " + fm.human(w.freeBytes) + I18n.t(" disponíveis")
                        return t
                    }
                    color: Finder.text2; font.family: w.fm.font; font.pixelSize: 12; font.features: { "tnum": 1 }
                }
                Text {
                    anchors.left: parent.left; anchors.leftMargin: 16; anchors.verticalCenter: parent.verticalCenter
                    visible: w.fm.listing.trash && w.fm.entries.length > 0
                    text: I18n.t("<u>Esvaziar lixeira</u>"); textFormat: Text.StyledText
                    color: Finder.red; font.family: w.fm.font; font.pixelSize: 12
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: w.fm.askDelete("all") }
                }
                // Tamanho dos ícones (visualização Ícones), à direita como no Finder
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                    visible: w.fm.viewMode === "icons"
                    spacing: 8
                    Text { text: "󰕰"; color: Finder.text3; font.family: w.fm.iconFont; font.pixelSize: 11; anchors.verticalCenter: parent.verticalCenter }
                    Item {
                        width: 110; height: 20
                        readonly property real f: (w.fm.iconSize - 32) / 224
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.alpha(Finder.fg, 0.15) }
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.f * parent.width; height: 4; radius: 2; color: Finder.accent }
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; x: parent.f * parent.width - 7; width: 14; height: 14; radius: 7; color: "white"; border.width: 1; border.color: Qt.alpha("black", 0.15) }
                        MouseArea {
                            anchors.fill: parent
                            function set(mx) { w.fm.iconSize = Math.round((32 + Math.max(0, Math.min(1, mx / width)) * 224) / 8) * 8 }
                            onPressed: m => set(m.x)
                            onPositionChanged: m => { if (pressed) set(m.x) }
                        }
                    }
                    Text { text: "󰕰"; color: Finder.text3; font.family: w.fm.iconFont; font.pixelSize: 16; anchors.verticalCenter: parent.verticalCenter }
                }
            }
            // ---- Escolhendo arquivos para outro app: Cancelar / Abrir ----
            Rectangle {
                visible: w.fm.picking
                Layout.fillWidth: true
                Layout.preferredHeight: 64
                color: Finder.s1
                Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Finder.s3 }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20; anchors.rightMargin: 16
                    spacing: 10
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        readonly property int n: w.fm.pickChosen.length
                        text: n ? (n === 1 ? w.fm.pickChosen[0].name : n + I18n.t(" arquivos escolhidos"))
                                : (w.fm.pick?.multiple ? I18n.t("Ctrl + clique para escolher vários · Ctrl+A escolhe todos")
                                                       : I18n.t("Escolha um arquivo"))
                        color: n ? Finder.fg : Finder.text3
                        font.family: w.fm.font; font.pixelSize: 13
                    }
                    Rectangle {
                        Layout.preferredWidth: cancelT.implicitWidth + 36; Layout.preferredHeight: 36; radius: 8
                        color: cancelA.containsMouse ? Finder.s4 : Finder.s3
                        Text { id: cancelT; anchors.centerIn: parent; text: I18n.t("Cancelar"); color: Finder.fg; font.family: w.fm.font; font.pixelSize: 13 }
                        MouseArea { id: cancelA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: w.fm.finishPick(null) }
                    }
                    Rectangle {
                        readonly property bool ok: w.fm.pickChosen.length > 0
                        Layout.preferredWidth: openT.implicitWidth + 40; Layout.preferredHeight: 36; radius: 8
                        opacity: ok ? 1 : 0.45
                        color: openA.containsMouse && ok ? Qt.darker(Finder.accent, 1.12) : Finder.accent
                        Text {
                            id: openT; anchors.centerIn: parent
                            text: w.fm.pickChosen.length > 1 ? I18n.t("Abrir") + " (" + w.fm.pickChosen.length + ")" : I18n.t("Abrir")
                            color: Finder.accentText; font.family: w.fm.font; font.pixelSize: 13; font.bold: true
                        }
                        MouseArea { id: openA; anchors.fill: parent; hoverEnabled: true; cursorShape: parent.ok ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (parent.ok) w.fm.confirmPick() }
                    }
                }
            }
        }
    }

    // ---- Arrastar arquivos ----
    // O arraste é da janela: assim ele continua mesmo quando a pasta abre sozinha
    // (segurar em cima de uma pasta, de um lugar da barra lateral ou de uma aba)
    property var dragPaths: []
    property bool dragging: false
    function beginDrag() {
        dragPaths = fm.selectedList.map(e => e.path)
        ghostItem.count = dragPaths.length
        dragging = true
        ghostItem.Drag.active = true
    }
    function endDrag(m) {
        if (!dragging) return
        dragging = false
        // Como no Mac: Alt (Option) copia, Ctrl+Alt cria atalho; Ctrl também copia
        ghostItem.aliasMode = (m & Qt.AltModifier) !== 0 && (m & Qt.ControlModifier) !== 0
        ghostItem.copyMode = !ghostItem.aliasMode && (m & (Qt.ControlModifier | Qt.AltModifier)) !== 0
        ghostItem.Drag.drop()
        ghostItem.Drag.active = false
    }
    Item {
        anchors.fill: parent
        z: 999
        PointHandler {
            id: tracker
            acceptedButtons: Qt.LeftButton
            onPointChanged: if (w.dragging) { ghostItem.x = point.position.x - ghostItem.width / 2; ghostItem.y = point.position.y - ghostItem.height / 2 }
            onActiveChanged: if (!active && w.dragging) w.endDrag(w.mods)
        }
    }

    // "Fantasma" que acompanha o mouse ao arrastar arquivos
    readonly property alias ghost: ghostItem
    Rectangle {
        id: ghostItem
        property int count: 0
        property bool copyMode: false
        property bool aliasMode: false
        visible: Drag.active
        z: 95
        width: 46; height: 46; radius: 23
        color: Finder.accent
        Drag.keys: ["files"]
        Drag.hotSpot.x: width / 2
        Drag.hotSpot.y: height / 2
        Text { anchors.centerIn: parent; text: ghostItem.count; color: Finder.accentText; font.family: w.fm.font; font.pixelSize: 16; font.bold: true }
    }

    Markup { fm: w.fm; anchors.fill: parent }
    ViewOptions { fm: w.fm; anchors.fill: parent }
    SettingsPanel { fm: w.fm; anchors.fill: parent }
    ContextMenu { id: ctx; fm: w.fm; anchors.fill: parent }
    Dialogs { fm: w.fm; anchors.fill: parent }
    QuickLook { fm: w.fm; anchors.fill: parent }
    ArchiveView { fm: w.fm; anchors.fill: parent }

    // Trabalhos em andamento (copiar, mover, compactar...), com Cancelar
    Column {
        anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 20
        anchors.bottomMargin: 48
        spacing: 8
        z: 60
        Repeater {
            model: Object.values(w.fm.jobs)
            Rectangle {
                required property var modelData
                width: 300; height: 58; radius: ShellState.rLg; color: Finder.s2
                border.width: 1; border.color: Finder.s4
                Column {
                    x: 16; y: 11; width: parent.width - 60; spacing: 9
                    Text {
                        width: parent.width; elide: Text.ElideMiddle
                        text: modelData.name + (modelData.total ? "  ·  " + Math.round(100 * modelData.done / modelData.total) + "%" : "")
                        color: Finder.fg; font.family: w.fm.font; font.pixelSize: 12
                    }
                    Rectangle {
                        width: parent.width; height: 4; radius: 2; color: Finder.s4; clip: true
                        Rectangle {
                            height: parent.height; radius: 2; color: Finder.accent
                            width: modelData.total ? parent.width * modelData.done / modelData.total : parent.width * 0.3
                            // Sem total conhecido: barra indo e voltando
                            SequentialAnimation on x {
                                running: !modelData.total; loops: Animation.Infinite
                                NumberAnimation { from: 0; to: 160; duration: 800; easing.type: Easing.InOutQuad }
                                NumberAnimation { from: 160; to: 0; duration: 800; easing.type: Easing.InOutQuad }
                            }
                        }
                    }
                }
                Rectangle {
                    anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                    width: 26; height: 26; radius: 13
                    color: jxA.containsMouse ? Finder.s4 : "transparent"
                    Text { anchors.centerIn: parent; text: "󰅙"; color: Finder.text2; font.family: w.fm.iconFont; font.pixelSize: 16 }
                    MouseArea { id: jxA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: w.fm.cancelJob(modelData.job) }
                    OTip { text: I18n.t("Cancelar"); shown: jxA.containsMouse }
                }
            }
        }
    }

    // Aviso (com "Desfazer" quando dá)
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 48
        z: 70
        visible: opacity > 0
        opacity: w.fm.toast ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        width: Math.min(toastRow.implicitWidth + 40, parent.width - 80); height: 42; radius: 21
        color: Finder.s2
        Row {
            id: toastRow
            anchors.centerIn: parent
            spacing: 14
            Text { text: w.fm.toast; color: Finder.fg; font.family: w.fm.font; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
            Text {
                visible: w.fm.toastUndo
                text: I18n.t("<u>Desfazer</u>"); textFormat: Text.StyledText
                color: Finder.accent; font.family: w.fm.font; font.pixelSize: 13; font.bold: true; anchors.verticalCenter: parent.verticalCenter
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: w.fm.undo() }
            }
        }
    }
}
