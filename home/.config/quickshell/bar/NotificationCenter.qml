// Central de notificações: histórico, da mais nova para a mais antiga.
// Com `embedded`, vira uma seção sem fundo próprio (usada no menu rápido).
// Clique numa notificação: abre o app (ação padrão) e apaga. "×" apaga uma;
// "Limpar tudo" apaga todas.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import "../services"
import "../kit"
import "../notifications"

Rectangle {
    id: root
    signal closeRequested()
    property bool active: false
    property bool embedded: false
    property real maxListHeight: embedded ? 300 : 420   // o menu rápido diminui em telas baixas
    readonly property int pad: embedded ? 0 : 16

    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"

    width: 340
    implicitHeight: col.implicitHeight + pad * 2
    radius: ShellState.panelRadius
    color: embedded ? "transparent" : ShellState.bg

    // Atualiza o "há X min" a cada 30s
    property real now: Date.now()
    // Tela compartilhada: a lista fica escondida até um toque em "Mostrar"
    property bool reveal: false
    readonly property bool masked: ScreenShare.active && !reveal
    Connections { target: ScreenShare; function onActiveChanged() { root.reveal = false } }
    Timer { interval: 30000; repeat: true; running: root.active; triggeredOnStart: true; onTriggered: root.now = Date.now() }
    function ago(id) {
        const t = Notifs.times[id]
        if (!t) return ""
        const m = Math.floor((root.now - t) / 60000)
        if (m < 1) return I18n.t("agora")
        if (m < 60) return m + " min"
        const h = Math.floor(m / 60)
        if (h < 24) return h + " h"
        return Math.floor(h / 24) + " d"
    }

    function iconFor(n) {
        let src = n?.image || n?.appIcon || ""
        if (src.startsWith("image://icon/")) src = src.slice("image://icon/".length)
        if (src === "") return ""
        if (src.startsWith("/")) return "file://" + src
        if (src.includes("://")) return src
        return Quickshell.iconPath(src, "dialog-information")
    }

    ColumnLayout {
        id: col
        x: root.pad; y: root.pad
        width: parent.width - root.pad * 2
        spacing: 10

        // Cabeçalho
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Text {
                Layout.fillWidth: true
                text: I18n.t("Notificações")
                color: ShellState.fg
                font.family: root.font; font.pixelSize: root.embedded ? 14 : 16; font.bold: true
            }
            Text {
                visible: ShellState.dnd
                text: I18n.t("󰂛 Não perturbe")
                color: ShellState.textDim
                font.family: root.font; font.pixelSize: 12
            }
            Rectangle {
                visible: Notifs.count > 0
                implicitWidth: clearText.implicitWidth + 24
                implicitHeight: 28
                radius: 14
                color: clearArea.containsMouse ? ShellState.s5 : ShellState.s4
                Behavior on color { ColorAnimation { duration: Kit.durFast } }
                Text {
                    id: clearText
                    anchors.centerIn: parent
                    text: I18n.t("Limpar tudo")
                    color: ShellState.fg
                    font.family: root.font; font.pixelSize: 12; font.bold: true
                }
                MouseArea { id: clearArea; anchors.fill: parent; hoverEnabled: true; onClicked: Notifs.clearAll() }
            }
        }

        // Vazio
        Column {
            Layout.fillWidth: true
            Layout.topMargin: root.embedded ? 2 : 14; Layout.bottomMargin: root.embedded ? 4 : 14
            visible: Notifs.count === 0
            spacing: 6
            Text {
                visible: !root.embedded
                anchors.horizontalCenter: parent.horizontalCenter
                text: "󰌵"
                color: ShellState.s5
                font.family: root.iconFont; font.pixelSize: 30
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: I18n.t("Nenhuma notificação")
                color: ShellState.textDim
                font.family: root.font; font.pixelSize: 12
            }
        }

        // Escondidas enquanto a tela é compartilhada
        Rectangle {
            Layout.fillWidth: true
            visible: Notifs.count > 0 && root.masked
            implicitHeight: 48; radius: ShellState.rLg
            color: ShellState.s2
            Text {
                x: 16; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - showPill.width - 40
                text: "󰍹  " + Notifs.count + " " + (Notifs.count === 1 ? I18n.t("notificação oculta") : I18n.t("notificações ocultas"))
                elide: Text.ElideRight
                color: ShellState.fg
                font.family: root.font; font.pixelSize: 12
            }
            Rectangle {
                id: showPill
                anchors.right: parent.right; anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: showText.implicitWidth + 22; height: 28; radius: 14
                color: showArea.containsMouse ? ShellState.s5 : ShellState.s4
                Text {
                    id: showText
                    anchors.centerIn: parent
                    text: I18n.t("Mostrar")
                    color: ShellState.fg
                    font.family: root.font; font.pixelSize: 12; font.bold: true
                }
                MouseArea { id: showArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.reveal = true }
            }
        }

        // Lista em pilhas por app (rola se passar da altura máxima)
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, root.maxListHeight)
            visible: Notifs.count > 0 && !root.masked
            clip: true
            spacing: 8
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            model: Notifs.groups

            delegate: Column {
                id: grp
                required property var modelData
                readonly property var items: modelData.items
                readonly property bool open: root.expanded[modelData.key] === true || items.length === 1
                width: list.width
                spacing: 6

                // Pilha aberta: nome do app, "Mostrar menos" e apagar o grupo
                Row {
                    visible: grp.items.length > 1 && grp.open
                    width: parent.width
                    height: 28
                    spacing: 6
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - lessBtn.width - clearGrp.width - 12
                        text: grp.modelData.app
                        elide: Text.ElideRight
                        color: ShellState.fg
                        font.family: root.font; font.pixelSize: 13; font.bold: true
                        leftPadding: 4
                    }
                    SmallPill { id: lessBtn; text: I18n.t("Mostrar menos"); onClicked: root.setExpanded(grp.modelData.key, false) }
                    SmallPill { id: clearGrp; text: "󰅖"; glyph: true; onClicked: Notifs.dismissGroup(grp.modelData.key) }
                }

                Repeater {
                    model: grp.open ? grp.items : [grp.items[0]]
                    NotifItem {
                        required property var modelData
                        n: modelData
                        width: grp.width
                        stack: grp.open ? 1 : grp.items.length
                        onExpand: root.setExpanded(grp.modelData.key, true)
                    }
                }
            }
        }
    }

    // Pilhas abertas (por app)
    property var expanded: ({})
    function setExpanded(key, on) { const e = Object.assign({}, expanded); e[key] = on; expanded = e }

    component SmallPill: Rectangle {
        id: sp
        property string text
        property bool glyph: false
        signal clicked()
        anchors.verticalCenter: parent?.verticalCenter
        width: spText.implicitWidth + (glyph ? 14 : 20); height: 26; radius: 13
        color: spArea.containsMouse ? ShellState.s5 : ShellState.s4
        Text {
            id: spText
            anchors.centerIn: parent
            text: sp.text
            color: ShellState.fg
            font.family: sp.glyph ? root.iconFont : root.font
            font.pixelSize: sp.glyph ? 13 : 11; font.bold: !sp.glyph
        }
        MouseArea { id: spArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sp.clicked() }
    }

    // Uma notificação (com pilha "atrás" quando o grupo está fechado)
    component NotifItem: Item {
        id: item
        property var n
        property int stack: 1
        signal expand()
        readonly property bool low: n.urgency === NotificationUrgency.Low
        readonly property string icon: root.iconFor(n)
        height: card.height + (stack > 1 ? 10 : 0)

        // Cartões do mesmo app espiando embaixo
        Repeater {
            model: Math.min(2, Math.max(0, item.stack - 1))
            Rectangle {
                required property int index
                anchors.horizontalCenter: card.horizontalCenter
                y: card.height - 12 + (index + 1) * 5
                width: card.width - (index + 1) * 18
                height: 16
                radius: ShellState.rSm
                color: index === 0 ? "#2a2a2c" : "#222224"
                z: -1 - index
            }
        }

        Rectangle {
            id: card
            width: parent.width
            height: body.implicitHeight + 18 + (extras.visible ? extras.implicitHeight + 8 : 0)
            radius: ShellState.rMd
            color: area.containsMouse ? ShellState.s3 : ShellState.s2
            Behavior on color { ColorAnimation { duration: Kit.durFast } }

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    // Pilha fechada: abre; senão, ação padrão e apaga
                    if (item.stack > 1) { item.expand(); return }
                    const def = item.n.actions?.find(a => a.identifier === "default")
                    if (def) { def.invoke(); root.closeRequested() }
                    item.n.dismiss()
                }
            }

            Image {
                id: img
                x: 10; y: 9
                visible: item.icon !== "" && status === Image.Ready
                source: item.icon
                width: visible ? 28 : 0; height: 28
                sourceSize: Qt.size(72, 72)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }

            Column {
                id: body
                x: 10 + (img.visible ? img.width + 10 : 0)
                y: 9
                width: parent.width - x - 40
                spacing: 2

                Row {
                    width: parent.width
                    spacing: 6
                    Text {
                        id: title
                        width: Math.min(implicitWidth, parent.width - when.implicitWidth - (badge.visible ? badge.width + 6 : 0) - 6)
                        elide: Text.ElideRight
                        text: item.n.summary
                        color: item.low ? ShellState.textDim : ShellState.fg
                        font.family: root.font; font.pixelSize: 12; font.bold: true
                    }
                    Rectangle {
                        id: badge
                        visible: item.stack > 1
                        anchors.verticalCenter: title.verticalCenter
                        width: badgeText.implicitWidth + 12; height: 18; radius: 9
                        color: ShellState.accent
                        Text {
                            id: badgeText
                            anchors.centerIn: parent
                            text: "+" + (item.stack - 1)
                            color: ShellState.onAccent
                            font.family: root.font; font.pixelSize: 12; font.bold: true
                        }
                    }
                    Text {
                        id: when
                        text: root.ago(item.n.id)
                        color: ShellState.textFaint
                        font.family: root.font; font.pixelSize: 12
                        anchors.baseline: title.baseline
                    }
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    text: item.n.body
                    textFormat: Text.StyledText
                    color: item.low ? ShellState.textDim : ShellState.fgSoft
                    font.family: root.font; font.pixelSize: 12
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }
            }

            // Ações e resposta (só com a pilha aberta ou notificação sozinha)
            NotifExtras {
                id: extras
                visible: item.stack === 1 && (buttons.length > 0 || canReply)
                notif: item.n
                x: 12 + (img.visible ? img.width + 12 : 0)
                width: parent.width - x - 12
                anchors.top: body.bottom
                anchors.topMargin: 10
                onActed: item.n.dismiss()
            }

            // Apagar esta (ou a pilha inteira, fechada)
            Text {
                anchors.right: parent.right; anchors.rightMargin: 10
                y: 8
                width: 24; height: 24
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: "󰅖"
                color: xArea.containsMouse ? ShellState.fg : ShellState.textFaint
                font.family: root.iconFont; font.pixelSize: 16
                opacity: area.containsMouse || xArea.containsMouse ? 1 : 0.6
                MouseArea {
                    id: xArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: item.stack > 1 ? Notifs.dismissGroup(Notifs.appKey(item.n)) : item.n.dismiss()
                }
            }
        }
    }
}
