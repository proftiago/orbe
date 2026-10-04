// Bolinha do player (à esquerda da ilha): capa redonda com anel de progresso
// da música; nota musical quando não há nada. Pausado, a capa fica apagada.
import QtQuick
import QtQuick.Shapes
import Quickshell.Widgets
import "../services"

Rectangle {
    id: root
    implicitWidth: 34
    implicitHeight: 34
    radius: width / 2
    color: ShellState.panel

    readonly property bool has: Media.player !== null

    // Nota musical (sem player ou sem capa)
    Text {
        anchors.centerIn: parent
        visible: !root.has || cover.status !== Image.Ready
        text: "󰎆"
        color: root.has ? ShellState.fg : ShellState.textFaint
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 16
    }

    // Capa redonda
    ClippingRectangle {
        anchors.centerIn: parent
        width: 24; height: 24
        radius: 12
        color: "transparent"
        visible: root.has && cover.status === Image.Ready
        opacity: Media.playing ? 1 : 0.45
        Behavior on opacity { NumberAnimation { duration: 200 } }
        Image {
            id: cover
            anchors.fill: parent
            source: Media.player?.trackArtUrl ?? ""
            sourceSize: Qt.size(64, 64)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    // Anel de progresso da música (mesmo desenho do anel da bateria)
    Shape {
        anchors.fill: parent
        visible: root.has
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: ShellState.s3
            strokeWidth: 2.5
            fillColor: "transparent"
            PathAngleArc {
                centerX: root.width / 2; centerY: root.height / 2
                radiusX: root.width / 2 - 2.5; radiusY: radiusX
                startAngle: 0; sweepAngle: 360
            }
        }
        ShapePath {
            strokeColor: ShellState.accent
            strokeWidth: 2.5
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2; centerY: root.height / 2
                radiusX: root.width / 2 - 2.5; radiusY: radiusX
                startAngle: -90
                sweepAngle: 360 * Math.max(0.01, Media.progress)
                Behavior on sweepAngle { NumberAnimation { duration: 900; easing.type: Easing.Linear } }
            }
        }
    }
}
