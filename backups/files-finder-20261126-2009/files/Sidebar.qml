// Barra lateral do app Arquivos: Início, pastas do usuário, favoritos
// (fixados no menu de clique direito), Lixeira e Dispositivos (pendrives e
// discos: clique monta e abre; o botão ejeta).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"
import "../kit"

// Visual do macOS Tahoe: painel flutuante, itens de 30 px, seleção em
// cápsula cinza translúcida, títulos de grupo pequenos (Favoritos, Locais…).
Rectangle {
    id: bar
    property var fm
    radius: ShellState.rLg
    color: Qt.alpha(ShellState.fg, ShellState.light ? 0.035 : 0.045)
    border.width: 1
    border.color: Qt.alpha(ShellState.fg, 0.07)
    // Versão A (2026-11-21): item selecionado em cápsula na cor de destaque
    readonly property color selColor: ShellState.accent
    readonly property color hoverColor: Qt.alpha(ShellState.fg, 0.05)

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
        height: 32; radius: 9
        color: sel ? bar.selColor : plArea.containsMouse ? bar.hoverColor : "transparent"
        Behavior on color { ColorAnimation { duration: Kit.durFast } }
        Image {
            id: plIcon
            x: 8; anchors.verticalCenter: parent.verticalCenter
            width: 18; height: 18
            source: ShellState.icon(pl.icon, "folder")
            sourceSize: Qt.size(40, 40)
        }
        Text {
            anchors.left: plIcon.right; anchors.leftMargin: 9
            anchors.right: parent.right; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: pl.label
            color: pl.sel ? ShellState.onAccent : ShellState.fg
            font.family: bar.fm.font; font.pixelSize: 13; font.weight: pl.sel ? Font.DemiBold : Font.Normal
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
            onEntered: pl.color = Qt.alpha(ShellState.accent, 0.3)
            onExited: pl.color = Qt.binding(() => pl.sel ? bar.selColor : plArea.containsMouse ? bar.hoverColor : "transparent")
            onDropped: d => {
                pl.color = Qt.binding(() => pl.sel ? bar.selColor : plArea.containsMouse ? bar.hoverColor : "transparent")
                if (!pl.target.startsWith("/")) { if (pl.target.startsWith("trash")) bar.fm.trashSel(); return }
                bar.fm.request((d.modifiers & Qt.ControlModifier) ? "copy" : "move", { sources: bar.fm.selectedList.map(e => e.path), dest: pl.target })
            }
        }
    }

    component Header: Text {
        leftPadding: 8; topPadding: 14; bottomPadding: 4
        color: ShellState.textFaint
        font.family: bar.fm.font; font.pixelSize: 12; font.weight: Font.DemiBold
    }

    // Cabeçalho com o ícone do app
    Row {
        id: appHead
        x: 16; y: 14
        spacing: 10
        Image { width: 30; height: 30; source: ShellState.icon("orbe-files", "system-file-manager"); sourceSize: Qt.size(60, 60) }
        Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Arquivos"); color: ShellState.fg; font.family: bar.fm.font; font.pixelSize: 15; font.bold: true }
    }
    // Uso do disco (pasta pessoal), embaixo
    property real diskFree: 0
    property real diskSize: 0
    Process {
        id: dfProc
        command: ["df", "-B1", "--output=avail,size", Quickshell.env("HOME")]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n").pop().trim().split(/\s+/)
                bar.diskFree = Number(l[0]) || 0; bar.diskSize = Number(l[1]) || 0
            }
        }
    }
    Timer { interval: 60000; repeat: true; running: bar.visible; onTriggered: dfProc.running = true }
    Column {
        id: diskBox
        visible: bar.diskSize > 0
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.margins: 16
        spacing: 6
        Text { text: I18n.t("Disco") + " · " + Math.round(bar.diskFree / 1e9) + " GB " + I18n.t("livres"); color: ShellState.textFaint; font.family: bar.fm.font; font.pixelSize: 12 }
        Rectangle {
            width: parent.width; height: 5; radius: 3
            color: Qt.alpha(ShellState.fg, 0.10)
            Rectangle { width: parent.width * (bar.diskSize > 0 ? 1 - bar.diskFree / bar.diskSize : 0); height: 5; radius: 3; color: ShellState.accent }
        }
    }

    Flickable {
        anchors.left: parent.left; anchors.right: parent.right
        anchors.top: appHead.bottom; anchors.bottom: diskBox.visible ? diskBox.top : parent.bottom
        anchors.margins: 10
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: col
            width: parent.width
            spacing: 1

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

            Header { visible: bar.favItems.length > 0; text: I18n.t("Favoritos") }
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
            Header { text: I18n.t("Etiquetas") }
            Repeater {
                model: bar.fm.tagNames
                Rectangle {
                    id: tg
                    required property string modelData
                    readonly property string target: "tag:" + modelData
                    readonly property bool sel: bar.fm.path === target && !bar.fm.searching
                    width: col.width
                    height: 30; radius: 8
                    color: sel ? bar.selColor : tgArea.containsMouse ? bar.hoverColor : "transparent"
                    Rectangle {
                        x: 11; anchors.verticalCenter: parent.verticalCenter
                        width: 11; height: 11; radius: 5.5
                        color: tagPalette.palette[tg.modelData]
                    }
                    Text {
                        x: 35; anchors.verticalCenter: parent.verticalCenter
                        text: I18n.t(({ red: "Vermelho", orange: "Laranja", yellow: "Amarelo", green: "Verde",
                                        blue: "Azul", purple: "Roxo", gray: "Cinza" })[tg.modelData])
                        color: ShellState.fg
                        font.family: bar.fm.font; font.pixelSize: 13; font.weight: tg.sel ? Font.Medium : Font.Normal
                    }
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        visible: (bar.fm.tagCounts[tg.modelData] ?? 0) > 0
                        text: bar.fm.tagCounts[tg.modelData] ?? ""
                        color: ShellState.textFaint
                        font.family: bar.fm.font; font.pixelSize: 12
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

            Header { text: I18n.t("Locais") }
            Place { label: I18n.t("Lixeira"); icon: "user-trash"; target: "trash:///"; sel: bar.fm.listing.trash; onClicked: bar.fm.navigate(target) }
            Place { label: I18n.t("Computador"); icon: "drive-harddisk"; target: "/"; onClicked: bar.fm.navigate(target) }

            Header { visible: bar.fm.volumes.length > 0; text: I18n.t("Dispositivos") }
            Repeater {
                model: bar.fm.volumes
                Item {
                    id: vol
                    required property var modelData
                    width: col.width; height: 30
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
                        width: 24; height: 24; radius: 6
                        color: ejArea.containsMouse ? ShellState.s4 : "transparent"
                        Text { anchors.centerIn: parent; text: "󰇪"; color: ShellState.fg; font.family: bar.fm.iconFont; font.pixelSize: 15 }
                        MouseArea { id: ejArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.fm.ejectVolume(vol.modelData) }
                    }
                }
            }
        }
    }
}
