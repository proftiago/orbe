// Balões de notificação: cartões pretos (sem sombra) no canto superior direito
// do monitor em foco, o mais novo em cima. O servidor e o histórico ficam em
// services/Notifs.qml; aqui só aparecem os que ainda não foram escondidos.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../services"

Scope {
    id: root

    readonly property int shadowPad: 24   // margem do canto da tela

    readonly property var focusedScreen:
        Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

    PanelWindow {
        screen: root.focusedScreen
        // Sempre existe (alternar visible impedia a janela de aparecer). Sem
        // balões ela é transparente e a máscara deixa passar os cliques.
        visible: true

        anchors { top: true; right: true }
        exclusionMode: ExclusionMode.Normal   // fica abaixo da barra
        WlrLayershell.namespace: "notifications"
        WlrLayershell.layer: WlrLayer.Overlay
        // Respondendo uma notificação: o balão recebe o teclado
        WlrLayershell.keyboardFocus: Notifs.replying ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        color: "transparent"

        implicitWidth: 280 + root.shadowPad * 2
        implicitHeight: Math.max(1, list.contentHeight + root.shadowPad * 2)

        // Só os cartões recebem cliques; a margem da sombra é transparente ao mouse
        mask: Region { item: list }

        ListView {
            id: list
            x: root.shadowPad
            y: root.shadowPad
            width: 280
            height: contentHeight
            interactive: false
            spacing: 0   // o espaço fica dentro de cada cartão (escondidos têm altura 0)
            verticalLayoutDirection: ListView.BottomToTop   // mais nova em cima
            model: Notifs.list

            delegate: NotificationCard {
                required property var modelData
                notif: modelData
                // Só o mais novo de cada app aparece; os outros ficam atrás dele
                hidden: Notifs.hidden[modelData.id] === true || Notifs.behindNewer(modelData)
            }

            // Mola do shell: o balão chega deslizando de lado com um balanço
            add: Transition {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 180 }
                SpringAnimation { property: "x"; from: 48; to: 0; spring: ShellState.springOpen; damping: ShellState.dampOpen; epsilon: 0.25 }
            }
            displaced: Transition {
                SpringAnimation { property: "y"; spring: ShellState.springOpen; damping: ShellState.dampOpen; epsilon: 0.25 }
            }
        }
    }
}
