// Spotlight (Aparência › Launcher › Spotlight): como no macOS, a barra de busca
// flutua no meio da tela, sobre um vidro desfocado só atrás dela; os resultados
// abrem embaixo. A busca é a mesma do lançador da ilha (apps, contas, arquivos,
// ações…). Clique fora ou Esc fecha. A ilha pede pelo LaunchpadState.spotOpen.
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../services"

Scope {
    id: root
    readonly property bool shown: LaunchpadState.spotOpen
    function close() { LaunchpadState.spotOpen = false }

    PanelWindow {
        id: win
        visible: root.shown || fade.running
        screen: LaunchpadState.screen ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "orbe-spotlight"
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"

        // foto da tela (sem mostrar) para o vidro atrás do cartão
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
        // clique fora fecha
        MouseArea { anchors.fill: parent; onClicked: root.close() }

        Item {
            id: stage
            anchors.fill: parent
            opacity: win.ready ? 1 : 0
            scale: win.ready ? 1 : 0.97
            Behavior on opacity { NumberAnimation { id: fade; duration: 160; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

            // vidro do macOS atrás do cartão inteiro
            GlassPane {
                backdrop: shotLoader.item
                x: card.x; y: card.y
                width: card.width; height: card.height
                radius: 26
                frost: 0.10
                dim: 0.35
            }
            Item {
                id: card
                width: spot.width + 24
                height: spot.height + 24
                x: (parent.width - width) / 2
                y: Math.round(parent.height * 0.2)
                MouseArea { anchors.fill: parent }   // não fecha ao clicar dentro
                Launcher {
                    id: spot
                    x: 12; y: 12
                    look: "spotlight"
                    active: root.shown
                    onCloseRequested: root.close()
                    onWebAppRequested: url => { root.close(); Bars.focused()?.openWebApp(url) }
                    onPanelRequested: name => { root.close(); const b = Bars.focused(); if (b) b[name] = true }
                }
            }
        }
    }
}
