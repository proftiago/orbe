// Ações e resposta rápida de uma notificação (balão e central):
// - botões com as ações que o app mandou ("Marcar como lida", "Arquivar"…)
// - "Responder…": campo de texto quando o app aceita resposta direta (Enter envia)
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"
import "../kit"

ColumnLayout {
    id: root
    property var notif
    property bool replying: false            // campo aberto (a janela pede o teclado)
    signal acted()                           // ação feita ou resposta enviada
    spacing: 6

    readonly property var buttons: (notif?.actions ?? []).filter(a => a.identifier !== "default" && a.text)
    readonly property bool canReply: notif?.hasInlineReply ?? false
    // Código de verificação e link que vieram no texto da notificação
    readonly property string fullText: ((notif?.summary ?? "") + " " + (notif?.body ?? "")).replace(/&amp;/g, "&")
    readonly property string code: {
        const antes = fullText.match(/(?:c[oó]digo|code|otp|pin|token|verifica\w*)\D{0,30}?(\d{3}[- ]\d{3}|\d{4,8})(?!\d)/i)
        const depois = fullText.match(/(?:^|\D)(\d{4,8})(?!\d)\D{0,30}(?:c[oó]digo|code|otp)/i)
        return ((antes ? antes[1] : depois ? depois[1] : "")).replace(/[- ]/g, "")
    }
    readonly property string link: {
        const m = fullText.match(/https?:\/\/[^\s<>"')\]]+/i)
        return m ? m[0].replace(/[.,;:!?]+$/, "") : ""
    }
    visible: buttons.length > 0 || canReply || code !== "" || link !== ""

    // Botões: ações do app + "Responder"
    Flow {
        Layout.fillWidth: true
        visible: !root.replying
        spacing: 6
        Pill {
            visible: root.code !== ""
            glyph: "󰆏"
            text: I18n.t("Copiar") + " " + root.code
            onClicked: { Quickshell.execDetached(["wl-copy", root.code]); root.acted() }
        }
        Pill {
            visible: root.link !== ""
            glyph: "󰌹"
            text: I18n.t("Abrir link")
            onClicked: { Quickshell.execDetached(["xdg-open", root.link]); root.acted() }
        }
        Repeater {
            model: root.buttons
            Pill {
                required property var modelData
                text: modelData.text
                onClicked: { modelData.invoke(); root.acted() }
            }
        }
        Pill {
            visible: root.canReply
            glyph: "󰑚"
            text: I18n.t("Responder")
            onClicked: { root.replying = true; field.forceActiveFocus() }
        }
    }

    // Campo de resposta
    Rectangle {
        Layout.fillWidth: true
        visible: root.replying
        implicitHeight: 36
        radius: 18
        color: ShellState.s0
        TextInput {
            id: field
            anchors.left: parent.left; anchors.leftMargin: 14
            anchors.right: sendBtn.left; anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            color: ShellState.fg
            selectionColor: ShellState.s5
            font.family: ShellState.uiFont; font.pixelSize: 13
            clip: true
            onAccepted: root.send()
            Keys.onEscapePressed: { text = ""; root.replying = false }
            Text {
                visible: field.text === ""
                text: root.notif?.inlineReplyPlaceholder || I18n.t("Responder…")
                color: ShellState.textFaint
                font: field.font
            }
        }
        Rectangle {
            id: sendBtn
            anchors.right: parent.right; anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 28; height: 28; radius: 14
            color: field.text ? ShellState.accent : ShellState.s4
            Text {
                anchors.centerIn: parent
                text: "󰒊"
                color: field.text ? ShellState.onAccent : ShellState.textFaint
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.send() }
        }
    }

    function send() {
        if (!field.text.trim()) return
        notif?.sendInlineReply(field.text)
        field.text = ""
        replying = false
        acted()
    }

    component Pill: Rectangle {
        id: pill
        property string text
        property string glyph: ""
        signal clicked()
        implicitWidth: pillRow.implicitWidth + 22
        implicitHeight: 28
        radius: 14
        color: pillArea.containsMouse ? ShellState.s5 : ShellState.s4
        Behavior on color { ColorAnimation { duration: Kit.durFast } }
        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                visible: pill.glyph !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: pill.glyph
                color: ShellState.fg
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: pill.text
                color: ShellState.fg
                font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true
            }
        }
        MouseArea {
            id: pillArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }
}
