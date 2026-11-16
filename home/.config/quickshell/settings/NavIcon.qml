// Ícone colorido da barra lateral, no estilo do macOS: quadrado arredondado
// com degradê suave e o símbolo em branco.
import QtQuick

Rectangle {
    id: ni
    property string glyph: ""
    property color tint: "#8e8e93"
    property int size: 22
    width: size; height: size
    radius: size * 0.26
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.lighter(ni.tint, 1.18) }
        GradientStop { position: 1; color: Qt.darker(ni.tint, 1.08) }
    }
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.14)
    Text {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: ni.size * 0.02
        text: ni.glyph
        color: "#ffffff"
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: Math.round(ni.size * 0.62)
    }
}
