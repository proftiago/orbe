// Botão redondo da pill única (Bar.qml, ShellState.barLayout "pill"): ícone,
// texto opcional (ex.: bateria em %) e um círculo na cor de destaque que acende
// com o mouse em cima, como os botões da barra do ML4W.
import QtQuick
import "../services"

Rectangle {
    id: btn
    property string glyph: ""
    property string label: ""
    property bool lit: false     // ligado/ativo: ícone na cor de destaque
    property bool dim: false     // desligado: ícone apagado
    property bool warn: false    // alerta (bateria fraca): vermelho
    property bool badge: false   // pontinho no canto (notificações)
    signal clicked()
    signal rightClicked()
    signal wheeled(bool up)

    readonly property color tint: ShellState.mono ? ShellState.fg : ShellState.accent
    readonly property bool hot: hover.hovered

    // barra macOS: retângulo cinza suave ao passar o mouse
    readonly property bool mac: ShellState.barLayout === "mac"
    implicitWidth: label ? row.implicitWidth + 16 : mac ? 36 : 26
    implicitHeight: 26
    radius: mac ? 7 : 13
    color: mac ? (hot ? Qt.alpha(ShellState.fg, 0.16) : "transparent") : hot ? tint : Qt.alpha(tint, 0)
    Behavior on color { ColorAnimation { duration: 260; easing.type: Easing.OutQuint } }
    anchors.verticalCenter: parent?.verticalCenter

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: btn.glyph
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: btn.mac ? 17 : 15
            color: btn.hot && !btn.mac ? ShellState.bg : btn.warn ? ShellState.red : btn.lit ? btn.tint : btn.dim ? ShellState.textFaint : ShellState.fg
            Behavior on color { ColorAnimation { duration: 260; easing.type: Easing.OutQuint } }
        }
        Text {
            visible: btn.label !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: btn.label
            font.family: ShellState.uiFont
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: btn.hot && !btn.mac ? ShellState.bg : btn.warn ? ShellState.red : ShellState.fg
        }
    }

    // Pontinho de aviso
    Rectangle {
        width: 8; height: 8; radius: 4
        x: btn.width - width - 4; y: 4
        color: btn.tint
        border.width: 1.5
        border.color: ShellState.bg
        scale: btn.badge ? 1 : 0
        Behavior on scale { SpringAnimation { spring: 5; damping: 0.22 } }
    }

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: btn.clicked() }
    TapHandler { acceptedButtons: Qt.RightButton; onTapped: btn.rightClicked() }
    WheelHandler { onWheel: ev => btn.wheeled(ev.angleDelta.y > 0) }
    scale: hover.hovered ? 1.06 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutQuad } }
}
