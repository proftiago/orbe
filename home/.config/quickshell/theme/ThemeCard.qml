// Cartão de um tema: uma miniatura de janela nas cores do tema (barra lateral,
// cartão, botão de destaque e as cores de status) e o nome embaixo.
// Usado nas Configurações › Aparência e no seletor rápido (Super + T).
import QtQuick
import "../services"

Item {
    id: card
    property string themeId
    readonly property var t: ShellState.themes[themeId] ?? ({})
    property bool selected: false          // tema em uso
    property bool focused: false           // escolhido pelo teclado (seletor rápido)
    signal clicked()
    signal hovered()

    implicitWidth: 200
    implicitHeight: preview.height + 34

    Rectangle {
        id: preview
        width: parent.width
        height: Math.round(width * 0.62)
        radius: ShellState.rLg
        color: card.t.bg ?? "#000000"
        border.width: card.selected || card.focused ? 2 : 1
        border.color: card.selected ? (card.t.accent ?? "#ffffff") : card.focused ? Qt.alpha(card.t.fg ?? "#ffffff", 0.7) : Qt.alpha(card.t.fg ?? "#ffffff", 0.08)
        scale: area.pressed ? 0.97 : area.containsMouse || card.focused ? 1.03 : 1
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        clip: true

        // Barra lateral
        Rectangle {
            x: 6; y: 6
            width: parent.width * 0.28; height: parent.height - 12
            radius: ShellState.rSm
            color: card.t.s1 ?? "#121212"
            Column {
                x: 8; y: 10
                spacing: 6
                Rectangle { width: 26; height: 5; radius: 2.5; color: card.t.accent ?? "#ffffff" }
                Repeater {
                    model: 3
                    Rectangle { width: 20 + (index % 2) * 8; height: 4; radius: 2; color: card.t.fgFaint ?? "#6b6b6b" }
                }
            }
        }
        // Conteúdo
        Column {
            x: parent.width * 0.28 + 14; y: 12
            width: parent.width - x - 10
            spacing: 6
            Rectangle { width: parent.width * 0.6; height: 6; radius: 3; color: card.t.fg ?? "#ffffff" }
            Rectangle { width: parent.width * 0.85; height: 4; radius: 2; color: card.t.fgDim ?? "#8a8a8a" }
            Rectangle {
                width: parent.width; height: preview.height * 0.32
                radius: ShellState.rSm
                color: card.t.s2 ?? "#1c1c1e"
                Row {
                    anchors.left: parent.left; anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    // Bolinhas proporcionais ao cartão (cabem também no painel pequeno da ilha)
                    readonly property real dot: Math.max(5, Math.min(9, (parent.width - 16) / 6 - 4))
                    spacing: Math.max(3, dot * 0.5)
                    Repeater {
                        model: ["red", "orange", "yellow", "green", "blue", "magenta"]
                        Rectangle { width: parent.dot; height: parent.dot; radius: parent.dot / 2; color: card.t[modelData] ?? "#888888" }
                    }
                }
            }
            Rectangle {
                width: 44; height: 12; radius: 6
                color: card.t.accent ?? "#ffffff"
            }
        }
    }
    Row {
        anchors.top: preview.bottom; anchors.topMargin: 9
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 6
        Text {
            text: card.t.name ?? card.themeId
            color: card.selected ? ShellState.accent : ShellState.fg
            font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: card.selected
        }
        Text {
            visible: card.selected
            text: "󰄬"
            color: ShellState.accent
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: card.clicked()
        onContainsMouseChanged: if (containsMouse) card.hovered()
    }
}
