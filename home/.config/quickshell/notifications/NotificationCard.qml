// Um balão de notificação. Clique esquerdo: ação padrão e apaga.
// Clique direito: só esconde o balão (fica na central). Com o mouse em cima,
// o tempo para de correr. Ao acabar o tempo, o balão some mas fica na central.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Notifications
import "../services"

Item {
    id: card
    property var notif
    property bool hidden: false

    readonly property bool critical: notif?.urgency === NotificationUrgency.Critical
    readonly property bool low: notif?.urgency === NotificationUrgency.Low
    readonly property color textColor: low ? "#a0a0a0" : "#ffffff"

    // Imagem ou ícone da notificação. Nomes de ícone viram "image://icon/<nome>";
    // eles passam pelo tema com um ícone genérico de reserva, para nunca
    // aparecer o xadrez magenta de ícone ausente.
    readonly property string iconSource: {
        let src = notif?.image || notif?.appIcon || ""
        if (src.startsWith("image://icon/")) src = src.slice("image://icon/".length)
        if (src === "") return ""
        if (src.startsWith("/")) return "file://" + src
        if (src.includes("://")) return src
        return Quickshell.iconPath(src, "dialog-information")
    }

    width: 280
    height: hidden ? 0 : box.height + 12   // 12 = espaço até o próximo
    visible: !hidden

    // Tempo de vida: o pedido pelo app (em ms), senão 5s; críticas ficam até clicar
    Timer {
        running: !card.critical && !mouse.containsMouse && !card.hidden
        interval: (card.notif?.expireTimeout ?? 0) > 0 ? card.notif.expireTimeout : 5000
        onTriggered: Notifs.hidePopup(card.notif)
    }

    Rectangle {
        id: box
        width: parent.width
        height: content.implicitHeight + 28
        radius: 16
        color: ShellState.panel

        // Mesma sombra de flutuação das janelas e do OSD
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#80000000"
            shadowBlur: 1.0
            blurMax: 24
            shadowVerticalOffset: 8
        }

        Row {
            id: content
            x: 14
            y: 14
            width: parent.width - 28
            spacing: 12

            Image {
                id: icon
                visible: card.iconSource !== "" && status === Image.Ready
                source: card.iconSource
                width: visible ? 48 : 0
                height: 48
                sourceSize: Qt.size(48, 48)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }

            Column {
                width: parent.width - (icon.visible ? icon.width + parent.spacing : 0)
                spacing: 2

                Text {
                    width: parent.width
                    text: card.notif?.summary ?? ""
                    color: card.textColor
                    font.family: ShellState.uiFont
                    font.pointSize: 11
                    font.bold: true
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    text: card.notif?.body ?? ""
                    textFormat: Text.StyledText
                    color: card.textColor
                    font.family: ShellState.uiFont
                    font.pointSize: 11
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                }
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => {
                if (m.button === Qt.LeftButton) {
                    const def = card.notif?.actions?.find(a => a.identifier === "default")
                    if (def) def.invoke()
                    card.notif?.dismiss()
                } else {
                    Notifs.hidePopup(card.notif)
                }
            }
        }
    }
}
