// Ícone colorido no estilo do macOS: quadrado arredondado com degradê e o
// símbolo em branco (barras laterais e listas dos apps do Orbe).
import QtQuick

Rectangle {
    id: mi
    property string glyph: ""
    property color tint: "#8e8e93"
    property int size: 22
    width: size; height: size
    implicitWidth: size; implicitHeight: size
    radius: size * 0.26
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.lighter(mi.tint, 1.18) }
        GradientStop { position: 1; color: Qt.darker(mi.tint, 1.08) }
    }
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.14)
    Text {
        anchors.centerIn: parent
        text: mi.glyph
        color: "#ffffff"
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: Math.round(mi.size * 0.6)
    }
}
