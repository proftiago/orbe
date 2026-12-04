// Botão arredondado das páginas (primary = na cor de destaque; danger = vermelho)
import QtQuick
import "../services"
import "../kit"

Rectangle {
    id: pb
    property string label
    property string icon: ""
    property bool primary: false
    property bool danger: false
    property bool busy: false
    signal activated()
    implicitWidth: row.implicitWidth + 26
    implicitHeight: 30
    radius: 8
    opacity: enabled ? 1 : 0.4
    color: danger ? (area.containsMouse ? ShellState.red : ShellState.red)
         : primary ? (area.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent)
         : (area.containsMouse ? Qt.alpha(ShellState.fg, 0.14) : Qt.alpha(ShellState.fg, 0.09))
    Behavior on color { ColorAnimation { duration: Kit.durFast } }
    readonly property color fg: danger ? "#ffffff" : primary ? ShellState.onAccent : ShellState.fg
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        Text {
            visible: pb.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: pb.icon
            color: pb.fg
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
            RotationAnimation on rotation {
                running: pb.busy; loops: Animation.Infinite; from: 0; to: 360; duration: 900
                onRunningChanged: if (!running) parent.rotation = 0
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: pb.busy ? I18n.t("Aguarde...") : pb.label
            color: pb.fg
            font.family: ShellState.uiFont; font.pixelSize: 13; font.weight: Font.Medium
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (!pb.busy) pb.activated()
    }
}
