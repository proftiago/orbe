// Controle deslizante da página Dock: lê e grava DockState.cfg[key]
import QtQuick
import QtQuick.Layouts
import "../services"

ColumnLayout {
    id: sl
    property string label
    property string key
    property real from: 0
    property real to: 100
    property real step: 1
    property string unit: ""
    property bool percent: false
    readonly property real value: DockState.cfg[key] ?? from
    readonly property real frac: Math.max(0, Math.min(1, (value - from) / (to - from)))
    Layout.fillWidth: true
    spacing: 8
    RowLayout {
        Layout.fillWidth: true
        Text { Layout.fillWidth: true; text: sl.label; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        Text { text: sl.percent ? Math.round(sl.value * 100) + "%" : Math.round(sl.value) + sl.unit; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
    }
    Item {
        Layout.fillWidth: true
        implicitHeight: 22
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width; height: 4; radius: 2
            color: Qt.alpha(ShellState.fg, 0.14)
            Rectangle { width: sl.frac * parent.width; height: 4; radius: 2; color: ShellState.accent }
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: sl.frac * (parent.width - width)
            width: 20; height: 20; radius: 10
            color: "#ffffff"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.12)
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            function apply(mx) {
                const f = Math.max(0, Math.min(1, mx / width))
                const v = Math.round((sl.from + f * (sl.to - sl.from)) / sl.step) * sl.step
                const r = Math.round(v * 100) / 100
                if (r !== sl.value) DockState.set(sl.key, r)
            }
            onPressed: m => apply(m.x)
            onPositionChanged: m => { if (pressed) apply(m.x) }
        }
    }
}
