// Conteúdo da janela do app Arquivos: barra lateral, abas, barra de
// ferramentas (caminho, busca, visualizações), a visualização escolhida,
// o painel de pré-visualização e a barra de status. Atalhos de teclado aqui.
import QtQuick
import QtQuick.Layouts
import "../services"
import "../kit"

Item {
    id: w
    property var fm
    focus: true

    Connections { target: w.fm; function onFocusMain() { w.forceActiveFocus() } }
    Component.onCompleted: forceActiveFocus()

    // Atalhos de teclado (como no Nautilus/Finder)
    Keys.onPressed: e => {
        const fm = w.fm
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier, alt = e.modifiers & Qt.AltModifier
        const n = fm.entries.length, i = fm.anchor
        const cols = fm.viewMode === "icons" ? Math.max(1, views.columns) : 1
        let handled = true
        if (fm.dialog) { if (e.key === Qt.Key_Escape) fm.closeDialog(); else handled = false }
        else if (fm.quickLook && (e.key === Qt.Key_Space || e.key === Qt.Key_Escape)) fm.quickLook = false
        else if (ctrl && e.key === Qt.Key_C) fm.copySel(false)
        else if (ctrl && e.key === Qt.Key_X) fm.copySel(true)
        else if (ctrl && e.key === Qt.Key_V) fm.paste()
        else if (ctrl && e.key === Qt.Key_A) fm.selectAll()
        else if (ctrl && e.key === Qt.Key_Z) fm.undo()
        else if (ctrl && e.key === Qt.Key_T) fm.newTab(fm.path)
        else if (ctrl && e.key === Qt.Key_W) fm.closeTab(fm.cur)
        else if (ctrl && e.key === Qt.Key_H) fm.showHidden = !fm.showHidden
        else if (ctrl && e.key === Qt.Key_F) searchInput.forceActiveFocus()
        else if (ctrl && e.key === Qt.Key_L) pathEdit.start()
        else if (ctrl && e.key === Qt.Key_I) fm.askInfo()
        else if (ctrl && shift && e.key === Qt.Key_N) fm.newFolder()
        else if (ctrl && e.key >= Qt.Key_1 && e.key <= Qt.Key_4) fm.viewMode = ["icons", "list", "columns", "gallery"][e.key - Qt.Key_1]
        else if (ctrl && (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal)) fm.iconSize = Math.min(160, fm.iconSize + 16)
        else if (ctrl && e.key === Qt.Key_Minus) fm.iconSize = Math.max(40, fm.iconSize - 16)
        else if (ctrl && e.key === Qt.Key_Tab) fm.setTab((fm.cur + 1) % fm.tabs.length)
        else if (alt && e.key === Qt.Key_Left) fm.goBack()
        else if (alt && e.key === Qt.Key_Right) fm.goFwd()
        else if (alt && e.key === Qt.Key_Up) fm.goUp()
        else if (e.key === Qt.Key_Backspace) fm.goUp()
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) fm.openSelected()
        else if (e.key === Qt.Key_Delete) (shift ? fm.askDelete(fm.selectedList) : fm.trashSel())
        else if (e.key === Qt.Key_F2 && fm.focusEntry) fm.askRename(fm.focusEntry)
        else if (e.key === Qt.Key_Space && fm.focusEntry) fm.quickLook = true
        else if (e.key === Qt.Key_Escape) { if (fm.searching) fm.clearSearch(); else if (fm.picking && !fm.selectedList.length) fm.finishPick(null); else fm.clearSel() }
        // Setas: grade/galeria andam para os lados; colunas: esquerda sobe, direita entra na pasta
        else if (e.key === Qt.Key_Right) {
            if (fm.viewMode === "columns") { if (fm.focusEntry?.dir) fm.openItem(fm.focusEntry) }
            else fm.selectIndex(i < 0 ? 0 : Math.min(n - 1, i + 1))
        }
        else if (e.key === Qt.Key_Left) {
            if (fm.viewMode === "columns") fm.goUp()
            else fm.selectIndex(Math.max(0, i - 1))
        }
        else if (e.key === Qt.Key_Down) fm.selectIndex(i < 0 ? 0 : Math.min(n - 1, i + (fm.viewMode === "gallery" ? 1 : cols)))
        else if (e.key === Qt.Key_Up) fm.selectIndex(i < 0 ? 0 : Math.max(0, i - (fm.viewMode === "gallery" ? 1 : cols)))
        else if (e.key === Qt.Key_Home) fm.selectIndex(0)
        else if (e.key === Qt.Key_End) fm.selectIndex(n - 1)
        else handled = false
        e.accepted = handled
    }

    component ToolBtn: Rectangle {
        id: tb
        property string icon
        property string tip: ""
        property bool on: false
        signal activated()
        // botão de barra de ferramentas do macOS: retângulo suave, ligado = cinza mais claro
        implicitWidth: 32; implicitHeight: 30; radius: 7
        opacity: enabled ? 1 : 0.35
        color: on ? Qt.alpha(ShellState.fg, ShellState.light ? 0.14 : 0.2) : tbArea.containsMouse ? Qt.alpha(ShellState.fg, 0.08) : "transparent"
        Behavior on color { ColorAnimation { duration: Kit.durFast } }
        Text { anchors.centerIn: parent; text: tb.icon; color: ShellState.fg; font.family: w.fm.iconFont; font.pixelSize: 16 }
        MouseArea { id: tbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tb.activated() }
        Rectangle {
            visible: tbArea.containsMouse && tb.tip !== ""
            z: 20; y: parent.height + 6; anchors.horizontalCenter: parent.horizontalCenter
            width: tipT.implicitWidth + 18; height: 24; radius: 12; color: ShellState.s4
            Text { id: tipT; anchors.centerIn: parent; text: tb.tip; color: ShellState.fg; font.family: w.fm.font; font.pixelSize: 12 }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ================= Barra lateral =================
        Sidebar {
            // Mais estreita quando a janela é pequena (monitor do notebook)
            Layout.preferredWidth: w.width >= 1000 ? 230 : 190
            Layout.maximumWidth: w.width >= 1000 ? 230 : 190
            Layout.fillWidth: false
            Layout.fillHeight: true
            Layout.margins: 8
            Layout.rightMargin: 0
            fm: w.fm
        }

        // ================= Conteúdo =================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // ---- Abas (só com mais de uma) ----
            Row {
                Layout.fillWidth: true
                Layout.topMargin: 10
                Layout.leftMargin: 8
                visible: w.fm.tabs.length > 1
                spacing: 6
                Repeater {
                    model: w.fm.tabs
                    Rectangle {
                        id: tab
                        required property var modelData
                        required property int index
                        readonly property bool sel: index === w.fm.cur
                        readonly property string title: modelData.path === w.fm.home ? I18n.t("Início")
                            : modelData.path.startsWith("trash") ? I18n.t("Lixeira")
                            : modelData.path.startsWith("tag:") ? w.fm.tagLabel(modelData.path.slice(4))
                            : (modelData.path.split("/").filter(x => x).pop() || "/")
                        width: Math.min(220, tabText.implicitWidth + 60); height: 28; radius: 7
                        color: sel ? Qt.alpha(ShellState.fg, 0.12) : tabArea.containsMouse ? Qt.alpha(ShellState.fg, 0.06) : "transparent"
                        Text {
                            id: tabText
                            x: 16; anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, 160); elide: Text.ElideRight
                            text: tab.title
                            color: tab.sel ? ShellState.fg : ShellState.textDim
                            font.family: w.fm.font; font.pixelSize: 13
                        }
                        MouseArea {
                            id: tabArea; anchors.fill: parent; hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            onClicked: m => m.button === Qt.MiddleButton ? w.fm.closeTab(tab.index) : w.fm.setTab(tab.index)
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                            text: "󰅖"
                            color: xa.containsMouse ? ShellState.fg : ShellState.textFaint
                            font.family: w.fm.iconFont; font.pixelSize: 14
                            MouseArea { id: xa; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: w.fm.closeTab(tab.index) }
                        }
                    }
                }
                ToolBtn { implicitWidth: 34; implicitHeight: 34; icon: "󰐕"; tip: I18n.t("Nova aba (Ctrl+T)"); onActivated: w.fm.newTab(w.fm.path) }
            }

            // ---- Barra de ferramentas ----
            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 12
                Layout.bottomMargin: 8
                spacing: 6

                ToolBtn { icon: "󰁍"; tip: I18n.t("Voltar"); enabled: (w.fm.tabs[w.fm.cur]?.back.length ?? 0) > 0; onActivated: w.fm.goBack() }
                ToolBtn { icon: "󰁔"; tip: I18n.t("Avançar"); enabled: (w.fm.tabs[w.fm.cur]?.fwd.length ?? 0) > 0; onActivated: w.fm.goFwd() }

                // Caminho: partes clicáveis; clique no vazio (ou Ctrl+L) para digitar
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30; radius: 8
                    color: Qt.alpha(ShellState.fg, 0.07)
                    clip: true
                    MouseArea { anchors.fill: parent; onClicked: pathEdit.start() }
                    Row {
                        visible: !pathEdit.visible
                        x: 8; anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Repeater {
                            model: w.fm.crumbs
                            Row {
                                required property var modelData
                                required property int index
                                spacing: 2
                                Text { visible: index > 0; text: "›"; color: ShellState.textFaint; font.family: w.fm.font; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
                                Rectangle {
                                    readonly property bool last: index === w.fm.crumbs.length - 1
                                    width: cText.implicitWidth + 16; height: 30; radius: 15
                                    color: cArea.containsMouse ? ShellState.s2 : "transparent"
                                    Text {
                                        id: cText
                                        anchors.centerIn: parent
                                        text: modelData.name
                                        color: parent.last ? ShellState.fg : ShellState.textDim
                                        font.family: w.fm.font; font.pixelSize: 13; font.bold: parent.last
                                    }
                                    MouseArea { id: cArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: w.fm.navigate(modelData.path) }
                                }
                            }
                        }
                    }
                    TextInput {
                        id: pathEdit
                        visible: false
                        anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 18
                        verticalAlignment: TextInput.AlignVCenter
                        color: ShellState.fg; font.family: w.fm.font; font.pixelSize: 13; clip: true
                        selectByMouse: true
                        function start() { text = w.fm.path; visible = true; selectAll(); forceActiveFocus() }
                        function stop() { visible = false; w.forceActiveFocus() }
                        onAccepted: { const p = text.trim().replace(/^~/, w.fm.home); stop(); w.fm.navigate(p) }
                        Keys.onEscapePressed: stop()
                        onActiveFocusChanged: if (!activeFocus) visible = false
                    }
                }

                // Busca (na pasta atual e subpastas)
                Rectangle {
                    implicitWidth: searchInput.activeFocus || w.fm.searching ? 240 : 150
                    Behavior on implicitWidth { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    implicitHeight: 30; radius: 8
                    color: Qt.alpha(ShellState.fg, 0.07)
                    Text { x: 9; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: ShellState.textFaint; font.family: w.fm.iconFont; font.pixelSize: 15 }
                    TextInput {
                        id: searchInput
                        anchors.fill: parent; anchors.leftMargin: 30; anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        color: ShellState.fg; font.family: w.fm.font; font.pixelSize: 13; clip: true
                        text: w.fm.query
                        onTextEdited: w.fm.query = text
                        Keys.onEscapePressed: { w.fm.clearSearch(); w.forceActiveFocus() }
                        Keys.onDownPressed: { w.forceActiveFocus(); w.fm.selectIndex(0) }
                        Keys.onReturnPressed: { w.forceActiveFocus(); w.fm.selectIndex(0) }
                        Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Buscar"); color: ShellState.textFaint; font: parent.font }
                    }
                }

                // Visualizações (como no Finder)
                Rectangle {
                    implicitWidth: viewRow.implicitWidth + 4; implicitHeight: 30; radius: 8
                    color: Qt.alpha(ShellState.fg, 0.07)
                    Row {
                        id: viewRow
                        anchors.centerIn: parent
                        Repeater {
                            model: [["icons", "󰕰", I18n.t("Ícones (Ctrl+1)")], ["list", "󰉹", I18n.t("Lista (Ctrl+2)")],
                                    ["columns", "󰠵", I18n.t("Colunas (Ctrl+3)")], ["gallery", "󰋩", I18n.t("Galeria (Ctrl+4)")]]
                            ToolBtn {
                                required property var modelData
                                implicitWidth: 34; implicitHeight: 26; radius: 6
                                icon: modelData[1]; tip: modelData[2]
                                on: w.fm.viewMode === modelData[0]
                                onActivated: w.fm.viewMode = modelData[0]
                            }
                        }
                    }
                }
                ToolBtn { icon: "󰒺"; tip: I18n.t("Ordenar e exibir"); on: sortMenu.visible; onActivated: sortMenu.visible = !sortMenu.visible }
                ToolBtn { icon: "󰈈"; tip: I18n.t("Painel de informações"); on: w.fm.showPreview; onActivated: w.fm.showPreview = !w.fm.showPreview }
            }

            // ---- Área principal ----
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Item {
                    id: views
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    readonly property int columns: iconsLoader.item?.columns ?? 1

                    // Fundo: clique no vazio limpa a seleção; botão direito = menu da pasta
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: m => {
                            w.forceActiveFocus()
                            sortMenu.visible = false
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
                            color: ShellState.s4; font.family: w.fm.iconFont; font.pixelSize: 56
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: w.fm.searching ? (w.fm.searchDone ? I18n.t("Nada encontrado") : I18n.t("Procurando..."))
                                : w.fm.listing.trash ? I18n.t("A lixeira está vazia") : I18n.t("Pasta vazia")
                            color: ShellState.textFaint; font.family: w.fm.font; font.pixelSize: 14
                        }
                    }
                }

                PreviewPane {
                    visible: w.fm.showPreview && w.fm.viewMode !== "gallery" && w.width >= 1000   // sem espaço, some
                    Layout.preferredWidth: 280
                    Layout.maximumWidth: 280
                    Layout.fillWidth: false
                    Layout.fillHeight: true
                    fm: w.fm
                }
            }

            // ---- Barra de status ----
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 20; Layout.rightMargin: 16
                Layout.preferredHeight: 34
                spacing: 12
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: {
                        const fm = w.fm, n = fm.entries.length, s = fm.selectedList
                        let t = fm.searching ? n + I18n.t(" resultado") + (n === 1 ? "" : "s") + (fm.searchDone ? "" : "...")
                                             : n + (n === 1 ? " item" : I18n.t(" itens"))
                        if (s.length) {
                            t += "  ·  " + s.length + I18n.t(" selecionado") + (s.length === 1 ? "" : "s")
                            const files = s.filter(e => !e.dir)
                            if (files.length) t += " (" + fm.human(files.reduce((a, e) => a + e.size, 0)) + ")"
                        }
                        return t
                    }
                    color: ShellState.textFaint; font.family: w.fm.font; font.pixelSize: 12
                }
                Text {
                    visible: w.fm.listing.trash && w.fm.entries.length > 0
                    text: I18n.t("<u>Esvaziar lixeira</u>"); textFormat: Text.StyledText
                    color: ShellState.red; font.family: w.fm.font; font.pixelSize: 12
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: w.fm.askDelete("all") }
                }
                // Tamanho dos ícones (visualização Ícones)
                Row {
                    visible: w.fm.viewMode === "icons"
                    spacing: 8
                    Text { text: "󰕰"; color: ShellState.textFaint; font.family: w.fm.iconFont; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                    Item {
                        width: 110; height: 20
                        readonly property real f: (w.fm.iconSize - 40) / 120
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: ShellState.s4 }
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.f * parent.width; height: 4; radius: 2; color: ShellState.accent }
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; x: parent.f * parent.width - 6; width: 12; height: 12; radius: 6; color: ShellState.fg }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            function set(mx) { w.fm.iconSize = Math.round((40 + Math.max(0, Math.min(1, mx / width)) * 120) / 8) * 8 }
                            onPressed: m => set(m.x)
                            onPositionChanged: m => { if (pressed) set(m.x) }
                        }
                    }
                }
            }
            // ---- Escolhendo arquivos para outro app: Cancelar / Abrir ----
            Rectangle {
                visible: w.fm.picking
                Layout.fillWidth: true
                Layout.preferredHeight: 64
                color: ShellState.s1
                Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: ShellState.s3 }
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
                        color: n ? ShellState.fg : ShellState.textFaint
                        font.family: w.fm.font; font.pixelSize: 13
                    }
                    Rectangle {
                        Layout.preferredWidth: cancelT.implicitWidth + 36; Layout.preferredHeight: 36; radius: 8
                        color: cancelA.containsMouse ? ShellState.s4 : ShellState.s3
                        Text { id: cancelT; anchors.centerIn: parent; text: I18n.t("Cancelar"); color: ShellState.fg; font.family: w.fm.font; font.pixelSize: 13 }
                        MouseArea { id: cancelA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: w.fm.finishPick(null) }
                    }
                    Rectangle {
                        readonly property bool ok: w.fm.pickChosen.length > 0
                        Layout.preferredWidth: openT.implicitWidth + 40; Layout.preferredHeight: 36; radius: 8
                        opacity: ok ? 1 : 0.45
                        color: openA.containsMouse && ok ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent
                        Text {
                            id: openT; anchors.centerIn: parent
                            text: w.fm.pickChosen.length > 1 ? I18n.t("Abrir") + " (" + w.fm.pickChosen.length + ")" : I18n.t("Abrir")
                            color: ShellState.onAccent; font.family: w.fm.font; font.pixelSize: 13; font.bold: true
                        }
                        MouseArea { id: openA; anchors.fill: parent; hoverEnabled: true; cursorShape: parent.ok ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (parent.ok) w.fm.confirmPick() }
                    }
                }
            }
        }
    }

    // Ordenar e exibir
    Rectangle {
        id: sortMenu
        visible: false
        z: 50
        anchors.right: parent.right; anchors.rightMargin: 60
        y: (w.fm.tabs.length > 1 ? 44 : 0) + 62
        width: 240; height: sortCol.implicitHeight + 16; radius: ShellState.rLg
        color: ShellState.s2
        border.width: 1; border.color: ShellState.s4
        Column {
            id: sortCol
            x: 8; y: 8; width: parent.width - 16
            Text { x: 12; topPadding: 4; bottomPadding: 6; text: I18n.t("Ordenar por"); color: ShellState.textFaint; font.family: w.fm.font; font.pixelSize: 12 }
            Repeater {
                model: [["name", I18n.t("Nome")], ["mtime", I18n.t("Data de modificação")], ["size", I18n.t("Tamanho")], ["type", I18n.t("Tipo")]]
                Rectangle {
                    required property var modelData
                    width: sortCol.width; height: 36; radius: ShellState.rSm
                    color: sArea.containsMouse ? ShellState.s4 : "transparent"
                    Text {
                        x: 12; anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData[1]
                        color: w.fm.sortKey === parent.modelData[0] ? ShellState.accent : ShellState.fg
                        font.family: w.fm.font; font.pixelSize: 13
                    }
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                        visible: w.fm.sortKey === parent.modelData[0]
                        text: w.fm.sortAsc ? "󰅃" : "󰅀"
                        color: ShellState.accent; font.family: w.fm.iconFont; font.pixelSize: 14
                    }
                    MouseArea {
                        id: sArea; anchors.fill: parent; hoverEnabled: true
                        onClicked: {
                            const k = parent.modelData[0]
                            if (w.fm.sortKey === k) w.fm.sortAsc = !w.fm.sortAsc
                            else { w.fm.sortKey = k; w.fm.sortAsc = k === "name" || k === "type" }
                        }
                    }
                }
            }
            Rectangle { width: sortCol.width; height: 1; color: ShellState.s4 }
            Rectangle {
                width: sortCol.width; height: 36; radius: ShellState.rSm
                color: hArea.containsMouse ? ShellState.s4 : "transparent"
                Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Mostrar arquivos ocultos"); color: ShellState.fg; font.family: w.fm.font; font.pixelSize: 13 }
                Text { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; visible: w.fm.showHidden; text: "󰄬"; color: ShellState.accent; font.family: w.fm.iconFont; font.pixelSize: 14 }
                MouseArea { id: hArea; anchors.fill: parent; hoverEnabled: true; onClicked: w.fm.showHidden = !w.fm.showHidden }
            }
        }
    }

    // "Fantasma" que acompanha o mouse ao arrastar arquivos
    readonly property alias ghost: ghostItem
    Rectangle {
        id: ghostItem
        property int count: 0
        property bool copyMode: false
        visible: Drag.active
        z: 95
        width: 46; height: 46; radius: 23
        color: ShellState.accent
        Drag.keys: ["files"]
        Drag.hotSpot.x: width / 2
        Drag.hotSpot.y: height / 2
        Text { anchors.centerIn: parent; text: ghostItem.count; color: ShellState.onAccent; font.family: w.fm.font; font.pixelSize: 16; font.bold: true }
    }

    ContextMenu { id: ctx; fm: w.fm; anchors.fill: parent }
    Dialogs { fm: w.fm; anchors.fill: parent }
    QuickLook { fm: w.fm; anchors.fill: parent }
    ArchiveView { fm: w.fm; anchors.fill: parent }

    // Trabalhos em andamento (copiar, mover, compactar...)
    Column {
        anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 20
        anchors.bottomMargin: 48
        spacing: 8
        z: 60
        Repeater {
            model: Object.values(w.fm.jobs)
            Rectangle {
                required property var modelData
                width: 280; height: 58; radius: ShellState.rLg; color: ShellState.s2
                border.width: 1; border.color: ShellState.s4
                Column {
                    x: 16; y: 11; width: parent.width - 32; spacing: 9
                    Text {
                        width: parent.width; elide: Text.ElideMiddle
                        text: modelData.name + (modelData.total ? "  ·  " + Math.round(100 * modelData.done / modelData.total) + "%" : "")
                        color: ShellState.fg; font.family: w.fm.font; font.pixelSize: 12
                    }
                    Rectangle {
                        width: parent.width; height: 4; radius: 2; color: ShellState.s4; clip: true
                        Rectangle {
                            height: parent.height; radius: 2; color: ShellState.accent
                            width: modelData.total ? parent.width * modelData.done / modelData.total : parent.width * 0.3
                            // Sem total conhecido: barra indo e voltando
                            SequentialAnimation on x {
                                running: !modelData.total; loops: Animation.Infinite
                                NumberAnimation { from: 0; to: 170; duration: 800; easing.type: Easing.InOutQuad }
                                NumberAnimation { from: 170; to: 0; duration: 800; easing.type: Easing.InOutQuad }
                            }
                        }
                    }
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
        color: ShellState.s2
        Row {
            id: toastRow
            anchors.centerIn: parent
            spacing: 14
            Text { text: w.fm.toast; color: ShellState.fg; font.family: w.fm.font; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
            Text {
                visible: w.fm.toastUndo
                text: I18n.t("<u>Desfazer</u>"); textFormat: Text.StyledText
                color: ShellState.accent; font.family: w.fm.font; font.pixelSize: 13; font.bold: true; anchors.verticalCenter: parent.verticalCenter
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: w.fm.undo() }
            }
        }
    }
}
