// Barra de apps (dock): escondida; sobe quando o mouse encosta na borda de
// baixo da tela (ou SUPER + Shift + D) e desce ao sair. Os apps fixados e os
// abertos, com um pontinho em quem está aberto. Clique abre (ou vai até a
// janela; de novo, passa para a próxima janela do mesmo app). Botão direito:
// fixar/desafixar, nova janela, fechar. Não sobe com um app em tela cheia.
// Fixados em ~/.local/state/quickshell/…/dock.json.
//   qs ipc call dock toggle
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import "../services"
import "../bar"

Scope {
    id: root

    readonly property var defaults: ["files.desktop", "zen.desktop", "google-chrome.desktop", "kitty.desktop", "orbe-notes.desktop",
                                     "orbe-agenda.desktop", "orbe-tasks.desktop", "orbe-music.desktop", "orbe-photos.desktop",
                                     "orbe-store.desktop", "hypr-settings.desktop"]
    property var pinned: defaults
    property var clients: []
    property bool forced: false            // aberta pelo atalho

    FileView { id: pinFile; path: Quickshell.statePath("dock.json"); blockLoading: true; printErrors: false }
    Component.onCompleted: { try { const p = JSON.parse(pinFile.text() || "null"); if (Array.isArray(p)) pinned = p } catch (e) {} }
    function savePins() { pinFile.setText(JSON.stringify(pinned)) }
    function togglePin(id) { pinned = pinned.includes(id) ? pinned.filter(x => x !== id) : pinned.concat([id]); savePins() }

    IpcHandler {
        target: "dock"
        function toggle(): void { if (!ShellState.dock || ShellState.mac) return; root.forced = !root.forced; if (root.forced) root.refresh() }
    }

    // Janelas abertas (atualiza com os eventos do Hyprland)
    Process {
        id: lister
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { root.clients = JSON.parse(text).filter(c => c.mapped && (c.workspace.id > 0 || c.workspace.name === "special:minimizado")) } catch (e) {} } }
    }
    function refresh() { if (!lister.running) lister.running = true }
    Connections {
        target: Hyprland
        function onRawEvent(e) { if (["openwindow", "closewindow", "movewindow", "activewindowv2", "windowtitlev2"].includes(e.name)) refreshLater.restart() }
    }
    Timer { id: refreshLater; interval: 250; onTriggered: root.refresh() }

    // Um item da barra: { id, name, icon, entry, wins: [janelas] }
    function entryOf(id) { return DesktopEntries.byId(id.replace(/\.desktop$/, "")) }
    // As janelas que são deste app (os do Orbe são reconhecidos pelo título)
    function winsOf(id, entry) {
        const name = (entry?.name ?? "").toLowerCase()
        if (id === "files.desktop" || id === "hypr-settings.desktop" || id.startsWith("orbe-"))
            return clients.filter(c => c.class === "org.quickshell" && c.title.toLowerCase() === name)
        const wm = (entry?.startupClass || id.replace(/\.desktop$/, "")).toLowerCase()
        return clients.filter(c => c.class.toLowerCase() === wm || c.initialClass.toLowerCase() === wm)
    }
    readonly property var items: {
        const out = []
        for (const id of pinned) {
            const e = entryOf(id)
            if (e) out.push({ id: id, name: e.name, icon: e.icon, entry: e, wins: winsOf(id, e), pinned: true })
        }
        // Abertos que não estão fixados
        const used = new Set()
        for (const i of out) for (const w of i.wins) used.add(w.address)
        const extra = {}
        for (const c of clients) {
            if (used.has(c.address) || c.class === "org.quickshell") continue
            const e = DesktopEntries.heuristicLookup(c.class)
            const id = e ? e.id + ".desktop" : c.class
            if (!extra[id]) extra[id] = { id: id, name: e?.name ?? c.class, icon: e?.icon ?? c.class, entry: e, wins: [], pinned: false }
            extra[id].wins.push(c)
        }
        return out.concat(Object.values(extra))
    }
    // Clique: abre; se já aberto, vai até a janela (e alterna entre as dele)
    function activate(it) {
        if (!it.wins.length) { launch(it); return }
        // Minimizada (botão amarelo do estilo Mac): volta para a área de trabalho atual
        const mini = it.wins.find(w => w.workspace.name === "special:minimizado")
        if (mini) {
            const ws = Hyprland.focusedMonitor?.activeWorkspace?.id ?? 1
            Hyprland.dispatch(`hl.dsp.window.move({ workspace = "${ws}", window = "address:${mini.address}" })`)
            Hyprland.dispatch(`hl.dsp.focus({ window = "address:${mini.address}" })`)
            refreshLater.restart()
            return
        }
        const sorted = it.wins.slice().sort((a, b) => a.focusHistoryID - b.focusHistoryID)
        const focusedIdx = sorted.findIndex(w => w.focusHistoryID === 0)
        const w = focusedIdx === 0 && sorted.length > 1 ? sorted[sorted.length - 1] : sorted[0]
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${w.address}" })`)
    }
    function launch(it) { if (it.entry) ShellState.launch(it.entry.command, it.entry.workingDirectory) }
    function closeAll(it) { for (const w of it.wins) Hyprland.dispatch(`hl.dsp.window.close({ window = "address:${w.address}" })`) }

    Variants {
        model: ShellState.dock || ShellState.mac ? Quickshell.screens : []
        Scope {
            id: perScreen
            required property var modelData
            readonly property var hmon: Hyprland.monitors.values.find(m => m.name === modelData.name) ?? null
            readonly property bool fullscreen: hmon?.activeWorkspace?.hasFullscreen ?? false
            property bool hovering: false
            // No estilo Mac o dock fica sempre à vista (e reserva o espaço dele)
            readonly property bool show: !fullscreen && (ShellState.mac || hovering || menu.visible || (root.forced && Hyprland.focusedMonitor?.name === modelData.name))
            onShowChanged: if (show) root.refresh()

            // Faixa invisível na borda de baixo
            PanelWindow {
                screen: perScreen.modelData
                visible: !perScreen.fullscreen && !perScreen.show && !ShellState.mac
                anchors { bottom: true; left: true; right: true }
                implicitHeight: 3
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "orbe-dock-edge"
                color: "transparent"
                MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: showDelay.restart(); onExited: showDelay.stop() }
                Timer { id: showDelay; interval: 180; onTriggered: perScreen.hovering = true }
            }

            PanelWindow {
                id: dockWin
                screen: perScreen.modelData
                visible: perScreen.show || bar.y < dockWin.height
                anchors { bottom: true }
                implicitWidth: bar.width + 40
                implicitHeight: ShellState.mac ? 140 : 96
                exclusionMode: ShellState.mac && !perScreen.fullscreen ? ExclusionMode.Normal : ExclusionMode.Ignore
                exclusiveZone: 76
                // Ampliação do Mac: posição do mouse na janela (-1 = fora)
                property real mx: -1
                HoverHandler {
                    enabled: ShellState.mac
                    onPointChanged: dockWin.mx = hovered && point.position.y > dockWin.height - 80 ? point.position.x : -1
                    onHoveredChanged: if (!hovered) dockWin.mx = -1
                }
                // Centros dos ícones sem ampliação (base fixa: a ampliação não mexe neles)
                readonly property real baseW: root.items.length * 58 - 6 + (root.items.some(i => !i.pinned) && root.items.some(i => i.pinned) ? 14 : 0)
                                              + (ShellState.mac ? 58 : 0)        // botão do Launchpad
                function zoom(index, extra) {
                    if (!ShellState.mac || mx < 0) return 1
                    const c = (width - baseW) / 2 + index * 58 + 26 + extra
                    const d = Math.abs(mx - c)
                    return 1 + 0.65 * Math.max(0, Math.cos(Math.min(1, d / 150) * Math.PI / 2))
                }
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "orbe-dock"
                color: "transparent"

                HoverHandler {
                    onHoveredChanged: { if (hovered) { hideDelay.stop(); perScreen.hovering = true } else hideDelay.restart() }
                }
                Timer { id: hideDelay; interval: 400; onTriggered: if (!menu.visible) perScreen.hovering = false }

                Rectangle {
                    id: bar
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: perScreen.show ? parent.height - height - 10 : parent.height + 4
                    Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    width: row.implicitWidth + 20; height: 66
                    radius: ShellState.mac ? 20 : 24
                    color: ShellState.mac ? Qt.alpha(ShellState.bg, 0.55) : ShellState.panel
                    border.width: 1; border.color: ShellState.mac ? Qt.alpha(ShellState.fg, 0.14) : "#14ffffff"
                    GlassRim { anchors.fill: parent; radius: parent.radius; z: 10 }

                    Row {
                        id: row
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 5
                        spacing: 6
                        // Estilo Mac: Launchpad (todos os apps) no começo do dock
                        Item {
                            visible: ShellState.mac
                            readonly property real z_: dockWin.zoom(0, 0)
                            width: 52 + 42 * (z_ - 1); height: 56
                            Rectangle {
                                id: lpIcon
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 46 - height
                                width: 42 * parent.z_; height: width; radius: width * 0.24
                                gradient: Gradient {
                                    GradientStop { position: 0; color: Qt.lighter(ShellState.accent, 1.25) }
                                    GradientStop { position: 1; color: Qt.darker(ShellState.accent, 1.35) }
                                }
                                Grid {
                                    anchors.centerIn: parent
                                    columns: 3; spacing: parent.width * 0.08
                                    Repeater { model: 9; Rectangle { width: lpIcon.width * 0.14; height: width; radius: width / 2; color: Qt.alpha("#ffffff", 0.9) } }
                                }
                                scale: lpA.pressed ? 0.9 : 1
                                Behavior on scale { NumberAnimation { duration: 90 } }
                            }
                            MouseArea {
                                id: lpA
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: Quickshell.execDetached(["qs", "-c", Quickshell.env("HOME") + "/.config/quickshell", "ipc", "call", "launchpad", "toggle"])
                            }
                            Rectangle {
                                visible: lpA.containsMouse
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: lpIcon.y - 34
                                width: lpT.implicitWidth + 18; height: 24; radius: 12
                                color: ShellState.s2
                                Text { id: lpT; anchors.centerIn: parent; text: "Launchpad"; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11 }
                            }
                        }
                        Repeater {
                            model: root.items
                            Item {
                                id: cell
                                required property var modelData
                                required property int index
                                readonly property bool firstExtra: !modelData.pinned && (index === 0 || root.items[index - 1].pinned)
                                readonly property bool afterSep: !modelData.pinned && root.items.some(i => i.pinned)
                                readonly property real z_: dockWin.zoom(index, (afterSep ? 14 : 0) + (ShellState.mac ? 58 : 0))
                                width: 52 + 42 * (z_ - 1) + (firstExtra ? 14 : 0); height: 56
                                // Separador entre fixados e abertos
                                Rectangle { visible: cell.firstExtra; x: 4; anchors.verticalCenter: parent.verticalCenter; width: 1; height: 32; color: ShellState.s4 }
                                Item {
                                    x: cell.firstExtra ? 14 : 0
                                    width: 52 + 42 * (cell.z_ - 1); height: 56
                                    Image {
                                        id: ic
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: 46 - height - (iArea.containsMouse && !ShellState.mac ? 4 : 0)
                                        Behavior on y { enabled: !ShellState.mac; NumberAnimation { duration: 120 } }
                                        width: 42 * cell.z_; height: width
                                        source: cell.modelData.icon && cell.modelData.icon.startsWith("/") ? "file://" + cell.modelData.icon : Quickshell.iconPath(cell.modelData.icon || "application-x-executable", "application-x-executable")
                                        sourceSize: Qt.size(128, 128)
                                        scale: iArea.pressed ? 0.9 : 1
                                        Behavior on scale { NumberAnimation { duration: 90 } }
                                    }
                                    // Pontinho: aberto (2+ janelas: dois pontinhos)
                                    Row {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom; anchors.bottomMargin: 1
                                        spacing: 3
                                        Repeater {
                                            model: ShellState.mac ? Math.min(1, cell.modelData.wins.length) : Math.min(2, cell.modelData.wins.length)
                                            Rectangle {
                                                width: ShellState.mac ? 4 : 5; height: width; radius: width / 2
                                                color: ShellState.mac ? ShellState.fgSoft : cell.modelData.wins.some(w => w.focusHistoryID === 0) ? ShellState.accent : "#c7c7c7"
                                            }
                                        }
                                    }
                                    MouseArea {
                                        id: iArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: m => {
                                            if (m.button === Qt.RightButton) { menu.item = cell.modelData; menu.x = cell.mapToItem(dockWin.contentItem, 0, 0).x; menu.visible = true }
                                            else if (m.button === Qt.MiddleButton) root.launch(cell.modelData)
                                            else root.activate(cell.modelData)
                                        }
                                    }
                                    // Nome ao passar o mouse
                                    Rectangle {
                                        visible: iArea.containsMouse && !menu.visible
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: ic.y - 34
                                        width: tipT.implicitWidth + 18; height: 24; radius: 12
                                        color: ShellState.s2
                                        Text { id: tipT; anchors.centerIn: parent; text: cell.modelData.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11 }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Menu do botão direito (numa janela própria, acima da barra)
            PopupWindow {
                id: menu
                property var item: null
                property real x: 0
                anchor.window: dockWin
                anchor.rect.x: x + 26 - width / 2
                anchor.rect.y: bar.y - height - 8
                implicitWidth: 200
                implicitHeight: mCol.implicitHeight + 16
                color: "transparent"
                visible: false
                onVisibleChanged: if (!visible) hideDelay.restart()
                HyprlandFocusGrab { windows: [menu, dockWin]; active: menu.visible; onCleared: menu.visible = false }
                Rectangle {
                    anchors.fill: parent
                    radius: 16; color: ShellState.s1
                    Column {
                        id: mCol
                        x: 8; y: 8
                        width: parent.width - 16
                        Text { leftPadding: 10; bottomPadding: 6; width: parent.width; elide: Text.ElideRight; text: menu.item?.name ?? ""; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11 }
                        MenuItem_ { glyph: "󰐕"; text: I18n.t("Nova janela"); visible: !!menu.item?.entry; onClicked: { root.launch(menu.item); menu.visible = false } }
                        MenuItem_ { glyph: menu.item?.pinned ? "󰐄" : "󰐃"; text: menu.item?.pinned ? I18n.t("Tirar da barra") : I18n.t("Fixar na barra"); visible: !!menu.item?.entry; onClicked: { root.togglePin(menu.item.id); menu.visible = false } }
                        MenuItem_ { glyph: "󰅖"; text: (menu.item?.wins.length ?? 0) > 1 ? I18n.t("Fechar todas") : I18n.t("Fechar"); visible: (menu.item?.wins.length ?? 0) > 0; onClicked: { root.closeAll(menu.item); menu.visible = false } }
                    }
                }
            }
        }
    }

    component MenuItem_: Rectangle {
        id: mi
        property string glyph
        property string text
        signal clicked()
        width: parent ? parent.width : 180
        height: visible ? 34 : 0; radius: 12
        color: miA.containsMouse ? ShellState.s2 : "transparent"
        Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: mi.glyph + "  " + mi.text; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        MouseArea { id: miA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mi.clicked() }
    }
}
