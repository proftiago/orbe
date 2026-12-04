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

        // Fundo: uma foto da tela tirada ao abrir, com um desfoque leve (o do
        // Hyprland é forte demais para reconhecer as janelas atrás)
        readonly property bool ready: root.shown && (shotLoader.item?.hasContent ?? false)
        Loader {
            id: shotLoader
            anchors.fill: parent
            active: root.shown
            sourceComponent: ScreencopyView {
                captureSource: win.screen
                live: false
                paintCursor: false
                visible: false
            }
        }
        MultiEffect {
            anchors.fill: parent
            source: shotLoader.item
            visible: !!shotLoader.item
            blurEnabled: true
            blur: 1.0
            blurMax: 40
            saturation: 0.35          // cores vivas, como o vidro do macOS
            brightness: 0.02
            autoPaddingEnabled: false
            opacity: win.ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }
        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(ShellState.bg, 0.24)
            opacity: win.ready ? 1 : 0
            Behavior on opacity { NumberAnimation { id: fade; duration: 200; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent; onClicked: root.close() }
        }

        Item {
            id: stage
            anchors.fill: parent
            opacity: win.ready ? 1 : 0
            scale: win.ready ? 1 : 1.04
            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

            // Pílula de vidro da busca
            readonly property rect sr: {
                const it = pad.searchItem
                if (!it) return Qt.rect(0, 0, 0, 0)
                pad.gridMode; pad.width; pad.y; it.x; it.y; it.width; it.height
                return it.mapToItem(stage, 0, 0, it.width, it.height)
            }
            GlassPane {
                backdrop: shotLoader.item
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
                padHeight: win.height - 150
                anchors.horizontalCenter: parent.horizontalCenter
                y: 56
                onCloseRequested: root.close()
                onWebAppRequested: url => { root.close(); Bars.focused()?.openWebApp(url) }
                onPanelRequested: name => { root.close(); const b = Bars.focused(); if (b) b[name] = true }
            }
        }
    }
}
