// Item da barra lateral no estilo do macOS: símbolo (ou ícone colorido, com
// `tint`), nome, número à direita; selecionado = cápsula cinza translúcida.
import QtQuick
import QtQuick.Layouts
import "../services"
import "../kit"

Rectangle {
    id: nr
    property string glyph: ""
    property color tint: "transparent"      // com cor: vira um MacIcon
    property color glyphColor: ShellState.accent
    property string label
    property string badge: ""
    property bool selected: false
    property string imageSource: ""
    signal clicked()
    signal rightClicked()
    Layout.fillWidth: true
    implicitHeight: 30
    radius: 8
    color: selected ? Qt.alpha(ShellState.fg, ShellState.light ? 0.10 : 0.12)
         : nrA.containsMouse ? Qt.alpha(ShellState.fg, 0.05) : "transparent"
    Behavior on color { ColorAnimation { duration: Kit.durFast } }
    readonly property bool colored: tint.a > 0
    MacIcon {
        id: ico
        visible: nr.colored
        x: 6; anchors.verticalCenter: parent.verticalCenter
        size: 20
        glyph: nr.glyph
        tint: nr.colored ? nr.tint : "#8e8e93"
    }
    Text {
        id: gl
        visible: !nr.colored && nr.imageSource === ""
        x: 8; width: 18
        horizontalAlignment: Text.AlignHCenter
        anchors.verticalCenter: parent.verticalCenter
        text: nr.glyph
        color: nr.glyphColor
        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15
    }
    Image {
        visible: nr.imageSource !== ""
        x: 7; anchors.verticalCenter: parent.verticalCenter
        width: 18; height: 18
        sourceSize: Qt.size(36, 36)
        source: nr.imageSource
    }
    Text {
        anchors.left: parent.left; anchors.leftMargin: 34
        anchors.right: bd.left; anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        text: nr.label
        color: ShellState.fg
        font.family: ShellState.uiFont; font.pixelSize: 13
        font.weight: nr.selected ? Font.Medium : Font.Normal
    }
    Text {
        id: bd
        anchors.right: parent.right; anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        visible: nr.badge !== ""
        text: nr.badge
        color: ShellState.textFaint
        font.family: ShellState.uiFont; font.pixelSize: 12
    }
    MouseArea {
        id: nrA
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: m => m.button === Qt.RightButton ? nr.rightClicked() : nr.clicked()
    }
}
