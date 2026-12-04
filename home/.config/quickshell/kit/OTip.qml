// OrbeKit · Dica (tooltip). Fica dentro do controle e aparece embaixo dele
// depois de meio segundo com o mouse parado em cima.
//   OTip { text: "Wi-Fi e bateria"; shown: hover.hovered }
// below: false → aparece em cima. Sai da tela? encosta na borda da janela.
import QtQuick
import "../services"

Item {
    id: tip
    property string text
    property bool shown: false
    property bool below: true
    property int delay: 550
    anchors.fill: parent
    z: 1000

    property bool armed: false
    onShownChanged: { if (shown) wait.restart(); else { wait.stop(); armed = false } }
    Timer { id: wait; interval: tip.delay; onTriggered: tip.armed = true }

    Rectangle {
        id: bubble
        visible: opacity > 0
        opacity: tip.armed && tip.text !== "" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Kit.durFast } }
        width: Math.min(label.implicitWidth + 20, 280)
        height: label.implicitHeight + 12
        radius: ShellState.rXs + 2
        color: ShellState.s1
        border.width: 1
        border.color: Qt.alpha(ShellState.fg, 0.12)
        // Centralizada no controle, sem sair da janela
        readonly property point origin: { tip.armed; return tip.mapToItem(null, 0, 0) }
        readonly property real winW: tip.Window.window?.width ?? 4000
        x: {
            const want = (tip.width - width) / 2
            const gx = origin.x + want
            return want - Math.max(0, gx + width - winW + 6) + Math.max(0, 6 - gx)
        }
        y: tip.below ? tip.height + 6 : -height - 6
        Text {
            id: label
            anchors.centerIn: parent
            width: Math.min(implicitWidth, 260)
            text: tip.text
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            color: ShellState.fg
            font.family: ShellState.uiFont
            font.pixelSize: Kit.fsCaption
        }
    }
}
