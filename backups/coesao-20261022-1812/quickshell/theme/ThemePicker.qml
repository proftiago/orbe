// Seletor de temas em tela cheia (botão "tela cheia" do painel de temas da ilha):
// Setas/Tab escolhem e mostram o tema na hora (prévia ao vivo na ilha e nos
// menus); Enter ou clique aplica no sistema todo; Esc volta ao que estava.
//   qs ipc call themepicker toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../services"

Scope {
    id: root
    property bool shown: false
    property int index: 0
    property string original: ""           // tema antes de abrir (Esc volta)
    property var originalChoice: null
    readonly property var order: ShellState.themeOrder
    property var screenAt: null

    IpcHandler {
        target: "themepicker"
        function toggle(): void { root.shown ? root.cancel() : root.open() }
    }
    function open() {
        screenAt = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        original = ShellState.theme
        originalChoice = ShellState.choice
        index = Math.max(0, order.indexOf(original))
        shown = true
    }
    // Prévia: só a interface muda (sem salvar e sem mexer no terminal/GTK)
    function preview(i) {
        index = (i + order.length) % order.length
        ShellState.theme = order[index]
        ShellState.choice = { mode: "theme", index: 0 }
    }
    function apply(i) {
        const id = order[i ?? index]
        ShellState.theme = original           // setTheme salva e leva para o sistema
        ShellState.choice = originalChoice
        ShellState.setTheme(id)
        shown = false
    }
    function cancel() {
        if (shown) { ShellState.theme = original; ShellState.choice = originalChoice }
        shown = false
    }

    PanelWindow {
        visible: root.shown
        screen: root.screenAt
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "orbe-themes"
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            color: Qt.alpha("#000000", 0.5)
            MouseArea { anchors.fill: parent; onClicked: root.cancel() }
        }

        Rectangle {
            id: box
            anchors.centerIn: parent
            readonly property int cols: parent.width > 1100 ? 3 : 3
            readonly property int cardW: Math.min(220, (parent.width - 160) / cols - 18)
            width: grid.implicitWidth + 56
            height: col.implicitHeight + 48
            radius: 30
            color: ShellState.panel
            border.color: Qt.alpha(ShellState.fg, 0.08)
            MouseArea { anchors.fill: parent }   // clique dentro não fecha

            focus: root.shown
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Escape) root.cancel()
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) root.apply()
                else if (e.key === Qt.Key_Right || (e.key === Qt.Key_Tab && !(e.modifiers & Qt.ShiftModifier))) root.preview(root.index + 1)
                else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab) root.preview(root.index - 1)
                else if (e.key === Qt.Key_Down) root.preview(Math.min(root.order.length - 1, root.index + box.cols))
                else if (e.key === Qt.Key_Up) root.preview(Math.max(0, root.index - box.cols))
                else return
                e.accepted = true
            }

            ColumnLayout {
                id: col
                anchors.centerIn: parent
                spacing: 18
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: I18n.t("Temas"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true; Layout.fillWidth: true }
                    Text { text: I18n.t("Setas: prévia · Enter: aplicar · Esc: voltar"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                }
                GridLayout {
                    id: grid
                    columns: box.cols
                    rowSpacing: 16
                    columnSpacing: 18
                    Repeater {
                        model: root.order
                        ThemeCard {
                            required property string modelData
                            required property int index
                            themeId: modelData
                            width: box.cardW
                            Layout.preferredWidth: box.cardW
                            selected: modelData === root.original
                            focused: index === root.index
                            onClicked: root.apply(index)
                        }
                    }
                }
            }
        }
    }
}
