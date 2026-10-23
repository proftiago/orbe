// Campo de busca padrão dos apps do Orbe: lupa, texto, "×" para limpar e Esc
// para fechar. O app abre com Ctrl+F (open()) e lê `text`.
//   SearchBar { id: search; hint: I18n.t("Buscar tarefas") }
//   Shortcut { sequence: "Ctrl+F"; onActivated: search.open() }
import QtQuick
import QtQuick.Layouts
import "../services"

Rectangle {
    id: sb
    property alias text: input.text
    property string hint: I18n.t("Buscar")
    property bool active: false            // aberta (Ctrl+F) ou com texto
    readonly property bool searching: input.text.trim() !== ""
    signal accepted()
    function open() { active = true; input.forceActiveFocus(); input.selectAll() }
    function close() { input.text = ""; active = false; input.focus = false }

    visible: active || searching
    Layout.fillWidth: true
    implicitHeight: visible ? 40 : 0
    radius: ShellState.rXl
    color: ShellState.s1
    border.width: input.activeFocus ? 1 : 0
    border.color: Qt.alpha(ShellState.accent, 0.6)

    Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
    TextInput {
        id: input
        anchors.fill: parent; anchors.leftMargin: 40; anchors.rightMargin: 40
        verticalAlignment: TextInput.AlignVCenter
        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14
        clip: true
        Keys.onEscapePressed: e => { sb.close(); e.accepted = true }
        onAccepted: sb.accepted()
        Text { anchors.verticalCenter: parent.verticalCenter; visible: !input.text; text: sb.hint; color: ShellState.textFaint; font: input.font }
    }
    Rectangle {
        anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
        width: 26; height: 26; radius: 13
        color: clA.containsMouse ? ShellState.s3 : "transparent"
        Text { anchors.centerIn: parent; text: "󰅖"; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13 }
        MouseArea { id: clA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sb.close() }
    }
}
