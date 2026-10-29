// Pequena esfera de vidro na cor dada: o mesmo desenho do orbe da tela de
// bloqueio, do login e do menu de boot, em miniatura. Marca o item escolhido
// (launcher), o que está ligado (menu rápido) e o que é novo (notificações).
import QtQuick
import QtQuick.Shapes
import "../services"

Item {
    id: dot
    property color color: ShellState.mono ? "#ffffff" : ShellState.accent
    property bool glow: true                 // halo suave em volta
    implicitWidth: 8; implicitHeight: 8
    readonly property real r: Math.min(width, height) / 2

    // Halo
    Rectangle {
        visible: dot.glow
        anchors.centerIn: parent
        width: dot.r * 4.4; height: width; radius: width / 2
        color: Qt.alpha(dot.color, 0.22)
        scale: 0.6
    }
    Shape {
        anchors.centerIn: parent
        width: dot.r * 2; height: width
        preferredRendererType: Shape.CurveRenderer
        // Corpo: luz de cima à esquerda, a cor por baixo
        ShapePath {
            strokeWidth: 0; strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: dot.r * 0.7; centerY: dot.r * 0.6; centerRadius: dot.r * 1.5
                focalX: centerX; focalY: centerY
                GradientStop { position: 0; color: Qt.tint(dot.color, "#b3ffffff") }
                GradientStop { position: 0.55; color: dot.color }
                GradientStop { position: 1; color: Qt.darker(dot.color, 1.9) }
            }
            PathAngleArc { centerX: dot.r; centerY: dot.r; radiusX: dot.r; radiusY: dot.r; startAngle: 0; sweepAngle: 360 }
        }
    }
}
