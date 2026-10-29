// Alt+Tab estilo macOS saindo da ilha: miniaturas das janelas (da mais
// recente para a mais antiga). Segure Alt e aperte Tab (Shift+Tab volta);
// soltar o Alt troca para a escolhida, Esc cancela. O teclado fica com o
// Hyprland (submapa "switcher" em hypr/modules/binds.lua), que chama
// `qs ipc call island switcher <passo>` e `switcherDone <0|1>`.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import "../services"

Item {
    id: root
    signal closeRequested()
    property bool active: false

    readonly property int cardW: 196
    readonly property int shotH: 118
    readonly property int maxCards: 5
    readonly property int gap: 12

    // { address, title, cls, workspace }
    property var windows: []
    property int current: 0
    property int pendingStep: 0
    readonly property var selected: windows[current] ?? null

    implicitWidth: Math.max(1, Math.min(windows.length, maxCards)) * (cardW + gap) - gap
    implicitHeight: windows.length ? shotH + 44 : empty.implicitHeight

    function open(step) {
        pendingStep = step
        lister.running = true
    }
    function move(step) {
        if (!windows.length) return
        current = (current + step + windows.length) % windows.length
    }
    function commit() {
        const w = selected
        if (w) Hyprland.dispatch(`hl.dsp.focus({ window = "address:${w.address}" })`)
    }

    Process {
        id: lister
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = []
                try { list = JSON.parse(text) } catch (e) {}
                root.windows = list
                    .filter(c => c.mapped && !c.hidden && c.workspace.id > 0)
                    .sort((a, b) => a.focusHistoryID - b.focusHistoryID)
                    .map(c => ({ address: c.address, title: c.title, cls: c.class, workspace: c.workspace.id }))
                // Começa na janela anterior (a atual é a primeira)
                root.current = 0
                root.move(root.windows.length > 1 ? root.pendingStep : 0)
            }
        }
    }

    function toplevelFor(address) {
        const a = address.replace(/^0x/, "")
        return Hyprland.toplevels.values.find(t => t.address.replace(/^0x/, "") === a) ?? null
    }
    function iconFor(cls) {
        const e = DesktopEntries.heuristicLookup(cls)
        return Quickshell.iconPath(e?.icon ?? cls.toLowerCase(), true)
    }

    Text {
        id: empty
        anchors.centerIn: parent
        visible: root.windows.length === 0
        text: I18n.t("Nenhuma janela aberta")
        color: ShellState.textDim
        font.family: ShellState.uiFont; font.pixelSize: 13
    }

    ListView {
        id: strip
        anchors.fill: parent
        orientation: ListView.Horizontal
        spacing: root.gap
        interactive: false
        model: root.windows
        currentIndex: root.current
        highlightMoveDuration: 160
        highlightFollowsCurrentItem: true
        preferredHighlightBegin: 0
        preferredHighlightEnd: width
        highlightRangeMode: ListView.ApplyRange

        delegate: Item {
            id: card
            required property var modelData
            required property int index
            readonly property bool sel: index === root.current
            width: root.cardW
            height: strip.height

            // Miniatura (a borda na cor de destaque marca a escolhida)
            Rectangle {
                id: frame
                width: parent.width
                height: root.shotH
                radius: ShellState.rMd
                color: ShellState.s1
                border.width: card.sel ? 2 : 0
                border.color: ShellState.accent

                ClippingRectangle {
                    anchors.fill: parent
                    anchors.margins: card.sel ? 4 : 0
                    radius: card.sel ? 10 : 14
                    color: "transparent"
                    ScreencopyView {
                        id: shot
                        anchors.centerIn: parent
                        readonly property real ratio: sourceSize.width > 0 ? sourceSize.width / sourceSize.height : 16 / 10
                        width: Math.min(parent.width, parent.height * ratio)
                        height: width / ratio
                        captureSource: root.active ? (root.toplevelFor(card.modelData.address)?.wayland ?? null) : null
                        live: false
                        constraintSize: Qt.size(root.cardW * 2, root.shotH * 2)
                    }
                    // Sem miniatura: ícone grande do app
                    IconImage {
                        anchors.centerIn: parent
                        visible: !shot.hasContent
                        implicitSize: 44
                        source: root.iconFor(card.modelData.cls)
                    }
                }
            }
            // Ícone + título
            Row {
                anchors.top: frame.bottom
                anchors.topMargin: 10
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, parent.width)
                spacing: 7
                IconImage {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 18
                    source: root.iconFor(card.modelData.cls)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, root.cardW - 26)
                    text: card.modelData.title || card.modelData.cls
                    elide: Text.ElideRight
                    color: card.sel ? ShellState.fg : ShellState.textDim
                    font.family: ShellState.uiFont; font.pixelSize: 12
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: { root.current = card.index; root.commit(); root.closeRequested() }
            }
        }
    }
}
