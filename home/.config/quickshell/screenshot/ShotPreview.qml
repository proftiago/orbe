// Miniatura da captura de tela no canto (estilo macOS). O screenshot.sh
// chama `qs ipc call shot preview <arquivo>`. Some sozinha em alguns segundos
// (parada enquanto o mouse está em cima). Clique abre; arraste leva o
// arquivo para outro app; botões para editar (ShotEditor), copiar o texto
// da imagem (OCR), copiar, apagar e fechar.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import "../services"
import "../kit"

Scope {
    id: root
    property string path: ""
    property bool shown: false

    IpcHandler {
        target: "shot"
        function preview(file: string): void {
            root.path = file
            root.shown = true
            hide.restart()
            Island.show("shot", { path: file }, 2200)
            Island.play("screen-capture")
        }
    }
    Timer { id: hide; interval: 6000; onTriggered: if (!hover.hovered) root.shown = false }

    function close() { root.shown = false }

    readonly property var focusedScreen:
        Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

    PanelWindow {
        id: win
        screen: root.focusedScreen
        visible: root.shown || card.x < win.width
        anchors { bottom: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "screenshot-preview"
        WlrLayershell.layer: WlrLayer.Overlay
        color: "transparent"

        readonly property int pad: 28   // espaço para a sombra
        implicitWidth: card.width + pad * 2
        implicitHeight: card.height + pad * 2
        mask: Region { item: card }

        Rectangle {
            id: card
            readonly property real ratio: img.implicitHeight > 0 ? img.implicitWidth / img.implicitHeight : 16 / 9
            width: 248
            height: Math.min(200, Math.max(90, (width - 8) / ratio + 8))
            y: win.pad
            // Entra deslizando da direita
            x: root.shown ? win.pad : win.width + 10
            Behavior on x { NumberAnimation { duration: 380; easing.type: root.shown ? Easing.OutBack : Easing.InCubic; easing.overshoot: 0.8 } }
            radius: ShellState.rLg
            color: ShellState.panel

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#80000000"
                shadowBlur: 1.0
                blurMax: 24
                shadowVerticalOffset: 8
            }

            HoverHandler {
                id: hover
                onHoveredChanged: if (!hovered) hide.restart()
            }

            // Imagem com a mesma borda preta do player
            ClippingRectangle {
                id: frame
                anchors.fill: parent
                anchors.margins: 4
                radius: ShellState.rMd
                color: ShellState.s2
                Image {
                    id: img
                    anchors.fill: parent
                    source: root.path ? "file://" + root.path : ""
                    sourceSize.width: 496
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                }
                // Escurece um pouco com o mouse em cima, para os botões aparecerem
                Rectangle {
                    anchors.fill: parent
                    color: ShellState.bg
                    opacity: hover.hovered ? 0.35 : 0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }
            }

            // Clique abre; arrastar leva o arquivo (text/uri-list) para outro app
            Item {
                id: dragItem
                anchors.fill: parent
                Drag.dragType: Drag.Automatic
                Drag.supportedActions: Qt.CopyAction
                Drag.mimeData: ({ "text/uri-list": "file://" + root.path })
                Drag.imageSource: root.path ? "file://" + root.path : ""
                DragHandler {
                    id: drag
                    target: null
                    onActiveChanged: {
                        if (active) dragItem.Drag.active = true
                        else { dragItem.Drag.active = false; root.close() }
                    }
                }
                TapHandler {
                    cursorShape: Qt.PointingHandCursor
                    onTapped: { ShellState.launch(["qs", "ipc", "call", "viewer", "open", root.path]); root.close() }   // abre no Orbe Visualizador
                }
            }

            // Botões (aparecem com o mouse em cima)
            Row {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 6
                opacity: hover.hovered ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
                ShotButton { glyph: "󰏫"; tip: I18n.t("Editar"); onClicked: { Quickshell.execDetached(["qs", "ipc", "call", "shotedit", "open", root.path]); root.close() } }
                ShotButton { glyph: "󰊄"; tip: I18n.t("Copiar texto"); onClicked: { Quickshell.execDetached([Paths.lib + "/orbe-ocr", root.path]); root.close() } }
                ShotButton { glyph: "󰆏"; tip: I18n.t("Copiar"); onClicked: { Quickshell.execDetached(["sh", "-c", 'wl-copy < "$1"', "sh", root.path]); root.close() } }
                ShotButton { glyph: "󰩹"; tip: I18n.t("Apagar"); onClicked: { ShellState.launch(["gio", "trash", root.path]); root.close() } }
                ShotButton { glyph: "󰅖"; tip: I18n.t("Fechar"); onClicked: root.close() }
            }
        }
    }

    component ShotButton: Rectangle {
        id: b
        property string glyph
        property string tip
        signal clicked()
        width: 30; height: 30; radius: 15
        color: a.containsMouse ? "#ffffff" : "#d9000000"
        Behavior on color { ColorAnimation { duration: Kit.durFast } }
        Text {
            anchors.centerIn: parent
            text: b.glyph
            color: a.containsMouse ? "#000000" : ShellState.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 15
        }
        MouseArea {
            id: a
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: b.clicked()
        }
    }
}
