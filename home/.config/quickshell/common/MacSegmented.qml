// Controle segmentado do macOS: trilho cinza e a opção escolhida numa cápsula
// mais clara.  MacSegmented { model: [["a", "Uma"], ["b", "Outra"]]; value: x; onPicked: v => x = v }
import QtQuick
import "../services"
import "../kit"

Rectangle {
    id: seg
    property var model: []
    property var value
    property int itemHeight: 26
    signal picked(var v)
    implicitWidth: row.implicitWidth + 4
    implicitHeight: itemHeight + 4
    radius: 8
    color: Qt.alpha(ShellState.fg, 0.08)
    Row {
        id: row
        x: 2; y: 2
        Repeater {
            model: seg.model
            Rectangle {
                required property var modelData
                required property int index
                readonly property bool sel: String(seg.value) === String(modelData[0])
                width: lT.implicitWidth + 26; height: seg.itemHeight
                radius: 6
                color: sel ? (ShellState.light ? "#ffffff" : Qt.alpha(ShellState.fg, 0.22)) : sA.containsMouse ? Qt.alpha(ShellState.fg, 0.06) : "transparent"
                Behavior on color { ColorAnimation { duration: Kit.durFast } }
                // separador fino entre opções não escolhidas
                Rectangle {
                    visible: index > 0 && !parent.sel && String(seg.value) !== String(seg.model[index - 1][0])
                    width: 1; height: parent.height * 0.5
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.alpha(ShellState.fg, 0.14)
                }
                Text {
                    id: lT
                    anchors.centerIn: parent
                    text: parent.modelData[1]
                    color: ShellState.fg
                    font.family: ShellState.uiFont; font.pixelSize: 12
                    font.weight: parent.sel ? Font.DemiBold : Font.Normal
                }
                MouseArea { id: sA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: seg.picked(parent.modelData[0]) }
            }
        }
    }
}
