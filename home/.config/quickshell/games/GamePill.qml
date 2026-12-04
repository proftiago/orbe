// Peça da tela do Orbe Jogos (Games.qml)
import QtQuick
import QtQuick.Layouts
import "../services"
import "../kit"

Rectangle {
    id: pill
    property string label: ""
    property bool checked: false
    property bool strong: false
    signal clicked()
    implicitWidth: pillTxt.implicitWidth + 26
    implicitHeight: 32
    radius: 16
    color: checked ? "#ffffff" : pillArea.containsMouse ? "#33ffffff" : "#1fffffff"
    Behavior on color { ColorAnimation { duration: Kit.durBase } }
    Text {
        id: pillTxt
        anchors.centerIn: parent
        text: pill.label
        color: pill.checked ? "#07080c" : "#ffffff"
        font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: pill.checked || pill.strong
    }
    MouseArea { id: pillArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.clicked() }
}
