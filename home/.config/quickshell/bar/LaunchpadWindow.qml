// Launchpad (Aparência › Launcher › Launchpad): Super+Espaço abre os apps em
// tela cheia, sobre o fundo desfocado, como no macOS. Digitando, vira o
// Spotlight (a mesma busca do lançador da ilha: contas, arquivos, ações…).
// Clique fora ou Esc fecha. A ilha pede pelo LaunchpadState.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "../services"

Scope {
    id: root
    readonly property bool shown: LaunchpadState.open
    function close() { LaunchpadState.open = false }

    PanelWindow {
        id: win
        visible: root.shown || fade.running
        screen: LaunchpadState.screen ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "orbe-launchpad"
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"

        // O FUNDO (papel de parede desfocado + véu) é desenhado pela barra (Bar.qml,
        // lpStrips), que cobre a tela toda — aqui só os ícones. Assim é uma peça só:
        // o Hyprland não deixa esta janela passar por baixo da barra e da dock.
        readonly property bool ready: root.shown
        readonly property real offX: Math.max(0, (screen?.width ?? width) - width)
        readonly property real offY: Math.max(0, (screen?.height ?? height) - height)
        Image {        // só para o vidro da busca (não aparece)
            id: wall
            x: -win.offX; y: -win.offY
            width: win.width + win.offX; height: win.height + win.offY
            source: root.shown && ShellState.currentWallpaper ? "file://" + ShellState.currentWallpaper : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(384, 216)
            asynchronous: true
            visible: false
        }
        Rectangle {
            anchors.fill: parent
            color: "transparent"     // só recebe o clique fora (fecha)
            opacity: win.ready ? 1 : 0
            Behavior on opacity { NumberAnimation { id: fade; duration: 200; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent; onClicked: pad.padFolderOpen ? pad.closePadFolder() : root.close() }
        }

        Item {
            id: stage
            anchors.fill: parent
            opacity: win.ready ? 1 : 0
            scale: win.ready ? 1 : 1.12      // os ícones chegam de um zoom, como no Mac
            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: ShellState.reduceMotion ? 0 : 320; easing.type: Easing.OutCubic } }

            // Pílula de vidro da busca
            readonly property rect sr: {
                const it = pad.searchItem
                if (!it) return Qt.rect(0, 0, 0, 0)
                pad.gridMode; pad.width; pad.y; it.x; it.y; it.width; it.height
                return it.mapToItem(stage, 0, 0, it.width, it.height)
            }
            GlassPane {
                backdrop: wall.status === Image.Ready ? wall : null
                backdropOffset: Qt.point(win.offX, win.offY)
                x: stage.sr.x; y: stage.sr.y
                width: stage.sr.width; height: stage.sr.height
                radius: height / 2
                frost: 0.10
                visible: width > 0
            }

            Launcher {
                id: pad
                look: "launchpad"
                active: root.shown
                padWidth: Math.min(win.width - 160, 1320)
                padHeight: win.height - 90
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: -win.offX / 2     // centro da TELA (alinhado com a ilha), não da janela
                y: 34
                onCloseRequested: root.close()
                onWebAppRequested: url => { root.close(); Bars.focused()?.openWebApp(url) }
                onPanelRequested: name => { root.close(); const b = Bars.focused(); if (b) b[name] = true }
            }
        }
    }
}
