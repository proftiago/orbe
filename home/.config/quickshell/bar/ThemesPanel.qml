// Temas que nascem da ilha (Super + T), no mesmo jeito da faixa de dias do
// calendário: os temas lado a lado numa linha só, o do meio em destaque e os
// dos lados diminuindo. Rolar (roda, setas, arrastar) traz outro tema para o
// meio e já mostra ele na hora (prévia ao vivo na própria ilha); a faixa dá a
// volta (depois do último vem o primeiro); clicar no do
// meio ou Enter aplica no sistema todo; Esc ou clicar fora volta ao que estava.
import QtQuick
import Quickshell
import "../services"
import "../theme"

Column {
    id: root
    signal closeRequested()
    property bool active: false

    readonly property var order: ShellState.themeOrder
    // A faixa dá a volta (como um carrossel): os temas repetidos várias vezes,
    // abrindo na cópia do meio; sempre há temas dos dois lados
    readonly property int copies: 41
    readonly property int middle: Math.floor(copies / 2) * order.length
    function themeAt(i) { return order.length ? order[((i % order.length) + order.length) % order.length] : "" }
    readonly property int cellW: 150
    readonly property int visibleCells: 5
    property string original: ""
    property var originalChoice: null
    property bool previewing: false
    property bool ready: false             // evita prévia enquanto posiciona ao abrir

    width: cellW * visibleCells
    spacing: 10

    onActiveChanged: {
        if (active) {
            ready = false
            original = ShellState.theme
            originalChoice = ShellState.choice
            previewing = false
            const i = middle + Math.max(0, order.indexOf(original))
            strip.currentIndex = i
            strip.positionViewAtIndex(i, ListView.Center)
            ready = true
            focusLater.restart()
        } else if (previewing) {
            revert()                           // fechou sem aplicar: volta
        }
    }
    Timer { id: focusLater; interval: 60; onTriggered: strip.forceActiveFocus() }

    function preview(i) {
        if (!ready) return
        const id = themeAt(i)
        if (!id) return
        previewing = id !== original
        ShellState.theme = id
        ShellState.choice = id === original ? originalChoice : { mode: "theme", index: 0 }
    }
    function revert() {
        ShellState.theme = original
        ShellState.choice = originalChoice
        previewing = false
    }
    function apply() {
        const id = themeAt(strip.currentIndex)
        if (id === original && !previewing) { closeRequested(); return }
        ShellState.theme = original            // setTheme salva e leva ao terminal/GTK
        ShellState.choice = originalChoice
        previewing = false
        ShellState.setTheme(id)
        original = id
        closeRequested()
    }

    // Título: nome do tema no meio da faixa
    Item {
        width: parent.width
        height: 26
        Text {
            anchors.centerIn: parent
            text: ShellState.themes[root.themeAt(strip.currentIndex)]?.name ?? ""
            color: ShellState.fg
            font.family: ShellState.uiFont
            font.pixelSize: 15
            font.bold: true
        }
        // Estilo do sistema: Orbe (ilha) ou Mac (barra de menu + dock)
        Rectangle {
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            width: segRow.implicitWidth + 6; height: 28; radius: 14
            color: ShellState.s2
            Row {
                id: segRow
                x: 3; anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: [{ id: "orbe", label: "Orbe" }, { id: "mac", label: "Mac" }]
                    Rectangle {
                        required property var modelData
                        readonly property bool sel: ShellState.layout === modelData.id
                        width: segT.implicitWidth + 22; height: 22; radius: 11
                        color: sel ? (ShellState.mono ? ShellState.s4 : ShellState.accent) : segA.containsMouse ? ShellState.s3 : "transparent"
                        Text {
                            id: segT
                            anchors.centerIn: parent
                            text: parent.modelData.label
                            color: parent.sel && !ShellState.mono ? ShellState.onAccent : ShellState.fg
                            font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: parent.sel
                        }
                        MouseArea { id: segA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ShellState.setLayout(parent.modelData.id) }
                    }
                }
            }
        }
        // Tela cheia (seletor grande)
        Rectangle {
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            width: 28; height: 28; radius: 14
            color: fullArea.containsMouse ? ShellState.s3 : "transparent"
            Text { anchors.centerIn: parent; text: "󰊓"; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
            MouseArea {
                id: fullArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { if (root.previewing) root.revert(); root.closeRequested(); Quickshell.execDetached(["qs", "ipc", "call", "themepicker", "toggle"]) }
            }
        }
    }

    // Faixa de temas
    ListView {
        id: strip
        width: root.cellW * root.visibleCells
        height: 132
        orientation: ListView.Horizontal
        clip: true
        model: root.order.length * root.copies
        snapMode: ListView.SnapToItem
        boundsBehavior: Flickable.StopAtBounds
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: (width - root.cellW) / 2
        preferredHighlightEnd: (width + root.cellW) / 2
        highlightMoveDuration: 380
        highlightMoveVelocity: -1
        focus: root.active
        onCurrentIndexChanged: root.preview(currentIndex)

        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) { if (root.previewing) root.revert(); root.closeRequested() }
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) root.apply()
            else if (e.key === Qt.Key_Right || e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && !(e.modifiers & Qt.ShiftModifier))) incrementCurrentIndex()
            else if (e.key === Qt.Key_Left || e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) decrementCurrentIndex()
            else if (e.key === Qt.Key_Home) currentIndex = root.middle
            else return
            e.accepted = true
        }

        delegate: Item {
            id: cell
            required property int index
            readonly property string modelData: root.themeAt(index)
            // Distância (em cartões) até o centro da faixa: controla o destaque
            readonly property real dist: Math.abs(x - strip.contentX + width / 2 - strip.width / 2) / root.cellW
            width: root.cellW
            height: strip.height
            opacity: Math.max(0.15, 1 - dist * 0.3)
            scale: Math.max(0.7, 1 - dist * 0.12)

            ThemeCard {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                width: root.cellW - 14
                themeId: cell.modelData
                selected: cell.modelData === root.original
                focused: cell.index === strip.currentIndex
                // Do lado: vem para o meio; no meio: aplica
                onClicked: cell.index === strip.currentIndex ? root.apply() : strip.currentIndex = cell.index
            }
        }

        // Roda do mouse (vertical ou horizontal) anda um tema por vez
        WheelHandler {
            property real acc: 0
            onWheel: e => {
                acc += (Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y) ? -e.angleDelta.x : e.angleDelta.y)
                while (Math.abs(acc) >= 60) {
                    strip.currentIndex = Math.max(0, Math.min(strip.count - 1, strip.currentIndex + (acc > 0 ? -1 : 1)))
                    acc += acc > 0 ? -60 : 60
                }
            }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: I18n.t("Role para os lados · clique ou Enter aplica · Esc volta")
        color: ShellState.textFaint
        font.family: ShellState.uiFont
        font.pixelSize: 11
    }
}
