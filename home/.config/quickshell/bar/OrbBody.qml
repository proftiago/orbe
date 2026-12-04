// Corpo das bolinhas da barra (StatusBall, MediaBall) desenhado como um orbe
// de verdade: esfera escura iluminada de cima à esquerda, com um brilho
// pequeno e o reflexo da cor de destaque embaixo. Na borda, um fio fino
// mostra um nível (bateria, música) no lugar do anel grosso antigo.
import QtQuick
import QtQuick.Shapes
import "../services"
import "../kit"

Item {
    id: orb
    anchors.fill: parent

    property real level: -1                 // 0..1 = fio do nível na borda; -1 = sem fio
    property color levelColor: ShellState.accent
    property bool shaded: true              // false = só o fio (a esfera fica por conta de quem usa)

    readonly property real r: Math.min(width, height) / 2
    readonly property color lit: Qt.tint(ShellState.s4, Qt.alpha(ShellState.fg, 0.16))
    readonly property color mid: ShellState.s2
    readonly property color dark: Qt.tint(ShellState.bg, "#59000000")

    // Esfera
    Shape {
        anchors.fill: parent
        visible: orb.shaded
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: orb.width * 0.36; centerY: orb.height * 0.3
                centerRadius: orb.r * 1.5
                focalX: centerX; focalY: centerY
                GradientStop { position: 0; color: orb.lit }
                GradientStop { position: 0.45; color: orb.mid }
                GradientStop { position: 1; color: orb.dark }
            }
            PathAngleArc { centerX: orb.r; centerY: orb.r; radiusX: orb.r; radiusY: orb.r; startAngle: 0; sweepAngle: 360 }
        }
    }

    // Reflexo da cor de destaque na parte de baixo (a luz que volta do chão)
    Shape {
        anchors.fill: parent
        visible: orb.shaded
        opacity: 0.55
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: orb.width * 0.62; centerY: orb.height * 1.05
                centerRadius: orb.r * 0.95
                focalX: centerX; focalY: centerY
                GradientStop { position: 0; color: Qt.alpha(ShellState.accent, 0.45) }
                GradientStop { position: 1; color: Qt.alpha(ShellState.accent, 0) }
            }
            PathAngleArc { centerX: orb.r; centerY: orb.r; radiusX: orb.r; radiusY: orb.r; startAngle: 0; sweepAngle: 360 }
        }
    }

    // Brilho (a janela de luz refletida)
    Rectangle {
        visible: orb.shaded
        x: orb.width * 0.2; y: orb.height * 0.1
        width: orb.width * 0.36; height: orb.height * 0.2
        radius: height / 2
        rotation: -32
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha("#ffffff", 0.32) }
            GradientStop { position: 1; color: Qt.alpha("#ffffff", 0) }
        }
    }

    // Contorno quase invisível + fio do nível
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Qt.alpha(ShellState.fg, 0.08)
            strokeWidth: 1
            fillColor: "transparent"
            PathAngleArc { centerX: orb.r; centerY: orb.r; radiusX: orb.r - 0.5; radiusY: orb.r - 0.5; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeColor: orb.level >= 0 ? orb.levelColor : "transparent"
            strokeWidth: 1.6
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: orb.r; centerY: orb.r
                radiusX: orb.r - 1; radiusY: orb.r - 1
                startAngle: -90
                sweepAngle: 360 * Math.max(0.01, Math.min(1, orb.level))
                Behavior on sweepAngle { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
            }
            Behavior on strokeColor { ColorAnimation { duration: Kit.durSlow } }
        }
    }
}
