// Bloco arredondado usado por cada módulo da barra
import QtQuick

Rectangle {
    id: root
    default property alias content: row.data
    signal clicked(var mouse)
    signal wheel(var wheel)

    implicitWidth: row.implicitWidth + 20
    implicitHeight: Theme.height - 8
    radius: Theme.radius
    color: area.containsMouse ? Qt.lighter(Theme.surface, 1.2) : Theme.surface
    Behavior on color { ColorAnimation { duration: 120 } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: mouse => root.clicked(mouse)
        onWheel: wheel => root.wheel(wheel)
    }
}
