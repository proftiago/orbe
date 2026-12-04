// OrbeKit · Botão só de ícone, redondo, com dica ao parar o mouse em cima.
//   OIconButton { glyph: "󰆴"; tip: "Apagar"; onClicked: ... }
import QtQuick
import "../services"

Rectangle {
    id: b
    property string glyph
    property string tip: ""
    property bool active: false
    property bool danger: false
    property color ink: danger ? ShellState.red : active ? (ShellState.mono ? ShellState.bg : ShellState.onAccent) : ShellState.fgSoft
    property int size: Kit.iconBtn
    property int glyphSize: 15
    signal clicked()
    signal rightClicked()
    opacity: enabled ? 1 : 0.35
    implicitWidth: size
    implicitHeight: size
    radius: size / 2
    color: active ? (ShellState.mono ? ShellState.fg : ShellState.accent)
         : area.containsMouse ? Qt.alpha(ShellState.fg, area.pressed ? 0.16 : 0.09) : "transparent"
    Behavior on color { ColorAnimation { duration: Kit.durFast } }

    activeFocusOnTab: true
    Keys.onSpacePressed: clicked()
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()

    Text {
        anchors.centerIn: parent
        text: b.glyph; color: b.ink
        font.family: Kit.iconFont; font.pixelSize: b.glyphSize
    }
    OFocusRing { target: b }
    OTip { text: b.tip; shown: b.tip !== "" && (area.containsMouse || b.activeFocus) }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: b.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: m => { if (!b.enabled) return; m.button === Qt.RightButton ? b.rightClicked() : b.clicked() }
    }
}
