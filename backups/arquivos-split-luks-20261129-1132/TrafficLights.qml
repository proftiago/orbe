// Os três botões do Mac (vermelho fecha, amarelo esconde, verde tela cheia);
// os símbolos aparecem ao passar o mouse, como no macOS.
import QtQuick
import Quickshell

Row {
    id: tl
    property var fm
    spacing: 8
    property bool hot: false
    Repeater {
        model: [[Finder.tlRed, "×", () => tl.fm.open = false], [Finder.tlYellow, "−", () => tl.fm.open = false],
                [Finder.tlGreen, "+", () => Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.fullscreen()"])]]
        Rectangle {
            required property var modelData
            width: 13; height: 13; radius: 6.5
            color: modelData[0]
            border.width: 0.5; border.color: Qt.darker(modelData[0], 1.25)
            Text {
                anchors.centerIn: parent; anchors.verticalCenterOffset: -1
                visible: tl.hot
                text: parent.modelData[1]
                color: Qt.rgba(0, 0, 0, 0.55); font.pixelSize: 11; font.bold: true
            }
            MouseArea {
                anchors.fill: parent; hoverEnabled: true
                onContainsMouseChanged: tl.hot = containsMouse
                onClicked: parent.modelData[2]()
            }
        }
    }
}
