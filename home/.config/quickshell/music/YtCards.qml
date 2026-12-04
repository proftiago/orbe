// Álbuns ou playlists numa faixa que rola de lado (music/YtPanel): capa,
// nome e artista; clique abre a lista de músicas
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../services"

ListView {
    id: strip
    property var items: []
    property string kind: "album"        // album | playlist
    visible: items.length > 0
    Layout.fillWidth: true
    implicitHeight: 176
    orientation: ListView.Horizontal
    spacing: 10
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    model: items
    delegate: Item {
        id: card
        required property var modelData
        width: 128; height: 176
        ClippingRectangle {
            id: cover
            width: 128; height: 128
            radius: ShellState.rMd
            color: Qt.rgba(1, 1, 1, 0.08)
            Image { anchors.fill: parent; source: card.modelData?.thumb ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize: Qt.size(256, 256) }
            scale: cardA.containsMouse ? 1.04 : 1
            Behavior on scale { SpringAnimation { spring: ShellState.springPop; damping: ShellState.dampPop; epsilon: 0.005 } }
        }
        Text { y: 134; width: 128; elide: Text.ElideRight; text: parent.modelData.title ?? ""; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
        Text { y: 152; width: 128; elide: Text.ElideRight; text: [parent.modelData.artist, parent.modelData.year].filter(x => x).join(" · "); color: Qt.rgba(1, 1, 1, 0.55); font.family: ShellState.uiFont; font.pixelSize: 12 }
        MouseArea {
            id: cardA
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: YtMusic.open(strip.kind, parent.modelData.id, parent.modelData.title)
        }
    }
}
