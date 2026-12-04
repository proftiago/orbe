// Bolinha de status ao lado da ilha: Wi-Fi no estilo do iPhone (ponto + dois
// arcos, acesos conforme o sinal) e um anel com o nível da bateria.
// Anel: verde acima de 20%, vermelho em 20% ou menos, azul no carregador.
// Pontinho branco no canto: há notificações (ficam no menu rápido).
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../services"
import "../kit"

Rectangle {
    id: root
    implicitWidth: 34
    implicitHeight: 34
    radius: width / 2
    color: ShellState.panel

    // ---- Wi-Fi (nmcli a cada 5s) ----
    property bool online: false
    property int signal: 0          // 0..100
    readonly property int bars: !online ? 0 : signal > 66 ? 3 : signal > 33 ? 2 : 1

    Process {
        id: net
        command: ["sh", "-c",
            "nmcli -t -f TYPE,STATE dev | grep -qE '^(wifi|ethernet):connected' && echo on || echo off; " +
            "nmcli -t -f IN-USE,SIGNAL dev wifi list --rescan no 2>/dev/null | grep '^\\*' | cut -d: -f2"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                root.online = lines[0] === "on"
                // Cabo sem Wi-Fi conta como sinal cheio
                root.signal = lines[1] ? parseInt(lines[1]) : (root.online ? 100 : 0)
            }
        }
    }
    Timer { interval: 5000; running: true; repeat: true; triggeredOnStart: true; onTriggered: net.running = true }

    // ---- Bateria (UPower) ----
    readonly property var bat: UPower.displayDevice
    readonly property bool hasBattery: bat?.isLaptopBattery ?? false
    readonly property real level: bat?.percentage ?? 0     // 0..1
    readonly property bool plugged: !UPower.onBattery
    readonly property color ringColor: plugged ? ShellState.blue
                                     : level <= 0.20 ? ShellState.red : ShellState.green

    // Anel: trilho apagado + arco do nível, começando no topo
    Shape {
        anchors.fill: parent
        visible: root.hasBattery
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
            strokeColor: root.ringColor
            strokeWidth: 2.5
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2; centerY: root.height / 2
                radiusX: root.width / 2 - 2.5; radiusY: radiusX
                startAngle: -90
                sweepAngle: 360 * Math.max(0.01, Math.min(1, root.level))
                Behavior on sweepAngle { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
            }
            Behavior on strokeColor { ColorAnimation { duration: Kit.durSlow } }
        }
    }

    // Símbolo do Wi-Fi: ponto (1 barra) e dois arcos (2 e 3 barras)
    Shape {
        id: wifi
        readonly property real cx: root.width / 2
        readonly property real cy: root.height / 2 + 5
        readonly property color on: ShellState.fg
        readonly property color off: "#3a3a3a"
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.bars >= 1 ? wifi.on : wifi.off
            PathAngleArc { centerX: wifi.cx; centerY: wifi.cy; radiusX: 1.9; radiusY: 1.9; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeWidth: 2.3
            strokeColor: root.bars >= 2 ? wifi.on : wifi.off
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: wifi.cx; centerY: wifi.cy; radiusX: 5.6; radiusY: 5.6; startAngle: -135; sweepAngle: 90 }
        }
        ShapePath {
            strokeWidth: 2.3
            strokeColor: root.bars >= 3 ? wifi.on : wifi.off
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: wifi.cx; centerY: wifi.cy; radiusX: 9.6; radiusY: 9.6; startAngle: -135; sweepAngle: 90 }
        }
    }

    // Aviso de notificações: pontinho branco sobre o anel, canto superior direito
    Rectangle {
        width: 9; height: 9; radius: 4.5
        x: root.width - width - 1; y: 1
        color: ShellState.accent
        border.width: 2
        border.color: ShellState.panel
        scale: Notifs.count > 0 ? 1 : 0
        Behavior on scale { SpringAnimation { spring: 5; damping: ShellState.reduceMotion ? 1 : 0.22 } }
    }
}
