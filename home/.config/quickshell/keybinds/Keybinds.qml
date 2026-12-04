// Guia de atalhos (SUPER + K): todos os atalhos do sistema, lidos de
// hypr/modules/binds.lua (mesmo leitor da página Atalhos das Configurações),
// mais o que se faz com o mouse na ilha. Digite para buscar pela função
// (em português ou inglês), pela tecla ou pela seção. Esc ou SUPER + K fecha.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../services"
import "../kit"

Scope {
    id: root

    property bool shown: false
    property var binds: []
    property string query: ""

    IpcHandler {
        target: "keybinds"
        function toggle(): void { root.shown ? root.close() : root.open() }
    }
    function open() {
        query = ""
        loader.running = true
        shown = true
    }
    function close() { shown = false }

    Process {
        id: loader
        command: ["python3", Paths.lib + "/hyprsettings.py", "binds"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.binds = JSON.parse(text) } catch (e) {} }
        }
    }

    // Gestos com o mouse (não são atalhos do Hyprland, mas também se esquece)
    readonly property var extras: [
        { combo: I18n.t("Clique"), label: I18n.t("Ilha: calendário, clima, agenda e timer") },
        { combo: I18n.t("Clique direito"), label: I18n.t("Ilha: estilo e cores") },
        { combo: I18n.t("Clique"), label: I18n.t("Bolinha da direita: menu rápido") },
        { combo: I18n.t("Clique direito"), label: I18n.t("Bolinha da direita: Wi-Fi") },
        { combo: I18n.t("Clique"), label: I18n.t("Bolinha da esquerda: player") },
        { combo: I18n.t("Clique direito"), label: I18n.t("Bolinha da esquerda: tocar/pausar") },
        { combo: "Esc", label: I18n.t("Fecha qualquer painel da ilha") }
    ]

    // Gestos do touchpad (hypr/modules/input.lua)
    readonly property var gestures: [
        { combo: I18n.t("3 dedos ← →"), label: I18n.t("Trocar de área de trabalho") },
        { combo: I18n.t("3 dedos ↑"), label: I18n.t("Visão geral das janelas") },
        { combo: I18n.t("3 dedos ↓"), label: I18n.t("Busca de apps") },
        { combo: I18n.t("4 dedos ↑"), label: I18n.t("Tela cheia") },
        { combo: I18n.t("4 dedos ↓"), label: I18n.t("Área rascunho (mostrar/esconder)") },
        { combo: I18n.t("Pinça com 3 dedos"), label: I18n.t("Lupa") }
    ]

    // ---------- Busca ----------
    function norm(s) { return (s || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase() }
    readonly property var sections: {
        const q = norm(query.trim())
        const out = [], index = {}
        const add = (section, item) => {
            if (!(section in index)) { index[section] = out.length; out.push({ title: section, items: [] }) }
            out[index[section]].items.push(item)
        }
        for (const b of binds) {
            // Os dois atalhos de wallpaper (vírgula e < no ABNT2) viram um só
            if (b.combo.endsWith("comma") && binds.some(x => x.combo === b.combo.replace("comma", "less"))) continue
            const hay = norm([b.label, b.section, b.combo, pretty(b.combo).join(" "), b.search, b.note].join(" "))
            if (q && !q.split(/\s+/).every(w => hay.includes(w))) continue
            add(b.section, { combo: b.combo, label: b.label })
        }
        for (const g of gestures) {
            const hay = norm([g.label, g.combo, I18n.t("Gestos do touchpad"), "touchpad gesto dedos"].join(" "))
            if (q && !q.split(/\s+/).every(w => hay.includes(w))) continue
            add(I18n.t("Gestos do touchpad"), { combo: g.combo, label: g.label, raw: true })
        }
        for (const e of extras) {
            const hay = norm([e.label, e.combo, I18n.t("Mouse na ilha")].join(" "))
            if (q && !q.split(/\s+/).every(w => hay.includes(w))) continue
            add(I18n.t("Mouse na ilha"), { combo: e.combo, label: e.label, raw: true })
        }
        return out
    }
    // Duas colunas equilibradas pelo número de linhas
    readonly property var columns: {
        const cols = [[], []], size = [0, 0]
        for (const s of sections) {
            const c = size[0] <= size[1] ? 0 : 1
            cols[c].push(s)
            size[c] += s.items.length + 2
        }
        return cols
    }

    // Tecla → texto bonito (as setas e teclas especiais viram símbolos)
    function keyName(k) {
        const names = {
            SUPER: "Super", CTRL: "Ctrl", ALT: "Alt", SHIFT: "Shift", Return: "Enter", space: I18n.t("Espaço"),
            period: ".", comma: ",", less: "<", Escape: "Esc", Tab: "Tab",
            left: "←", right: "→", up: "↑", down: "↓",
            "mouse:272": I18n.t("Arrastar"), "mouse:273": I18n.t("Arrastar (dir.)"),
            mouse_down: I18n.t("Roda ↓"), mouse_up: I18n.t("Roda ↑"),
            XF86AudioRaiseVolume: I18n.t("Volume +"), XF86AudioLowerVolume: I18n.t("Volume −"),
            XF86AudioMute: I18n.t("Mudo"), XF86AudioMicMute: I18n.t("Microfone"),
            XF86MonBrightnessUp: I18n.t("Brilho +"), XF86MonBrightnessDown: I18n.t("Brilho −"),
            XF86AudioNext: "⏭", XF86AudioPrev: "⏮", XF86AudioPlay: "⏯", XF86AudioPause: "⏸"
        }
        return names[k] ?? k
    }
    function pretty(combo) { return combo.split(/\s*\+\s*/).filter(k => k).map(keyName) }

    readonly property var focusedScreen:
        Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

    PanelWindow {
        id: win
        screen: root.focusedScreen
        visible: root.shown || card.opacity > 0
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "orbe-keybinds"
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"

        // Fundo escurecido (clique fora fecha)
        Rectangle {
            anchors.fill: parent
            color: ShellState.bg
            opacity: root.shown ? 0.55 : 0
            Behavior on opacity { NumberAnimation { duration: 220 } }
            MouseArea { anchors.fill: parent; onClicked: root.close() }
        }

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(parent.width - 80, 860)
            height: Math.min(parent.height - 80, 660)
            radius: 28
            color: ShellState.panel
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.96
            Behavior on opacity { NumberAnimation { duration: 200 } }
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#80000000"
                shadowBlur: 1.0
                blurMax: 32
                shadowVerticalOffset: 10
            }
            MouseArea { anchors.fill: parent }   // não deixa o clique passar para o fundo

            // ---- Cabeçalho: título e busca ----
            RowLayout {
                id: header
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 28 }
                spacing: 18
                Text {
                    text: I18n.t("Atalhos")
                    color: ShellState.fg
                    font.family: ShellState.uiFont; font.pixelSize: 26; font.bold: true
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 44
                    radius: 22
                    color: ShellState.s0
                    Text {
                        id: glass
                        x: 16; anchors.verticalCenter: parent.verticalCenter
                        text: "󰍉"
                        color: ShellState.textDim
                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18
                    }
                    TextInput {
                        id: search
                        anchors.left: glass.right; anchors.leftMargin: 10
                        anchors.right: parent.right; anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        color: ShellState.fg
                        selectionColor: ShellState.s5
                        font.family: ShellState.uiFont; font.pixelSize: 15
                        clip: true
                        focus: root.shown
                        text: root.query
                        onTextChanged: root.query = text
                        Keys.onEscapePressed: root.close()
                        Keys.onDownPressed: flick.contentY = Math.min(flick.contentHeight - flick.height, flick.contentY + 60)
                        Keys.onUpPressed: flick.contentY = Math.max(0, flick.contentY - 60)
                        Text {
                            visible: search.text === ""
                            text: I18n.t("Buscar por função ou tecla (ex.: gravar, emoji, print)")
                            color: ShellState.textFaint
                            font: search.font
                        }
                    }
                }
                // Editar os atalhos (página das Configurações)
                Rectangle {
                    implicitWidth: editRow.implicitWidth + 28
                    implicitHeight: 44
                    radius: 22
                    color: editArea.containsMouse ? ShellState.s4 : ShellState.s2
                    Behavior on color { ColorAnimation { duration: Kit.durFast } }
                    Row {
                        id: editRow
                        anchors.centerIn: parent
                        spacing: 8
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "󰏫"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Editar"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                    }
                    MouseArea {
                        id: editArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.close()
                            Quickshell.execDetached(["qs", "ipc", "call", "settings", "openPage", "binds"])
                        }
                    }
                }
            }
            // Sempre com o teclado na busca ao abrir
            Connections {
                target: root
                function onShownChanged() { if (root.shown) { search.text = ""; search.forceActiveFocus(); flick.contentY = 0 } }
            }

            Text {
                anchors.centerIn: parent
                visible: root.sections.length === 0
                text: I18n.t("Nenhum atalho encontrado")
                color: ShellState.textDim
                font.family: ShellState.uiFont; font.pixelSize: 14
            }

            // ---- Seções em duas colunas ----
            Flickable {
                id: flick
                anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom
                          leftMargin: 28; rightMargin: 28; topMargin: 20; bottomMargin: 20 }
                contentHeight: cols.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Behavior on contentY { NumberAnimation { duration: 120 } }

                Row {
                    id: cols
                    width: flick.width
                    spacing: 20
                    Repeater {
                        model: root.columns
                        Column {
                            required property var modelData
                            width: (cols.width - cols.spacing) / 2
                            spacing: 18
                            Repeater {
                                model: parent.modelData
                                Column {
                                    required property var modelData
                                    width: parent.width
                                    spacing: 6
                                    Text {
                                        leftPadding: 8
                                        text: modelData.title
                                        color: ShellState.accent
                                        font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true
                                    }
                                    Rectangle {
                                        width: parent.width
                                        height: rows.implicitHeight + 12
                                        radius: ShellState.rXl
                                        color: ShellState.s1
                                        Column {
                                            id: rows
                                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                                            Repeater {
                                                model: modelData.items
                                                Item {
                                                    id: rowItem
                                                    required property var modelData
                                                    width: parent.width
                                                    height: 38
                                                    Text {
                                                        anchors.left: parent.left; anchors.leftMargin: 12
                                                        anchors.right: keys.left; anchors.rightMargin: 10
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: rowItem.modelData.label
                                                        elide: Text.ElideRight
                                                        color: ShellState.fg
                                                        font.family: ShellState.uiFont; font.pixelSize: 13
                                                    }
                                                    // Teclinhas
                                                    Row {
                                                        id: keys
                                                        anchors.right: parent.right; anchors.rightMargin: 8
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        spacing: 4
                                                        Repeater {
                                                            model: rowItem.modelData.raw ? [rowItem.modelData.combo] : root.pretty(rowItem.modelData.combo)
                                                            Rectangle {
                                                                required property string modelData
                                                                width: Math.max(26, keyText.implicitWidth + 14)
                                                                height: 26
                                                                radius: ShellState.rXs
                                                                color: ShellState.s2
                                                                border.width: 1
                                                                border.color: ShellState.s4
                                                                Text {
                                                                    id: keyText
                                                                    anchors.centerIn: parent
                                                                    text: parent.modelData
                                                                    color: ShellState.fgSoft
                                                                    font.family: ShellState.uiFont; font.pixelSize: 12
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
