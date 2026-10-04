// Temas que nascem da ilha (Super + T): os 9 temas em miniatura. Setas mostram
// o tema na hora (prévia ao vivo na própria ilha); Enter ou clique aplica no
// sistema todo; Esc ou clicar fora volta ao que estava. "Tela cheia" abre o
// seletor grande (theme/ThemePicker).
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"
import "../theme"

Item {
    id: root
    signal closeRequested()
    property bool active: false

    readonly property var order: ShellState.themeOrder
    readonly property int cols: 3
    readonly property int cardW: 132
    property int index: 0
    property string original: ""
    property var originalChoice: null
    property bool previewing: false

    implicitWidth: col.implicitWidth
    implicitHeight: col.implicitHeight

    onActiveChanged: {
        if (active) {
            original = ShellState.theme
            originalChoice = ShellState.choice
            index = Math.max(0, order.indexOf(original))
            previewing = false
            focusLater.restart()
        } else if (previewing) {
            revert()                           // fechou sem aplicar: volta
        }
    }
    Timer { id: focusLater; interval: 60; onTriggered: keys.forceActiveFocus() }

    function preview(i) {
        index = Math.max(0, Math.min(order.length - 1, i))
        previewing = true
        ShellState.theme = order[index]
        ShellState.choice = { mode: "theme", index: 0 }
    }
    function revert() {
        ShellState.theme = original
        ShellState.choice = originalChoice
        previewing = false
    }
    function apply(i) {
        const id = order[i ?? index]
        revert()                               // setTheme salva e leva ao terminal/GTK
        ShellState.setTheme(id)
        original = id
        closeRequested()
    }

    Item {
        id: keys
        focus: root.active
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) { if (root.previewing) root.revert(); root.closeRequested() }
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) root.apply()
            else if (e.key === Qt.Key_Right || (e.key === Qt.Key_Tab && !(e.modifiers & Qt.ShiftModifier))) root.preview((root.index + 1) % root.order.length)
            else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab) root.preview((root.index - 1 + root.order.length) % root.order.length)
            else if (e.key === Qt.Key_Down) root.preview(Math.min(root.order.length - 1, root.index + root.cols))
            else if (e.key === Qt.Key_Up) root.preview(Math.max(0, root.index - root.cols))
            else return
            e.accepted = true
        }
    }

    ColumnLayout {
        id: col
        spacing: 14
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: "󰏘"; color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
            Text { text: I18n.t("Temas"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 16; font.bold: true }
            Text {
                Layout.fillWidth: true
                text: ShellState.themes[root.previewing ? root.order[root.index] : ShellState.theme]?.name ?? ""
                color: ShellState.textDim
                elide: Text.ElideRight
                font.family: ShellState.uiFont; font.pixelSize: 13
            }
            // Tela cheia (seletor grande)
            Rectangle {
                implicitWidth: 30; implicitHeight: 30; radius: 15
                color: fullArea.containsMouse ? ShellState.s3 : "transparent"
                Text { anchors.centerIn: parent; text: "󰊓"; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
                MouseArea {
                    id: fullArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (root.previewing) root.revert(); root.closeRequested(); Quickshell.execDetached(["qs", "ipc", "call", "themepicker", "toggle"]) }
                }
            }
        }
        GridLayout {
            columns: root.cols
            rowSpacing: 12
            columnSpacing: 12
            Repeater {
                model: root.order
                ThemeCard {
                    required property string modelData
                    required property int index
                    themeId: modelData
                    width: root.cardW
                    Layout.preferredWidth: root.cardW
                    selected: modelData === root.original
                    focused: root.previewing && index === root.index
                    onClicked: root.apply(index)
                }
            }
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: I18n.t("Setas: prévia · Enter: aplicar · Esc: voltar")
            color: ShellState.textFaint
            font.family: ShellState.uiFont; font.pixelSize: 11
        }
    }
}
