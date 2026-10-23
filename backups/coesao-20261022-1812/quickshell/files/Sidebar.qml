// Barra lateral do app Arquivos: Início, pastas do usuário, favoritos
// (fixados no menu de clique direito), Lixeira e Dispositivos (pendrives e
// discos: clique monta e abre; o botão ejeta).
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

Rectangle {
    id: bar
    property var fm
    color: ShellState.bg

    readonly property var favItems: fm.favorites.map(p => ({ name: p.split("/").filter(x => x).pop() || "/", path: p, icon: "folder", fav: true }))

    component Place: Rectangle {
        id: pl
        property string label
        property string icon
        property string target
        property bool sel: bar.fm.path === target && !bar.fm.searching
        property bool fav: false
        signal clicked()
        signal rightClicked()
        width: parent ? parent.width : 0
        height: 40; radius: 20
        color: sel ? ShellState.accent : plArea.containsMouse ? ShellState.s1 : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }
        Image {
            id: plIcon
            x: 14; anchors.verticalCenter: parent.verticalCenter
            width: 20; height: 20
            source: ShellState.icon(pl.icon, "folder")
            sourceSize: Qt.size(40, 40)
        }
        Text {
            anchors.left: plIcon.right; anchors.leftMargin: 12
            anchors.right: parent.right; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: pl.label
            color: pl.sel ? ShellState.onAccent : ShellState.fg
            font.family: bar.fm.font; font.pixelSize: 13; font.bold: pl.sel
        }
        MouseArea {
            id: plArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: m => {
                if (m.button === Qt.RightButton) pl.rightClicked()
                else if (m.button === Qt.MiddleButton) bar.fm.newTab(pl.target)
                else pl.clicked()
            }
        }
        // Soltar arquivos arrastados aqui: move (Ctrl: copia)
        DropArea {
            anchors.fill: parent
            keys: ["files"]
            onEntered: pl.color = ShellState.s4
            onExited: pl.color = Qt.binding(() => pl.sel ? ShellState.accent : plArea.containsMouse ? ShellState.s1 : "transparent")
            onDropped: d => {
                pl.color = Qt.binding(() => pl.sel ? ShellState.accent : plArea.containsMouse ? ShellState.s1 : "transparent")
                if (!pl.target.startsWith("/")) { if (pl.target.startsWith("trash")) bar.fm.trashSel(); return }
                bar.fm.request((d.modifiers & Qt.ControlModifier) ? "copy" : "move", { sources: bar.fm.selectedList.map(e => e.path), dest: pl.target })
            }
        }
    }

    component Header: Text {
        leftPadding: 16; topPadding: 16; bottomPadding: 6
        color: ShellState.textFaint
        font.family: bar.fm.font; font.pixelSize: 11; font.bold: true
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: 12
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: col
            width: parent.width
            spacing: 2

            Text {
                leftPadding: 10; topPadding: 6; bottomPadding: 10
                text: I18n.t("Arquivos")
                color: ShellState.fg; font.family: bar.fm.font; font.pixelSize: 22; font.bold: true
            }

            Place { label: I18n.t("Início"); icon: "user-home"; target: bar.fm.home; onClicked: bar.fm.navigate(target) }
            Repeater {
                model: bar.fm.places.places
                Place {
                    required property var modelData
                    label: modelData.name; icon: modelData.icon; target: modelData.path
                    onClicked: bar.fm.navigate(target)
                }
            }
            // Pasta cofre: trancada abre a janela do rosto/senha
            Place {
                visible: Privacy.vaultExists
                label: I18n.t("Cofre")
                icon: Privacy.vaultOpen ? "folder-unlocked" : "folder-locked"
                target: Privacy.vaultPath
                onClicked: Privacy.vaultOpen ? bar.fm.navigate(target) : Privacy.openVault()
            }

            Header { visible: bar.favItems.length > 0; text: I18n.t("FAVORITOS") }
            Repeater {
                model: bar.favItems
                Place {
                    required property var modelData
                    label: modelData.name; icon: "folder"; target: modelData.path
                    onClicked: bar.fm.navigate(target)
                    onRightClicked: bar.fm.toggleFavorite(target)   // clique direito tira dos favoritos
                }
            }

            // Etiquetas coloridas: clique mostra todos os arquivos daquela cor
            Header { text: I18n.t("ETIQUETAS") }
            Repeater {
                model: bar.fm.tagNames
                Rectangle {
                    id: tg
                    required property string modelData
                    readonly property string target: "tag:" + modelData
                    readonly property bool sel: bar.fm.path === target && !bar.fm.searching
                    width: col.width
                    height: 34; radius: 17
                    color: sel ? ShellState.accent : tgArea.containsMouse ? ShellState.s1 : "transparent"
                    Rectangle {
                        x: 18; anchors.verticalCenter: parent.verticalCenter
                        width: 12; height: 12; radius: 6
                        color: tagPalette.palette[tg.modelData]
                    }
                    Text {
                        x: 46; anchors.verticalCenter: parent.verticalCenter
                        text: I18n.t(({ red: "Vermelho", orange: "Laranja", yellow: "Amarelo", green: "Verde",
                                        blue: "Azul", purple: "Roxo", gray: "Cinza" })[tg.modelData])
                        color: tg.sel ? ShellState.onAccent : ShellState.fg
                        font.family: bar.fm.font; font.pixelSize: 13; font.bold: tg.sel
                    }
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        visible: (bar.fm.tagCounts[tg.modelData] ?? 0) > 0
                        text: bar.fm.tagCounts[tg.modelData] ?? ""
                        color: tg.sel ? ShellState.onAccent : ShellState.textFaint
                        font.family: bar.fm.font; font.pixelSize: 11
                    }
                    MouseArea {
                        id: tgArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.fm.navigate(tg.target)
                    }
                }
            }
            TagDots { id: tagPalette; visible: false }

            Header { text: I18n.t("LOCAIS") }
            Place { label: I18n.t("Lixeira"); icon: "user-trash"; target: "trash:///"; sel: bar.fm.listing.trash; onClicked: bar.fm.navigate(target) }
            Place { label: I18n.t("Computador"); icon: "drive-harddisk"; target: "/"; onClicked: bar.fm.navigate(target) }

            Header { visible: bar.fm.volumes.length > 0; text: I18n.t("DISPOSITIVOS") }
            Repeater {
                model: bar.fm.volumes
                Item {
                    id: vol
                    required property var modelData
                    width: col.width; height: 40
                    Place {
                        anchors.fill: parent
                        label: vol.modelData.name
                        icon: vol.modelData.removable ? "drive-removable-media" : "drive-harddisk"
                        target: vol.modelData.path ?? "\u0000"
                        onClicked: bar.fm.openVolume(vol.modelData)
                    }
                    // Ejetar / desmontar
                    Rectangle {
                        visible: vol.modelData.mounted && vol.modelData.canEject
                        anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                        width: 28; height: 28; radius: 14
                        color: ejArea.containsMouse ? ShellState.s4 : "transparent"
                        Text { anchors.centerIn: parent; text: "󰇪"; color: ShellState.fg; font.family: bar.fm.iconFont; font.pixelSize: 15 }
                        MouseArea { id: ejArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.fm.ejectVolume(vol.modelData) }
                    }
                }
            }
        }
    }
}
