// Gaveta do YouTube Music no Orbe Música (services/YtMusic): Buscar (músicas,
// álbuns e playlists; colar um link de playlist também funciona), Fila e
// Baixadas (para ouvir offline). Álbum/playlist abre por cima, com "Tocar tudo"
// e "Baixar tudo".
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../services"

Rectangle {
    id: panel
    signal closeRequested()
    property string tab: "search"         // search | queue | downloads
    function focusSearch() { tab = "search"; YtMusic.detail = null; searchIn.forceActiveFocus() }

    color: Qt.rgba(0, 0, 0, 0.55)
    radius: ShellState.rXl
    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        // ---- Cabeçalho ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: "󰗃"; color: "#ff4e45"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 22 }
            Text { Layout.fillWidth: true; text: "YouTube Music"; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 17; font.bold: true }
            Text {
                text: "󰅖"; color: closeA.containsMouse ? "#ffffff" : Qt.rgba(1, 1, 1, 0.6)
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18
                MouseArea { id: closeA; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: panel.closeRequested() }
            }
        }

        // ---- Abas ----
        Row {
            spacing: 6
            Repeater {
                model: [["search", I18n.t("Buscar")], ["queue", I18n.t("Fila") + (YtMusic.queue.length ? " · " + YtMusic.queue.length : "")],
                        ["downloads", I18n.t("Baixadas") + (YtMusic.downloads.length ? " · " + YtMusic.downloads.length : "")]]
                Rectangle {
                    required property var modelData
                    readonly property bool sel: panel.tab === modelData[0]
                    width: tabT.implicitWidth + 24; height: 30; radius: 15
                    color: sel ? "#ffffff" : tabA.containsMouse ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(1, 1, 1, 0.08)
                    Text { id: tabT; anchors.centerIn: parent; text: parent.modelData[1]; color: parent.sel ? "#000000" : "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: parent.sel }
                    MouseArea { id: tabA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { panel.tab = parent.modelData[0]; if (panel.tab === "downloads") YtMusic.refreshDownloads() } }
                }
            }
        }

        // ================= Buscar =================
        Rectangle {
            visible: panel.tab === "search" && !YtMusic.detail
            Layout.fillWidth: true
            implicitHeight: 40; radius: 20
            color: Qt.rgba(1, 1, 1, 0.1)
            border.width: searchIn.activeFocus ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.4)
            Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: YtMusic.searching ? "󰔟" : "󰍉"; color: Qt.rgba(1, 1, 1, 0.6); font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
            TextInput {
                id: searchIn
                anchors.fill: parent; anchors.leftMargin: 38; anchors.rightMargin: 14
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13
                onAccepted: YtMusic.search(text)
                Keys.onEscapePressed: panel.closeRequested()
                Text { anchors.verticalCenter: parent.verticalCenter; visible: !searchIn.text; text: I18n.t("Música, artista, álbum ou link de playlist"); color: Qt.rgba(1, 1, 1, 0.45); font: searchIn.font }
            }
        }
        Text {
            visible: panel.tab === "search" && YtMusic.error !== ""
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: YtMusic.error
            color: ShellState.red; font.family: ShellState.uiFont; font.pixelSize: 12
        }
        Flickable {
            visible: panel.tab === "search" && !YtMusic.detail
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: results.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            ColumnLayout {
                id: results
                width: parent.width
                spacing: 4
                Text {
                    visible: !YtMusic.query && !YtMusic.searching
                    Layout.fillWidth: true; Layout.topMargin: 20
                    horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                    text: I18n.t("Busque uma música para tocar aqui mesmo, sem abrir o navegador. Ao tocar uma música, o rádio dela vem em seguida.")
                    color: Qt.rgba(1, 1, 1, 0.55); font.family: ShellState.uiFont; font.pixelSize: 12
                }
                YtSection { visible: YtMusic.results.songs.length > 0; text: I18n.t("Músicas") }
                Repeater {
                    model: YtMusic.results.songs
                    YtRow {
                        required property var modelData
                        Layout.fillWidth: true
                        track: modelData
                        playing: YtMusic.current?.id === modelData.id
                        onActivated: YtMusic.play(modelData)
                    }
                }
                YtSection { visible: YtMusic.results.albums.length > 0; text: I18n.t("Álbuns") }
                YtCards { items: YtMusic.results.albums; kind: "album" }
                YtSection { visible: YtMusic.results.playlists.length > 0; text: I18n.t("Playlists") }
                YtCards { items: YtMusic.results.playlists; kind: "playlist" }
            }
        }

        // ---- Álbum / playlist aberto ----
        ColumnLayout {
            visible: panel.tab === "search" && !!YtMusic.detail
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    text: "󰁍"; color: "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18
                    MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: YtMusic.detail = null }
                }
                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: YtMusic.detail?.title ?? ""; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
            }
            Row {
                spacing: 6
                visible: (YtMusic.detail?.tracks?.length ?? 0) > 0
                YtPill { label: "󰐊  " + I18n.t("Tocar tudo"); primary: true; onActivated: YtMusic.playFrom(YtMusic.detail.tracks, 0) }
                YtPill { label: "󰒝  " + I18n.t("Aleatório"); onActivated: YtMusic.playFrom(YtMusic.detail.tracks.slice().sort(() => Math.random() - 0.5), 0) }
                YtPill { label: "󰇚  " + I18n.t("Baixar tudo"); onActivated: YtMusic.downloadAll(YtMusic.detail.tracks) }
            }
            Text {
                visible: YtMusic.loadingDetail
                text: I18n.t("Carregando…"); color: Qt.rgba(1, 1, 1, 0.6); font.family: ShellState.uiFont; font.pixelSize: 12
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: YtMusic.detail?.tracks ?? []
                boundsBehavior: Flickable.StopAtBounds
                delegate: YtRow {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    track: modelData
                    playing: YtMusic.current?.id === modelData.id
                    onActivated: YtMusic.playFrom(YtMusic.detail.tracks, index)
                }
            }
        }

        // ================= Fila =================
        ColumnLayout {
            visible: panel.tab === "queue"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                visible: YtMusic.queue.length > 0
                Text {
                    Layout.fillWidth: true
                    text: YtMusic.active ? I18n.t("Tocando agora e a seguir") : I18n.t("Fila salva · toque numa música para continuar")
                    color: Qt.rgba(1, 1, 1, 0.6); font.family: ShellState.uiFont; font.pixelSize: 12
                }
                YtPill { label: I18n.t("Limpar"); onActivated: YtMusic.clearQueue() }
            }
            Text {
                visible: YtMusic.queue.length === 0
                Layout.fillWidth: true; Layout.topMargin: 20
                horizontalAlignment: Text.AlignHCenter
                text: I18n.t("A fila está vazia")
                color: Qt.rgba(1, 1, 1, 0.55); font.family: ShellState.uiFont; font.pixelSize: 12
            }
            ListView {
                id: queueList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: YtMusic.queue
                currentIndex: YtMusic.pos
                highlightFollowsCurrentItem: false
                boundsBehavior: Flickable.StopAtBounds
                onVisibleChanged: if (visible && YtMusic.pos > 0) positionViewAtIndex(YtMusic.pos, ListView.Center)
                delegate: YtRow {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    track: modelData
                    queueMode: true
                    playing: index === YtMusic.pos
                    opacity: index < YtMusic.pos ? 0.5 : 1
                    onActivated: YtMusic.jump(index)
                    onRemoved: YtMusic.removeAt(index)
                }
            }
        }

        // ================= Baixadas =================
        ColumnLayout {
            visible: panel.tab === "downloads"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                visible: YtMusic.downloads.length > 0
                Text { Layout.fillWidth: true; text: I18n.t("Tocam sem internet · ~/Música/YouTube Music"); color: Qt.rgba(1, 1, 1, 0.6); font.family: ShellState.uiFont; font.pixelSize: 12; elide: Text.ElideRight }
                YtPill { label: "󰐊  " + I18n.t("Tocar tudo"); onActivated: YtMusic.playFrom(YtMusic.downloads, 0) }
            }
            Text {
                visible: YtMusic.downloads.length === 0
                Layout.fillWidth: true; Layout.topMargin: 20
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                text: I18n.t("Nada baixado ainda. Use o 󰇚 numa música (ou \"Baixar tudo\" num álbum) para ouvir sem internet.")
                color: Qt.rgba(1, 1, 1, 0.55); font.family: ShellState.uiFont; font.pixelSize: 12
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: YtMusic.downloads
                boundsBehavior: Flickable.StopAtBounds
                delegate: YtRow {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    track: modelData
                    queueMode: true
                    playing: YtMusic.current?.id === modelData.id
                    onActivated: YtMusic.playFrom(YtMusic.downloads, index)
                    onRemoved: YtMusic.removeDownload(modelData)
                }
            }
        }
    }
}
