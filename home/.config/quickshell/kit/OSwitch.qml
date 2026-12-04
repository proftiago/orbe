// OrbeKit · Interruptor. O único do Orbe: mesmo tamanho, cor e mola em todo
// lugar. Funciona no mouse e no teclado (Tab chega nele; Espaço/Enter troca).
//   OSwitch { on: algo; onToggled: fazAlgo(!algo) }
import QtQuick
import "../services"

Rectangle {
    id: sw
    property bool on: false
    property bool enabled_: true
    signal toggled()
    implicitWidth: Kit.switchW
    implicitHeight: Kit.switchH
    radius: height / 2
    color: on ? (ShellState.mono ? ShellState.fg : ShellState.accent) : ShellState.s4
    opacity: enabled_ ? 1 : 0.45
    Behavior on color { ColorAnimation { duration: Kit.durBase } }

    activeFocusOnTab: true
    Keys.onSpacePressed: if (enabled_) toggled()
    Keys.onReturnPressed: if (enabled_) toggled()
    Keys.onEnterPressed: if (enabled_) toggled()

    Rectangle {
        width: sw.height - 4; height: width; radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: sw.on ? sw.width - width - 2 : 2
        color: sw.on ? (ShellState.mono ? ShellState.bg : ShellState.onAccent) : "#ffffff"
        Behavior on x { SpringAnimation { spring: ShellState.springPop; damping: 0.5; epsilon: 0.2 } }
    }
    OFocusRing { target: sw }
    MouseArea {
        anchors.fill: parent
        anchors.margins: -4
        enabled: sw.enabled_
        cursorShape: Qt.PointingHandCursor
        onClicked: sw.toggled()
    }
}
