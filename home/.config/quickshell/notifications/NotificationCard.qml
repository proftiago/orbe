// Um balão de notificação. Clique esquerdo: ação padrão e apaga.
// Clique direito: só esconde o balão (fica na central). Com o mouse em cima
// (ou respondendo), o tempo para de correr. Ao acabar, o balão some mas fica
// na central. Várias do mesmo app viram um balão só, com a contagem e
// cartões "atrás" (como no iOS); ações e "Responder" aparecem embaixo.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Notifications
import "../services"
import "../bar"

Item {
    id: card
    property var notif
    property bool hidden: false

    // Quantos balões do mesmo app estão empilhados neste (ele é o mais novo)
    readonly property int stack: hidden ? 0 : Notifs.visiblePopupsOf(notif).length
    readonly property bool critical: notif?.urgency === NotificationUrgency.Critical
    readonly property bool low: notif?.urgency === NotificationUrgency.Low
    readonly property color textColor: low ? ShellState.textDim : ShellState.fg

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
    height: hidden ? 0 : box.height + 12 + (stack > 1 ? 8 : 0)   // 12 = espaço até o próximo
    visible: !hidden

    // Tempo de vida: o pedido pelo app (em ms), senão 5s; críticas ficam até clicar
    Timer {
        running: !card.critical && !mouse.containsMouse && !card.hidden && !extras.replying
        interval: (card.notif?.expireTimeout ?? 0) > 0 ? card.notif.expireTimeout : 5000
        onTriggered: Notifs.hideGroupPopups(card.notif)
    }

    // Cartões do mesmo app "espiando" atrás deste
    Repeater {
        model: Math.min(2, Math.max(0, card.stack - 1))
        Rectangle {
            required property int index
            anchors.horizontalCenter: box.horizontalCenter
            y: box.y + box.height - 12 + (index + 1) * 5
            width: box.width - (index + 1) * 16
            height: 16
            radius: ShellState.rSm
            color: Qt.lighter(ShellState.panel, 1.6 + index * 0.4)
            opacity: 0.9 - index * 0.3
            z: -1 - index
        }
    }

    Rectangle {
        id: box
        width: parent.width
        height: content.implicitHeight + 28 + (extras.visible ? extras.implicitHeight + 10 : 0)
        radius: ShellState.rLg
        color: ShellState.panel
        GlassRim { anchors.fill: parent; radius: parent.radius; strength: 0.8; z: 10 }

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

                Row {
                    width: parent.width
                    spacing: 6
                    // Urgente: um orbe vermelho antes do título
                    OrbDot {
                        visible: card.critical
                        width: 8; height: 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: ShellState.red
                    }
                    Text {
                        width: parent.width - (stackBadge.visible ? stackBadge.width + 6 : 0) - (card.critical ? 14 : 0)
                        text: card.notif?.summary ?? ""
                        color: card.textColor
                        font.family: ShellState.uiFont
                        font.pointSize: 11
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    // "+2": mais notificações do mesmo app
                    Rectangle {
                        id: stackBadge
                        visible: card.stack > 1
                        anchors.verticalCenter: parent.verticalCenter
                        width: badgeText.implicitWidth + 12; height: 18; radius: 9
                        color: ShellState.accent
                        Text {
                            id: badgeText
                            anchors.centerIn: parent
                            text: "+" + (card.stack - 1)
                            color: ShellState.onAccent
                            font.family: ShellState.uiFont; font.pixelSize: 10; font.bold: true
                        }
                    }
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
            z: -1   // os botões de ação e o campo ficam por cima
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => {
                if (m.button === Qt.LeftButton) {
                    const def = card.notif?.actions?.find(a => a.identifier === "default")
                    if (def) def.invoke()
                    card.notif?.dismiss()
                } else {
                    Notifs.hideGroupPopups(card.notif)
                }
            }
        }

        // Ações do app e "Responder"
        NotifExtras {
            id: extras
            notif: card.notif
            x: 14
            width: parent.width - 28
            anchors.top: content.bottom
            anchors.topMargin: 10
            onReplyingChanged: Notifs.replying = replying
            onActed: card.notif?.dismiss()
        }
    }
}
