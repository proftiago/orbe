// Launchpad (estilo Mac): todos os apps numa grade em tela cheia, sobre a área
// de trabalho desfocada. Digite para buscar; Enter abre o primeiro; roda do
// mouse ou setas ←/→ trocam de página; Esc ou clique fora fecha.
// Abre pelo ícone no dock (estilo Mac), pelo menu do logo ou:
//   qs ipc call launchpad toggle
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../services"

Scope {
    id: root
    property bool shown: false

    IpcHandler {
        target: "launchpad"
        function toggle(): void { root.shown = !root.shown }
        function open(): void { root.shown = true }
        function close(): void { root.shown = false }
    }

    // Apps escondidos neste desktop (OnlyShowIn/NotShowIn), como no lançador
    property var hiddenIds: ({})
    Process {
        running: true
        command: ["sh", "-c", `
            for d in "$HOME/.local/share/applications" /usr/local/share/applications /usr/share/applications /var/lib/flatpak/exports/share/applications; do
                [ -d "$d" ] || continue
                grep -lE '^(OnlyShowIn|NotShowIn)=' "$d"/*.desktop 2>/dev/null | while read -r f; do
                    only=$(grep -m1 '^OnlyShowIn=' "$f" | cut -d= -f2); not=$(grep -m1 '^NotShowIn=' "$f" | cut -d= -f2)
                    if { [ -n "$only" ] && ! echo ";$only" | grep -qi ';hyprland;'; } || echo ";$not" | grep -qi ';hyprland;'; then
                        basename "$f" .desktop
                    fi
                done
            done`]
        stdout: StdioCollector {
            onStreamFinished: { const h = {}; for (const id of text.split("\n")) if (id) h[id] = true; root.hiddenIds = h }
        }
    }

    property string query: ""
    readonly property var apps: {
        const q = query.trim().toLowerCase()
        const all = []
        for (const e of DesktopEntries.applications.values) all.push(e)
        return all
            .filter(e => !e.noDisplay && !hiddenIds[e.id]
                     && (!q || (e.name + " " + (e.genericName || "") + " " + (e.keywords || []).join(" ")).toLowerCase().includes(q)))
            .sort((a, b) => a.name.localeCompare(b.name))
            .map(e => ({ name: e.name, icon: e.icon || "", entry: e }))
    }
    function launch(it) {
        const e = it?.entry
        if (!e) return
        if (e.runInTerminal) ShellState.launch(["kitty", "-e"].concat(e.command))
        else ShellState.launch(e.command, e.workingDirectory)
        shown = false
    }
    onShownChanged: { query = ""; page = 0 }
    property int page: 0

    Variants {
        model: root.shown ? Quickshell.screens.filter(s => s.name === Hyprland.focusedMonitor?.name) : []
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell"          // ganha o desfoque (layer_rule blur-orbe-panels)
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "transparent"

            // Grade: colunas e linhas conforme o tamanho da tela
            readonly property int cell: Math.round(Math.min(width / 8.5, 150))
            readonly property int cols: Math.max(4, Math.floor((width - 160) / cell))
            readonly property int rows: Math.max(3, Math.floor((height - 260) / (cell + 10)))
            readonly property int perPage: cols * rows
            readonly property int pages: perPage > 0 ? Math.max(1, Math.ceil(root.apps.length / perPage)) : 1
            onPagesChanged: root.page = Math.max(0, Math.min(root.page, pages - 1))

            Rectangle {
                id: shade
                anchors.fill: parent
                color: Qt.alpha(ShellState.bg, 0.45)
                opacity: 0
                Component.onCompleted: opacity = 1
                Behavior on opacity { NumberAnimation { duration: 200 } }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.shown = false
                    onWheel: w => {
                        if (w.angleDelta.y < 0 || w.angleDelta.x < 0) root.page = Math.min(win.pages - 1, root.page + 1)
                        else root.page = Math.max(0, root.page - 1)
                    }
                }
            }

            // Busca
            Rectangle {
                id: search
                anchors.horizontalCenter: parent.horizontalCenter
                y: 60
                width: 280; height: 36; radius: 18
                color: Qt.alpha(ShellState.fg, 0.10)
                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.15)
                Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                TextInput {
                    id: input
                    anchors.fill: parent; anchors.leftMargin: 38; anchors.rightMargin: 14
                    verticalAlignment: TextInput.AlignVCenter
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14
                    focus: true
                    text: root.query
                    onTextChanged: { root.query = text; root.page = 0 }
                    Keys.onEscapePressed: root.shown = false
                    Keys.onReturnPressed: root.launch(root.apps[0])
                    Keys.onRightPressed: root.page = Math.min(win.pages - 1, root.page + 1)
                    Keys.onLeftPressed: root.page = Math.max(0, root.page - 1)
                    Text { anchors.verticalCenter: parent.verticalCenter; visible: !input.text; text: I18n.t("Buscar"); color: ShellState.textFaint; font: input.font }
                }
            }

            // Página atual de ícones
            Item {
                id: area
                anchors.horizontalCenter: parent.horizontalCenter
                y: search.y + 80
                width: win.cols * win.cell
                height: win.rows * (win.cell + 10)
                clip: true
                Grid {
                    id: pg
                    width: area.width; height: area.height
                    columns: win.cols
                    Repeater {
                        model: root.apps.slice(root.page * win.perPage, (root.page + 1) * win.perPage)
                        Item {
                            id: tile
                            required property var modelData
                            width: win.cell; height: win.cell + 10
                            scale: tA.pressed ? 0.92 : 1
                            Behavior on scale { NumberAnimation { duration: 90 } }
                            Image {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 8
                                width: Math.round(win.cell * 0.56); height: width
                                source: tile.modelData.icon && tile.modelData.icon.startsWith("/") ? "file://" + tile.modelData.icon
                                      : ShellState.icon(tile.modelData.icon || "application-x-executable", "application-x-executable")
                                sourceSize: Qt.size(160, 160)
                                asynchronous: true
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 14 + Math.round(win.cell * 0.56)
                                width: win.cell - 12
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: tile.modelData.name
                                color: ShellState.fg
                                style: Text.Raised; styleColor: Qt.alpha("#000000", 0.35)
                                font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                            MouseArea { id: tA; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.launch(tile.modelData) }
                        }
                    }
                }
            }

            // Pontinhos das páginas
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: area.y + area.height + 18
                spacing: 10
                visible: win.pages > 1
                Repeater {
                    model: win.pages
                    Rectangle {
                        required property int index
                        width: 8; height: 8; radius: 4
                        color: index === root.page ? ShellState.fg : Qt.alpha(ShellState.fg, 0.3)
                        MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: root.page = parent.index }
                    }
                }
            }
        }
    }
}
