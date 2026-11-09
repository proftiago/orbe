// Visão geral (SUPER + Tab), como o Mission Control: as áreas de trabalho do
// monitor em foco lado a lado, com as janelas de verdade (ao vivo) nos lugares
// delas. Clique numa janela vai até ela; clique numa área vai até a área;
// arraste uma janela para outra área para mudá-la de lugar; "+" abre uma área
// nova. Digite para filtrar pelo nome (Enter vai para a primeira). Esc fecha.
//   qs ipc call overview toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import "../services"

Scope {
    id: root

    property bool shown: false
    property var mon: null                 // monitor em foco { id, name, x, y, width, height, scale, activeWorkspace }
    property var clients: []
    property var spaces: []                // ids das áreas deste monitor (+ uma vazia no fim)
    property string query: ""
    property var screenAt: null

    IpcHandler {
        target: "overview"
        function toggle(): void { root.shown ? root.close() : root.open() }
    }
    function open() {
        screenAt = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        query = ""
        loader.running = true
    }
    function close() { shown = false }

    // Monitores + janelas + áreas numa chamada só
    Process {
        id: loader
        command: ["sh", "-c", "printf '{\"m\":%s,\"c\":%s,\"w\":%s}' \"$(hyprctl monitors -j)\" \"$(hyprctl clients -j)\" \"$(hyprctl workspaces -j)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                let d
                try { d = JSON.parse(text) } catch (e) { return }
                const m = d.m.find(x => x.name === root.screenAt?.name) ?? d.m.find(x => x.focused) ?? d.m[0]
                root.mon = m
                root.clients = d.c.filter(c => c.mapped && !c.hidden && c.workspace.id > 0)
                const ids = d.w.filter(w => w.id > 0 && w.monitorID === m.id).map(w => w.id).sort((a, b) => a - b)
                // Uma área vazia no fim para mandar janelas (ou ir para uma nova)
                const all = d.w.filter(w => w.id > 0).map(w => w.id)
                let next = d.m.length > 1 && !m.name.startsWith("eDP") ? 6 : 1
                while (all.includes(next)) next++
                root.spaces = ids.concat([next])
                root.shown = true
                Hyprland.refreshToplevels()
            }
        }
    }
    function toplevelFor(address) {
        const a = address.replace(/^0x/, "")
        return Hyprland.toplevels.values.find(t => t.address.replace(/^0x/, "") === a) ?? null
    }
    function iconFor(cls) {
        const e = DesktopEntries.heuristicLookup(cls)
        return Quickshell.iconPath(e?.icon ?? (cls || "").toLowerCase(), true)
    }
    function focusWindow(c) { close(); Hyprland.dispatch(`hl.dsp.focus({ window = "address:${c.address}" })`) }
    function goTo(ws) { close(); Hyprland.dispatch(`hl.dsp.focus({ workspace = ${ws} })`) }
    function moveTo(c, ws) {
        Hyprland.dispatch(`hl.dsp.window.move({ window = "address:${c.address}", workspace = ${ws}, follow = false })`)
        moveLater.restart()
    }
    Timer { id: moveLater; interval: 250; onTriggered: loader.running = true }
    function matches(c) { return !query || (c.title + " " + c.class).toLowerCase().includes(query.toLowerCase()) }
    readonly property var firstMatch: query ? clients.filter(c => matches(c) && spaces.includes(c.workspace.id))[0] ?? null : null

    PanelWindow {
        id: win
        visible: root.shown
        screen: root.screenAt
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "orbe-overview"
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            color: ShellState.bg
            opacity: root.shown ? 0.72 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            MouseArea { anchors.fill: parent; onClicked: root.close() }
        }

        Item {
            anchors.fill: parent
            focus: root.shown
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Escape) { root.close(); e.accepted = true }
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (root.firstMatch) root.focusWindow(root.firstMatch); e.accepted = true }
                else if (e.key === Qt.Key_Backspace) { root.query = root.query.slice(0, -1); e.accepted = true }
                else if (e.text && e.text.trim() && !(e.modifiers & (Qt.ControlModifier | Qt.MetaModifier))) { root.query += e.text; e.accepted = true }
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: 64; anchors.bottomMargin: 30
            anchors.leftMargin: 30; anchors.rightMargin: 30
            spacing: 18

            // Busca (aparece ao digitar)
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: Math.max(260, qText.implicitWidth + 60); implicitHeight: 40; radius: 20
                color: ShellState.s2
                opacity: root.query ? 1 : 0.6
                Text { x: 16; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
                Text {
                    id: qText
                    x: 42; anchors.verticalCenter: parent.verticalCenter
                    text: root.query || I18n.t("Digite para procurar uma janela")
                    color: root.query ? ShellState.fg : ShellState.textFaint
                    font.family: ShellState.uiFont; font.pixelSize: 14
                }
            }

            // Áreas de trabalho
            Item {
                id: board
                Layout.fillWidth: true
                Layout.fillHeight: true
                readonly property int count: root.spaces.length
                readonly property int cols: count <= 3 ? count : count <= 6 ? Math.ceil(count / 2) : 4
                readonly property int rows: Math.ceil(count / Math.max(1, cols))
                readonly property real ar: root.mon ? root.mon.width / root.mon.height : 16 / 9
                // Tamanho de cada área: o maior que couber
                readonly property real cardW: Math.min((width - (cols - 1) * 24) / Math.max(1, cols), ((height - (rows - 1) * 46) / Math.max(1, rows) - 30) * ar)
                readonly property real cardH: cardW / ar
                readonly property real scale: root.mon ? cardW / (root.mon.width / root.mon.scale) : 0.2

                Grid {
                    anchors.centerIn: parent
                    columns: board.cols
                    columnSpacing: 24
                    rowSpacing: 46
                    Repeater {
                        model: root.spaces
                        Column {
                            id: space
                            required property int modelData
                            required property int index
                            readonly property int ws: modelData
                            readonly property bool isNew: index === root.spaces.length - 1 && !root.clients.some(c => c.workspace.id === ws)
                            readonly property bool current: root.mon?.activeWorkspace?.id === ws
                            spacing: 8
                            Rectangle {
                                id: card
                                width: board.cardW; height: board.cardH
                                radius: ShellState.rLg
                                color: space.isNew ? ShellState.s0 : "#111111"
                                border.width: drop.containsDrag ? 3 : space.current ? 2 : 0
                                border.color: drop.containsDrag ? ShellState.accent : Qt.rgba(1, 1, 1, 0.5)
                                clip: true
                                // Fundo: o wallpaper do monitor
                                Image {
                                    anchors.fill: parent
                                    visible: !space.isNew
                                    source: "file://" + ShellState.wallpaperFor(root.mon?.name ?? "")
                                    sourceSize.width: 480
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    opacity: 0.55
                                }
                                Text {
                                    anchors.centerIn: parent
                                    visible: space.isNew
                                    text: "󰐕"
                                    color: ShellState.textFaint
                                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 30
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.goTo(space.ws) }
                                DropArea {
                                    id: drop
                                    anchors.fill: parent
                                    onDropped: d => { if (d.source && d.source.client && d.source.client.workspace.id !== space.ws) root.moveTo(d.source.client, space.ws) }
                                }
                                // Janelas nos lugares delas
                                Repeater {
                                    model: root.clients.filter(c => c.workspace.id === space.ws)
                                    Item {
                                        id: thumb
                                        required property var modelData
                                        readonly property var client: modelData
                                        readonly property bool dim: root.query !== "" && !root.matches(client)
                                        readonly property real ox: root.mon ? root.mon.x : 0
                                        readonly property real oy: root.mon ? root.mon.y : 0
                                        x: (client.at[0] - ox) * board.scale
                                        y: (client.at[1] - oy) * board.scale
                                        width: Math.max(24, client.size[0] * board.scale)
                                        height: Math.max(18, client.size[1] * board.scale)
                                        z: client.floating ? 2 : 1
                                        opacity: dim ? 0.25 : 1
                                        Drag.active: dragArea.drag.active
                                        Drag.source: thumb
                                        Drag.hotSpot.x: width / 2
                                        Drag.hotSpot.y: height / 2
                                        ClippingRectangle {
                                            anchors.fill: parent
                                            radius: ShellState.rSm
                                            color: ShellState.s2
                                            border.width: (root.firstMatch && root.firstMatch.address === thumb.client.address) || dragArea.containsMouse ? 2 : 0
                                            border.color: ShellState.accent
                                            ScreencopyView {
                                                anchors.fill: parent
                                                live: root.shown
                                                captureSource: root.shown ? (root.toplevelFor(thumb.client.address)?.wayland ?? null) : null
                                            }
                                        }
                                        // Ícone do app no canto
                                        Image {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: parent.bottom; anchors.bottomMargin: -10
                                            width: Math.min(34, parent.width / 3); height: width
                                            source: root.iconFor(thumb.client.class)
                                            sourceSize: Qt.size(64, 64)
                                        }
                                        MouseArea {
                                            id: dragArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            drag.target: thumb
                                            property point start
                                            onPressed: start = Qt.point(thumb.x, thumb.y)
                                            onReleased: {
                                                if (drag.active) { thumb.Drag.drop(); thumb.x = start.x; thumb.y = start.y }
                                                else root.focusWindow(thumb.client)
                                            }
                                        }
                                        // Nome ao passar o mouse
                                        Rectangle {
                                            visible: dragArea.containsMouse && !dragArea.drag.active
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: parent.bottom; anchors.topMargin: 14
                                            width: Math.min(260, nameT.implicitWidth + 20); height: 26; radius: 13
                                            color: ShellState.s2; z: 10
                                            Text { id: nameT; anchors.centerIn: parent; width: Math.min(240, implicitWidth); elide: Text.ElideRight; text: thumb.client.title; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11 }
                                        }
                                    }
                                }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: space.isNew ? I18n.t("Nova área") : I18n.t("Área") + " " + space.ws
                                color: space.current ? ShellState.fg : ShellState.textDim
                                font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: space.current
                            }
                        }
                    }
                }
            }
        }
    }
}
