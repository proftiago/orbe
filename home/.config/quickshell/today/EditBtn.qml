// Botão em pílula da barra do modo edição dos widgets (today/Widgets.qml)
import QtQuick
import "../services"

Rectangle {
    id: tb
    property string label
    property bool active: false
    signal activated()
    implicitWidth: tbT.implicitWidth + 24; implicitHeight: 32
    radius: 16
    color: active ? ShellState.accent : tbA.containsMouse ? ShellState.s3 : ShellState.s2
    Text { id: tbT; anchors.centerIn: parent; text: tb.label; color: tb.active ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
    MouseArea { id: tbA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tb.activated() }
}
