// Uma música nas listas do YouTube Music (music/YtPanel): capa, nome, artista,
// duração e ações (tocar em seguida, pôr na fila, baixar / tirar)
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../services"

Rectangle {
    id: row
    property var track
    property bool playing: false          // é a que está tocando
    property bool queueMode: false        // na fila: botão de tirar no lugar dos outros
    signal activated()
    signal removed()

    readonly property bool done: YtMusic.isDownloaded(track?.id ?? "") || !!track?.file
    readonly property var pct: YtMusic.downloading[track?.id ?? ""]

    implicitHeight: 56
    radius: ShellState.rMd
    color: playing ? Qt.rgba(1, 1, 1, 0.14) : rowA.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent"

    MouseArea {
        id: rowA
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.activated()
    }
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8; anchors.rightMargin: 6
        spacing: 10
        ClippingRectangle {
            implicitWidth: 42; implicitHeight: 42
            radius: 8
            color: Qt.rgba(1, 1, 1, 0.08)
            Image { anchors.fill: parent; source: row.track?.thumb ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize: Qt.size(84, 84) }
            Rectangle {
                anchors.fill: parent
                visible: row.playing
                color: "#80000000"
                Text { anchors.centerIn: parent; text: YtMusic.paused ? "󰏤" : "󰝚"; color: "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Text { Layout.fillWidth: true; elide: Text.ElideRight; text: row.track?.title ?? ""; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: row.playing }
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight
                text: [row.track?.artist, row.track?.album].filter(x => x).join(" · ")
                color: Qt.rgba(1, 1, 1, 0.6); font.family: ShellState.uiFont; font.pixelSize: 11
            }
        }
        Text {
            visible: (row.track?.dur ?? 0) > 0 && !rowA.containsMouse
            text: YtMusic.fmt(row.track?.dur)
            color: Qt.rgba(1, 1, 1, 0.5); font.family: ShellState.uiFont; font.pixelSize: 11
        }
        // Ações (aparecem com o mouse em cima; o "baixada" fica sempre)
        Row {
            spacing: 0
            Repeater {
                model: row.queueMode
                    ? [{ id: "remove", glyph: "󰅖", tip: I18n.t("Tirar da fila") }]
                    : [{ id: "next", glyph: "󰐑", tip: I18n.t("Tocar em seguida") },
                       { id: "queue", glyph: "󰐕", tip: I18n.t("Pôr na fila") },
                       { id: "dl", glyph: "󰇚", tip: I18n.t("Baixar") }]
                Rectangle {
                    required property var modelData
                    readonly property bool isDl: modelData.id === "dl"
                    visible: rowA.containsMouse || btnA.containsMouse || (isDl && (row.done || row.pct !== undefined))
                    width: 30; height: 30; radius: 15
                    color: btnA.containsMouse ? Qt.rgba(1, 1, 1, 0.15) : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: parent.isDl && row.done ? "󰄬" : parent.isDl && row.pct !== undefined ? row.pct + "%" : parent.modelData.glyph
                        color: parent.isDl && row.done ? ShellState.green : "#ffffff"
                        font.family: parent.isDl && row.pct !== undefined && !row.done ? ShellState.uiFont : "JetBrainsMono Nerd Font"
                        font.pixelSize: parent.isDl && row.pct !== undefined && !row.done ? 10 : 15
                    }
                    MouseArea {
                        id: btnA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const id = parent.modelData.id
                            if (id === "remove") row.removed()
                            else if (id === "next") YtMusic.playNext(row.track)
                            else if (id === "queue") YtMusic.enqueue(row.track)
                            else if (id === "dl" && !row.done) YtMusic.download(row.track)
                        }
                    }
                }
            }
        }
    }
}
