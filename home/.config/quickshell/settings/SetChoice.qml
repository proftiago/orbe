// Escolha no estilo do controle segmentado do macOS: model = [[valor, texto], …]
// Cabendo numa linha, vira um segmentado; senão quebra em pílulas soltas.
import QtQuick
import "../services"
import "../kit"

Item {
    id: ch
    property var model: []
    property var value
    signal picked(var v)
    readonly property bool segmented: flow.childrenRect.height <= 28
    implicitWidth: flow.childrenRect.width + 4
    implicitHeight: flow.childrenRect.height + 4
    Rectangle {
        visible: ch.segmented
        width: flow.childrenRect.width + 4; height: parent.height
        radius: 9
        color: Qt.alpha(ShellState.fg, 0.07)
    }
    Flow {
        id: flow
        x: 2; y: 2
        width: Math.max(80, ch.width - 4)
        spacing: ch.segmented ? 0 : 6
        Repeater {
            model: ch.model
            Rectangle {
                required property var modelData
                readonly property bool sel: String(ch.value) === String(modelData[0])
                width: cT.implicitWidth + 24; height: 28; radius: 7
                color: sel ? ShellState.accent
                     : cA.containsMouse ? Qt.alpha(ShellState.fg, 0.09)
                     : ch.segmented ? "transparent" : Qt.alpha(ShellState.fg, 0.07)
                Behavior on color { ColorAnimation { duration: Kit.durFast } }
                Text { id: cT; anchors.centerIn: parent; text: parent.modelData[1]; color: parent.sel ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.weight: parent.sel ? Font.DemiBold : Font.Normal }
                MouseArea { id: cA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ch.picked(parent.modelData[0]) }
            }
        }
    }
}
