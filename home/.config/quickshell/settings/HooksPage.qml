// Página Automações: "quando X acontecer, faça Y" (services/Hooks). Lista as
// regras (liga/desliga, testar, apagar) e monta uma nova em três passos:
// quando → (rede, se for Wi-Fi) → o que fazer (com valor, se precisar).
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"
import "../kit"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    // Regra sendo montada
    property string ev: ""
    property string act: ""
    property string filter: ""
    property string arg: ""
    readonly property var evInfo: Hooks.eventOf(ev)
    readonly property var actInfo: Hooks.actionOf(act)
    readonly property bool canAdd: ev !== "" && act !== "" && (!actInfo?.arg || arg.trim() !== "")
    function reset() { ev = ""; act = ""; filter = ""; arg = "" }

    function describe(r) {
        const e = Hooks.eventOf(r.event), a = Hooks.actionOf(r.action)
        let s = (e?.label ?? r.event)
        if (r.filter) s += " " + I18n.t("(rede %1)").arg(r.filter)
        return s
    }
    function describeAction(r) {
        const a = Hooks.actionOf(r.action)
        let s = a?.label ?? r.action
        if (r.arg) s += r.action === "brightness" ? " " + r.arg + "%" : ": " + r.arg
        return s
    }

    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: I18n.t("Faça o Orbe agir sozinho quando algo acontece. Ex.: ao bloquear a tela, pausar a música; ao conectar no Wi-Fi da escola, ligar o Não perturbe.")
        color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
    }

    // ---- Regras ----
    Card {
        title: I18n.t("Suas automações")
        Text {
            visible: Hooks.rules.length === 0
            text: I18n.t("Nenhuma ainda. Crie a primeira aqui embaixo.")
            color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 13
        }
        Repeater {
            model: Hooks.rules
            ColumnLayout {
                id: rr
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 12
                SetSep { visible: rr.index > 0 }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    opacity: rr.modelData.on ? 1 : 0.5
                    Text { text: Hooks.eventOf(rr.modelData.event)?.glyph ?? "󰁪"; color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20 }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: page.describe(rr.modelData); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: "→ " + page.describeAction(rr.modelData); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                    }
                    IconBtn { glyph: "󰐊"; tip: I18n.t("Testar agora"); onActivated: Hooks.run(rr.modelData, rr.modelData.event, { wifi: rr.modelData.filter || WifiWatch.current }) }
                    IconBtn { glyph: "󰆴"; danger: true; tip: I18n.t("Apagar"); onActivated: Hooks.remove(rr.modelData.id) }
                    // Liga/desliga
                    OSwitch {
                        on: rr.modelData.on
                        onToggled: Hooks.toggle(rr.modelData.id)
                    }
                }
            }
        }
    }

    // ---- Nova automação ----
    Card {
        title: I18n.t("Nova automação")
        Text { text: "1. " + I18n.t("Quando…"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
        SetChoice {
            Layout.fillWidth: true
            model: Hooks.events.map(e => [e.id, e.glyph + "  " + e.label])
            value: page.ev
            onPicked: v => { page.ev = v; page.filter = "" }
        }
        // Wi-Fi: rede específica (opcional)
        ColumnLayout {
            visible: page.evInfo?.filter ?? false
            Layout.fillWidth: true
            spacing: 6
            Text { text: I18n.t("Só nesta rede (deixe vazio para qualquer uma)"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
            Field {
                text: page.filter
                placeholder: WifiWatch.current ? I18n.t("ex.: %1").arg(WifiWatch.current) : I18n.t("nome da rede")
                onEdited: v => page.filter = v
            }
        }
        SetSep {}
        Text { text: "2. " + I18n.t("Fazer…"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
        SetChoice {
            Layout.fillWidth: true
            model: Hooks.actions.map(a => [a.id, a.glyph + "  " + a.label])
            value: page.act
            onPicked: v => { page.act = v; page.arg = v === "brightness" ? "40" : "" }
        }
        Field {
            visible: !!page.actInfo?.arg
            text: page.arg
            placeholder: page.actInfo?.hint ?? ""
            numeric: page.actInfo?.arg === "number"
            onEdited: v => page.arg = v
        }
        Text {
            visible: page.act === "command"
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: I18n.t("Roda no terminal (sh). Variáveis: $ORBE_EVENT e $ORBE_WIFI. Ex.: notify-send \"Oi\" ou playerctl pause")
            color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
        }
        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            PillButton { label: I18n.t("Limpar"); onActivated: page.reset() }
            PillButton {
                label: I18n.t("Criar automação")
                primary: true
                enabled: page.canAdd
                onActivated: { Hooks.add(page.ev, page.filter.trim(), page.act, page.arg.trim()); page.reset() }
            }
        }
    }

    // ---- Últimas execuções ----
    Card {
        visible: Hooks.log.length > 0
        title: I18n.t("Últimas execuções")
        Repeater {
            model: Hooks.log
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 10
                Text { text: new Date(parent.modelData.at).toLocaleTimeString(I18n.locale, "HH:mm:ss"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                Text {
                    Layout.fillWidth: true; elide: Text.ElideRight
                    text: (Hooks.eventOf(parent.modelData.event)?.label ?? parent.modelData.event) + " → " + (Hooks.actionOf(parent.modelData.action)?.label ?? parent.modelData.action)
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12
                }
                Text { text: parent.modelData.ok ? "󰄬" : "󰅖"; color: parent.modelData.ok ? ShellState.green : ShellState.red; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
            }
        }
    }

    // OrbeKit: botão de ícone com dica (as Automações chamam de "activated")
    component IconBtn: OIconButton {
        signal activated()
        size: 32; glyphSize: 16
        onClicked: activated()
    }
}
