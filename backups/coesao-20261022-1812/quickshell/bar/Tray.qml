// Ícones da bandeja do sistema (Discord, Steam, etc.)
import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray

Pill {
    id: root
    visible: SystemTray.items.values.length > 0

    Repeater {
        model: SystemTray.items
        IconImage {
            id: icon
            required property var modelData
            source: modelData.icon
            implicitSize: 16
            anchors.verticalCenter: parent?.verticalCenter

            QsMenuAnchor {
                id: menu
                menu: icon.modelData.menu
                anchor.item: icon
                anchor.edges: Edges.Bottom
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: m => {
                    if (m.button === Qt.RightButton || icon.modelData.onlyMenu) menu.open()
                    else icon.modelData.activate()
                }
            }
        }
    }
}
