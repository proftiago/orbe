// OrbeKit · Botão de texto (com ícone opcional).
//   OButton { text: "Salvar"; primary: true; onClicked: ... }
// primary = cor de destaque; danger = vermelho; senão, cinza do tema.
import QtQuick
import "../services"

Rectangle {
    id: b
    property string text
    property string glyph: ""
    property bool primary: false
    property bool danger: false
    property bool enabled_: true
    property string tip: ""
    signal clicked()
    implicitHeight: Kit.ctlHeight
    implicitWidth: row.implicitWidth + 28
    radius: ShellState.rSm
    readonly property color base: danger ? ShellState.red : primary ? (ShellState.mono ? ShellState.fg : ShellState.accent) : ShellState.s3
    color: !enabled_ ? ShellState.s2 : area.pressed ? Qt.darker(base, 1.15) : area.containsMouse ? Qt.lighter(base, 1.12) : base
    Behavior on color { ColorAnimation { duration: Kit.durFast } }
    readonly property color ink: !enabled_ ? ShellState.textFaint
        : danger ? "#ffffff" : primary ? (ShellState.mono ? ShellState.bg : ShellState.onAccent) : ShellState.fg

    activeFocusOnTab: true
    Keys.onSpacePressed: if (enabled_) clicked()
    Keys.onReturnPressed: if (enabled_) clicked()
    Keys.onEnterPressed: if (enabled_) clicked()

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Text {
            visible: b.glyph !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: b.glyph; color: b.ink
            font.family: Kit.iconFont; font.pixelSize: 14
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: b.text; color: b.ink
            font.family: ShellState.uiFont; font.pixelSize: Kit.fsBody
            font.weight: b.primary || b.danger ? Font.DemiBold : Font.Medium
        }
    }
    OFocusRing { target: b }
    OTip { text: b.tip; shown: b.tip !== "" && area.containsMouse }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: b.enabled_
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
    }
}
