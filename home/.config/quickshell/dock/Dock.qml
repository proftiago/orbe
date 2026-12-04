// Dock do monitor externo: barra vertical no lado esquerdo, sempre visível
// (as janelas ficam ao lado dela). Só aparece em telas que não são a do
// notebook; com o externo desplugado, some. Os apps vêm de Configurações ›
// Aparência › Dock (services/DockState.qml). Pontinho = app aberto. Clique
// abre (ou vai até a janela; de novo, passa para a próxima). Botão direito:
// nova janela, tirar da dock, fechar, editar a dock. Some com app em tela cheia.
//   qs ipc call dock toggle   (liga/desliga)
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

    property var clients: []

    IpcHandler {
        target: "dock"
        function toggle(): void { ShellState.setDock(!ShellState.dock) }
        // para testes e scripts: os mesmos caminhos do menu e do arrastar
        function list(): string { return JSON.stringify(root.items.map(i => (i.pinned ? "" : "(aberto) ") + i.id)) }
        function remove(id: string): void { DockState.toggle(id) }
        function add(id: string): void { DockState.add(id) }
        function moveTo(id: string, pos: int): void { root.moveTo(id, pos) }
    }
    // põe o app `id` na posição `pos` (entre os fixos da dock)
    function moveTo(id, pos) {
        const l = DockState.pinned.filter(x => x !== id)
        if (l.length === DockState.pinned.length) return
        l.splice(Math.max(0, Math.min(pos, l.length)), 0, id)
        DockState.save(l)
    }

    // Janelas abertas (atualiza com os eventos do Hyprland)
    Process {
        id: lister
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { root.clients = JSON.parse(text).filter(c => c.mapped && c.workspace.id > 0) } catch (e) {} } }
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
        // Apps de janela própria (orbe-conversas, orbe-caderno…) têm classe; os de dentro do
        // shell (Arquivos, Configurações, Loja…) são org.quickshell e se reconhecem pelo título.
        const name = (entry?.name ?? "").toLowerCase()
        const wm = (entry?.startupClass || id.replace(/\.desktop$/, "")).toLowerCase()
        const doShell = id === "files.desktop" || id === "hypr-settings.desktop" || id.startsWith("orbe-")
        return clients.filter(c => c.class.toLowerCase() === wm || c.initialClass.toLowerCase() === wm
            || (doShell && c.class === "org.quickshell" && c.title.toLowerCase() === name))
    }
    readonly property var items: {
        DesktopEntries.applications.values.length   // recalcula quando a lista de apps carrega
        const out = []
        for (const id of DockState.pinned) {
            const e = entryOf(id)
            if (e) out.push({ id: id, name: e.name, icon: e.icon, entry: e, wins: winsOf(id, e), pinned: true })
        }
        if (!DockState.cfg.showRunning) return out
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
        const sorted = it.wins.slice().sort((a, b) => a.focusHistoryID - b.focusHistoryID)
        const focusedIdx = sorted.findIndex(w => w.focusHistoryID === 0)
        const w = focusedIdx === 0 && sorted.length > 1 ? sorted[sorted.length - 1] : sorted[0]
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${w.address}" })`)
    }
    function launch(it) { if (it.entry) ShellState.launch(it.entry.command, it.entry.workingDirectory) }
    function closeAll(it) { for (const w of it.wins) Hyprland.dispatch(`hl.dsp.window.close({ window = "address:${w.address}" })`) }

    readonly property var cfg: DockState.cfg
    readonly property bool vertical: cfg.position !== "bottom"
    readonly property int cell: cfg.size + 10

    Variants {
        model: !ShellState.dock ? [] : root.cfg.screens === "all" ? Quickshell.screens : Quickshell.screens.filter(s => !/^eDP/.test(s.name))
        Scope {
            id: perScreen
            required property var modelData
            readonly property var hmon: Hyprland.monitors.values.find(m => m.name === modelData.name) ?? null
            readonly property bool fullscreen: root.cfg.hideFullscreen && (hmon?.activeWorkspace?.hasFullscreen ?? false)
            property var hoveredCell: null
            property bool hovering: false
            // arrastar para reordenar (ou para fora, para tirar da dock)
            property string dragId: ""
            property int dragFrom: -1
            property int dragTo: -1
            property real dragDelta: 0
            property bool dragOut: false
            readonly property real step: root.cell + root.cfg.spacing
            // Durante o arrasto (e um instante depois de soltar) a dock usa uma cópia "congelada" da lista:
            // antes, qualquer título de janela que mudasse refazia os ícones e o arrastado se perdia.
            property var frozen: []
            property bool settling: false
            property bool noAnim: false
            readonly property var view: (dragId !== "" || settling) ? frozen : root.items
            readonly property var pinnedShown: view.filter(i => i.pinned).map(i => i.id)
            function startDrag(id, idx, local) {
                frozen = root.items.slice(); dragFrom = idx; dragId = id
                ghostLocal = local; calibLocal = local; calibOk = false; cursorProc.running = true
            }
            // ícone "solto" que segue o mouse pela tela toda (camada por cima de tudo, ver ghostWin)
            property point ghostLocal: Qt.point(0, 0)      // posição do mouse na janela da dock
            property point calibLocal: Qt.point(0, 0)
            property point calib: Qt.point(0, 0)           // janela da dock → tela (medido com hyprctl cursorpos)
            property bool calibOk: false
            readonly property var dragItem: dragId !== "" ? (frozen.find(i => i.id === dragId) ?? null) : null
            Process {
                id: cursorProc
                command: ["hyprctl", "cursorpos", "-j"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            const p = JSON.parse(text)
                            perScreen.calib = Qt.point(p.x - (perScreen.hmon?.x ?? 0) - perScreen.calibLocal.x, p.y - (perScreen.hmon?.y ?? 0) - perScreen.calibLocal.y)
                            perScreen.calibOk = true
                        } catch (e) {}
                    }
                }
            }
            function cancelDrag() { noAnim = true; dragId = ""; dragFrom = -1; dragTo = -1; dragDelta = 0; dragOut = false; animBack.restart() }
            function finishDrag() {
                const id = dragId, from = dragFrom, to = dragTo, out = dragOut
                const ids = pinnedShown.slice()
                if (!out && (to < 0 || to === from)) { dragDelta = 0; dragId = ""; dragFrom = -1; dragTo = -1; return }   // volta (animado)
                // mostra já a ordem final, sem animação (os ícones já estão visualmente lá) e só então salva
                const list = frozen.slice()
                const moved = list.splice(from, 1)[0]
                if (!out) list.splice(to, 0, moved)
                noAnim = true
                frozen = list
                settling = true
                dragId = ""; dragFrom = -1; dragTo = -1; dragDelta = 0; dragOut = false
                const l = ids.filter(x => x !== id)
                if (!out) l.splice(to, 0, id)
                DockState.save(l.concat(DockState.pinned.filter(x => !ids.includes(x))))     // apps sem atalho ficam no fim
                settleEnd.restart()
            }
            Timer { id: settleEnd; interval: 400; onTriggered: { perScreen.settling = false; animBack.restart() } }
            Timer { id: animBack; interval: 60; onTriggered: perScreen.noAnim = false }
            readonly property bool show: !fullscreen && (!root.cfg.autohide || hovering || menu.visible)
            // Launchpad aberto nesta tela: a dock desliza para fora (o espaço dela fica reservado,
            // para as janelas atrás não mudarem de tamanho)
            readonly property bool lpHide: LaunchpadState.open && (LaunchpadState.screen?.name ?? "") === modelData.name
            Component.onCompleted: root.refresh()

            // Ocultar sozinha: faixa invisível na borda que traz a dock
            PanelWindow {
                screen: perScreen.modelData
                visible: root.cfg.autohide && !perScreen.show && !perScreen.fullscreen
                anchors {
                    left: root.cfg.position === "left" || !root.vertical
                    right: root.cfg.position === "right" || !root.vertical
                    bottom: root.cfg.position === "bottom" || root.vertical
                    top: root.vertical
                }
                implicitWidth: 3; implicitHeight: 3
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "orbe-dock-edge"
                color: "transparent"
                MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: showDelay.restart(); onExited: showDelay.stop() }
                Timer { id: showDelay; interval: 160; onTriggered: perScreen.hovering = true }
            }

            PanelWindow {
                id: dockWin
                screen: perScreen.modelData
                visible: perScreen.show || slide.running
                anchors {
                    left: root.cfg.position === "left"
                    right: root.cfg.position === "right"
                    bottom: root.cfg.position === "bottom"
                }
                // espaço extra para a ampliação dos ícones
                readonly property int grow: root.cfg.magnify ? Math.round(root.cfg.size * (root.cfg.magnifyScale - 1)) + 4 : 0
                implicitWidth: root.vertical ? bar.width + root.cfg.margin + 6 + grow : bar.width + 40
                implicitHeight: root.vertical ? bar.height + 40 : bar.height + root.cfg.margin + 6 + grow
                exclusiveZone: root.cfg.autohide ? 0 : (root.vertical ? bar.width : bar.height) + root.cfg.margin
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "orbe-dock"
                color: "transparent"

                HoverHandler {
                    onHoveredChanged: { if (hovered) { hideDelay.stop(); perScreen.hovering = true } else hideDelay.restart() }
                }
                Timer { id: hideDelay; interval: 450; onTriggered: if (!menu.visible) perScreen.hovering = false }

                Rectangle {
                    id: bar
                    // posição na borda (e fora dela quando escondida)
                    readonly property real inPos: root.cfg.margin
                    readonly property real outPos: -(root.vertical ? width : height) - 4
                    // Launchpad abrindo: a dock não desliza (o deslize brigava com o fundo do Launchpad entrando);
                    // ela só some junto com o fundo, no mesmo ritmo, e volta do mesmo jeito
                    property real off: perScreen.show ? inPos : outPos
                    Behavior on off { NumberAnimation { id: slide; duration: 220; easing.type: Easing.OutCubic } }
                    opacity: perScreen.lpHide ? 0 : 1
                    scale: perScreen.lpHide ? 0.96 : 1
                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    x: root.cfg.position === "left" ? off : root.cfg.position === "right" ? parent.width - width - off : (parent.width - width) / 2
                    y: root.cfg.position === "bottom" ? parent.height - height - off : (parent.height - height) / 2
                    width: root.vertical ? root.cell + 12 : grid.implicitWidth + 16
                    height: root.vertical ? grid.implicitHeight + 16 : root.cell + 12
                    // vidro do macOS Tahoe: claro e translúcido, cantos bem arredondados
                    radius: Math.min(Math.min(width, height) / 2, root.cfg.size * 0.5 + 2)
                    color: root.cfg.style === "none" ? "transparent" : root.cfg.style === "solid" ? ShellState.s1
                         : ShellState.light ? Qt.rgba(1, 1, 1, 0.42) : Qt.rgba(1, 1, 1, 0.13)
                    border.width: root.cfg.style === "none" ? 0 : 1
                    border.color: Qt.rgba(1, 1, 1, ShellState.light ? 0.55 : 0.22)
                    GlassRim { visible: root.cfg.style === "glass"; anchors.fill: parent; radius: parent.radius; z: 10 }

                    Grid {
                        id: grid
                        anchors.centerIn: parent
                        columns: root.vertical ? 1 : 0
                        rows: root.vertical ? 0 : 1
                        spacing: root.cfg.spacing

                        // Botão de apps (Launchpad / lançador)
                        DockButton {
                            size: root.cfg.size
                            visible: root.cfg.launcher
                            glyph: "󰀻"; name: I18n.t("Apps")
                            onClicked: Quickshell.execDetached(["qs", "ipc", "call", "island", "launcher"])
                        }
                        Repeater {
                            model: perScreen.view.length          // só a quantidade: mudar um título não recria os ícones
                            Item {
                                id: cellItem
                                required property int index
                                readonly property var modelData: perScreen.view[index] || ({ id: "", name: "", icon: "", wins: [], pinned: false })
                                readonly property bool firstExtra: !modelData.pinned && (index === 0 || (perScreen.view[index - 1] && perScreen.view[index - 1].pinned))
                                readonly property bool hot: iArea.containsMouse && perScreen.dragId === ""
                                readonly property bool dragging: perScreen.dragId !== "" && perScreen.dragId === modelData.id
                                // os outros abrem espaço para onde o arrastado vai cair
                                readonly property real shift: {
                                    if (dragging) return 0
                                    if (perScreen.dragFrom < 0 || !modelData.pinned) return 0
                                    if (perScreen.dragOut) return index > perScreen.dragFrom ? -perScreen.step : 0
                                    if (perScreen.dragFrom < index && index <= perScreen.dragTo) return -perScreen.step
                                    if (perScreen.dragTo <= index && index < perScreen.dragFrom) return perScreen.step
                                    return 0
                                }
                                z: dragging ? 10 : 0
                                transform: Translate {
                                    x: root.vertical ? 0 : cellItem.shift
                                    y: root.vertical ? cellItem.shift : 0
                                    Behavior on x { enabled: !cellItem.dragging && !perScreen.noAnim; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                    Behavior on y { enabled: !cellItem.dragging && !perScreen.noAnim; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                }
                                // "pego": cresce um pouco; para fora: apaga e encolhe
                                opacity: dragging ? 0 : 1
                                width: root.vertical ? root.cell : root.cell + (firstExtra ? 10 : 0)
                                height: root.vertical ? root.cell + (firstExtra ? 10 : 0) : root.cell
                                // separador entre os da dock e os só abertos
                                Rectangle {
                                    visible: cellItem.firstExtra
                                    color: Qt.rgba(1, 1, 1, 0.25)
                                    width: root.vertical ? root.cell * 0.6 : 1
                                    height: root.vertical ? 1 : root.cell * 0.6
                                    x: root.vertical ? (root.cell - width) / 2 : 4
                                    y: root.vertical ? 4 : (root.cell - height) / 2
                                }
                                Item {
                                    id: slot
                                    x: root.vertical ? 0 : (cellItem.firstExtra ? 10 : 0)
                                    y: root.vertical ? (cellItem.firstExtra ? 10 : 0) : 0
                                    width: root.cell; height: root.cell
                                    Image {
                                        anchors.centerIn: parent
                                        // empurra para fora da borda ao passar o mouse
                                        anchors.horizontalCenterOffset: root.cfg.position === "left" ? (cellItem.hot ? 3 : 0) + magGrow : root.cfg.position === "right" ? -((cellItem.hot ? 3 : 0) + magGrow) : 0
                                        anchors.verticalCenterOffset: root.cfg.position === "bottom" ? -((cellItem.hot ? 3 : 0) + magGrow) : 0
                                        readonly property real magGrow: root.cfg.magnify && cellItem.hot ? root.cfg.size * (root.cfg.magnifyScale - 1) / 2 : 0
                                        Behavior on anchors.horizontalCenterOffset { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                        width: root.cfg.size; height: root.cfg.size
                                        source: ShellState.icon(cellItem.modelData.icon || "application-x-executable", "application-x-executable")
                                        sourceSize: Qt.size(root.cfg.size * 2, root.cfg.size * 2)
                                        scale: (iArea.pressed ? 0.9 : 1) * (root.cfg.magnify && cellItem.hot ? root.cfg.magnifyScale : 1)
                                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    }
                                    // Pontinho: aberto (2+ janelas: dois)
                                    // pontinho do app aberto (um só, como no macOS)
                                    Rectangle {
                                        visible: root.cfg.indicators && cellItem.modelData.wins.length > 0
                                        width: 4; height: 4; radius: 2
                                        color: ShellState.fg
                                        opacity: 0.85
                                        x: root.cfg.position === "left" ? -2 : root.cfg.position === "right" ? parent.width - 2 : (parent.width - width) / 2
                                        y: root.cfg.position === "bottom" ? parent.height + 1 : (parent.height - height) / 2
                                    }
                                    MouseArea {
                                        id: iArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                        cursorShape: cellItem.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                        preventStealing: true
                                        property point startP
                                        property bool moved: false
                                        onPressed: m => { startP = Qt.point(m.x, m.y); moved = false }
                                        onPositionChanged: m => {
                                            if (!pressed || !(m.buttons & Qt.LeftButton) || !cellItem.modelData.pinned) return
                                            const d = root.vertical ? m.y - startP.y : m.x - startP.x
                                            // para fora = para longe da borda da tela
                                            const out = root.cfg.position === "left" ? m.x - startP.x : root.cfg.position === "right" ? startP.x - m.x : startP.y - m.y
                                            if (!moved && Math.abs(d) < 8 && Math.abs(out) < 8) return
                                            const gp = iArea.mapToItem(dockWin.contentItem, m.x, m.y)
                                            if (!moved) perScreen.startDrag(cellItem.modelData.id, cellItem.index, gp)
                                            moved = true
                                            perScreen.ghostLocal = gp
                                            perScreen.dragDelta = d
                                            perScreen.dragOut = out > root.cell * 1.4
                                            perScreen.dragTo = Math.max(0, Math.min(perScreen.pinnedShown.length - 1, cellItem.index + Math.round(d / perScreen.step)))
                                        }
                                        onReleased: if (moved) perScreen.finishDrag()
                                        onCanceled: if (moved) perScreen.cancelDrag()
                                        onContainsMouseChanged: perScreen.hoveredCell = containsMouse ? cellItem : (perScreen.hoveredCell === cellItem ? null : perScreen.hoveredCell)
                                        onClicked: m => {
                                            if (moved) { moved = false; return }      // foi um arrasto, não um clique
                                            if (m.button === Qt.RightButton) { menu.item = cellItem.modelData; menu.at = cellItem.mapToItem(dockWin.contentItem, 0, 0); menu.visible = true }
                                            else if (m.button === Qt.MiddleButton) root.launch(cellItem.modelData)
                                            else root.activate(cellItem.modelData)
                                        }
                                    }
                                }
                            }
                        }
                        // separador antes da Lixeira (como no macOS)
                        Item {
                            visible: root.cfg.trash
                            width: root.vertical ? root.cell : 12
                            height: root.vertical ? 12 : root.cell
                            Rectangle {
                                anchors.centerIn: parent
                                width: root.vertical ? root.cell * 0.6 : 1
                                height: root.vertical ? 1 : root.cell * 0.6
                                color: Qt.rgba(1, 1, 1, 0.25)
                            }
                        }
                        // Lixeira
                        DockButton {
                            size: root.cfg.size
                            visible: root.cfg.trash
                            glyph: "󰩹"; icon: "user-trash"; name: I18n.t("Lixeira")
                            onClicked: Quickshell.execDetached(["qs", "ipc", "call", "files", "open", "trash:///"])
                        }
                        // Sem apps: atalho para escolher
                        DockButton {
                            size: root.cfg.size
                            visible: root.items.length === 0 && !root.cfg.launcher && !root.cfg.trash
                            glyph: "󰐕"; name: I18n.t("Editar a dock…")
                            onClicked: root.editDock()
                        }
                    }
                }
            }

            // O ícone arrastado, livre pela tela: camada transparente por cima de tudo que não pega
            // cliques (mask vazia); o mouse continua "preso" à dock enquanto o botão está apertado
            PanelWindow {
                id: ghostWin
                screen: perScreen.modelData
                visible: perScreen.dragId !== ""
                anchors { left: true; right: true; top: true; bottom: true }
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "orbe-dock-ghost"
                color: "transparent"
                mask: Region {}
                Item {
                    visible: perScreen.calibOk && !!perScreen.dragItem
                    width: root.cfg.size * 1.25; height: width
                    x: perScreen.ghostLocal.x + perScreen.calib.x - width / 2
                    y: perScreen.ghostLocal.y + perScreen.calib.y - height / 2
                    scale: perScreen.dragOut ? 0.85 : 1
                    opacity: perScreen.dragOut ? 0.55 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Image {
                        anchors.fill: parent
                        source: perScreen.dragItem ? ShellState.icon(perScreen.dragItem.icon || "application-x-executable", "application-x-executable") : ""
                        sourceSize: Qt.size(width * 2, height * 2)
                    }
                    // "–" vermelho: soltar aqui tira da dock
                    Rectangle {
                        visible: perScreen.dragOut
                        width: 20; height: 20; radius: 10
                        x: parent.width - 14; y: -6
                        color: "#ff453a"; border.width: 2; border.color: "#ffffff"
                        Rectangle { anchors.centerIn: parent; width: 10; height: 2; radius: 1; color: "#ffffff" }
                    }
                }
            }

            // Nome do app ao passar o mouse
            PopupWindow {
                id: tip
                readonly property var hovered: perScreen.hoveredCell
                readonly property point at: hovered ? hovered.mapToItem(dockWin.contentItem, 0, 0) : Qt.point(0, 0)
                visible: (root.cfg.labels && !!hovered && !menu.visible && perScreen.show && perScreen.dragId === "") || perScreen.dragOut
                anchor.window: dockWin
                anchor.rect.x: root.cfg.position === "left" ? dockWin.width + 2 : root.cfg.position === "right" ? -width - 2 : at.x + root.cell / 2 - width / 2
                anchor.rect.y: root.cfg.position === "bottom" ? -height - 4 : at.y + root.cell / 2 - height / 2
                implicitWidth: tipT.implicitWidth + 20
                implicitHeight: 26
                color: "transparent"
                Rectangle {
                    anchors.fill: parent; radius: height / 2
                    color: Qt.rgba(0.12, 0.12, 0.13, 0.92)
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12)
                    Text { id: tipT; anchors.centerIn: parent; text: perScreen.dragOut ? I18n.t("Soltar para tirar da dock") : (tip.hovered?.modelData?.name ?? tip.hovered?.name ?? ""); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
                }
            }

            // Menu do botão direito
            PopupWindow {
                id: menu
                property var item: null
                property point at: Qt.point(0, 0)
                anchor.window: dockWin
                anchor.rect.x: root.cfg.position === "left" ? dockWin.width + 4 : root.cfg.position === "right" ? -width - 4 : at.x
                anchor.rect.y: root.cfg.position === "bottom" ? -height - 6 : at.y
                implicitWidth: 210
                implicitHeight: mCol.implicitHeight + 16
                color: "transparent"
                visible: false
                // a trava de "clicar fora fecha" só liga depois que o menu já está na tela: ligada junto,
                // o próprio menu ainda não existia para o Hyprland e o clique nele contava como "fora"
                // (fechava antes do clique chegar: "Tirar da dock" não fazia nada)
                property bool grabOn: false
                onVisibleChanged: { grabOn = false; if (visible) grabLater.restart(); else hideDelay.restart() }
                Timer { id: grabLater; interval: 120; onTriggered: menu.grabOn = menu.visible }
                HyprlandFocusGrab { windows: [menu, dockWin]; active: menu.grabOn; onCleared: menu.visible = false }
                Rectangle {
                    anchors.fill: parent
                    radius: ShellState.rLg; color: ShellState.s1
                    border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.08)
                    Column {
                        id: mCol
                        x: 8; y: 8
                        width: parent.width - 16
                        Text { leftPadding: 10; bottomPadding: 6; width: parent.width; elide: Text.ElideRight; text: menu.item?.name ?? ""; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                        MenuItem_ { glyph: "󰐕"; text: I18n.t("Nova janela"); visible: !!menu.item?.entry; onClicked: { root.launch(menu.item); menu.visible = false } }
                        MenuItem_ { glyph: "󰅖"; text: (menu.item?.wins.length ?? 0) > 1 ? I18n.t("Fechar todas") : I18n.t("Fechar"); visible: (menu.item?.wins.length ?? 0) > 0; onClicked: { root.closeAll(menu.item); menu.visible = false } }
                        MenuItem_ { glyph: menu.item?.pinned ? "󰐄" : "󰐃"; text: menu.item?.pinned ? I18n.t("Tirar da dock") : I18n.t("Manter na dock"); visible: !!menu.item?.entry || !!menu.item?.pinned; onClicked: { DockState.toggle(menu.item.id); menu.visible = false } }
                        MenuItem_ { glyph: "󰒓"; text: I18n.t("Editar a dock…"); onClicked: { root.editDock(); menu.visible = false } }
                    }
                }
            }
        }
    }

    function editDock() { Quickshell.execDetached(["qs", "ipc", "call", "settings", "openPage", "dock"]) }

    component MenuItem_: Rectangle {
        id: mi
        property string glyph
        property string text
        signal clicked()
        width: parent ? parent.width : 180
        height: visible ? 30 : 0; radius: 8
        color: miA.containsMouse ? Qt.alpha(ShellState.fg, 0.08) : "transparent"
        Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: mi.glyph + "  " + mi.text; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        MouseArea { id: miA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mi.clicked() }
    }
}
