// Peça da tela do Orbe Jogos (Games.qml)
import QtQuick
import QtQuick.Layouts
import "../services"

Item {
    id: tg
    property string label: ""
    property string hint: ""
    property bool checked: false
    signal toggled()
    Layout.fillWidth: true
    implicitHeight: Math.max(tgCol.implicitHeight, 28) + 10
    ColumnLayout {
        id: tgCol
        anchors.left: parent.left; anchors.right: sw.left; anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Text { Layout.fillWidth: true; text: tg.label; color: "#ffffff"; wrapMode: Text.WordWrap; font.family: ShellState.uiFont; font.pixelSize: 14 }
        Text { Layout.fillWidth: true; visible: tg.hint !== ""; text: tg.hint; color: "#8cffffff"; wrapMode: Text.WordWrap; font.family: ShellState.uiFont; font.pixelSize: 12 }
    }
    Rectangle {
        id: sw
        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
        width: 44; height: 26; radius: 13
        color: tg.checked ? ShellState.accent : "#33ffffff"
        Behavior on color { ColorAnimation { duration: 150 } }
        Rectangle {
            width: 20; height: 20; radius: 10; y: 3
            x: tg.checked ? parent.width - width - 3 : 3
            color: tg.checked ? ShellState.onAccent : "#ffffff"
            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: tg.toggled() }
}
