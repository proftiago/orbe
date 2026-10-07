// Página Notificações: Não perturbe e, para cada app que já mandou
// notificação, como ela chega: balão e som, só na central, ou nada.
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    readonly property var appList: Object.keys(Notifs.apps).map(k => Object.assign({ key: k }, Notifs.apps[k]))
                                         .sort((a, b) => a.name.localeCompare(b.name))

    Card {
        SetSwitch {
            label: I18n.t("Não perturbe")
            sub: I18n.t("Nenhum balão nem som; tudo vai quieto para a central (as urgentes ainda aparecem)")
            on: ShellState.dnd
            onToggled: ShellState.dnd = !ShellState.dnd
        }
        SetSep {}
        SetSwitch {
            label: I18n.t("Esconder ao compartilhar a tela")
            sub: I18n.t("Sempre ligado: em chamadas e gravações, nada aparece na tela")
            on: true
            enabled: false
            opacity: 0.6
        }
        SetSep {}
        SetSwitch {
            label: I18n.t("Som nas notificações")
            sub: I18n.t("Usa os sons do sistema")
            on: ShellState.sounds
            onToggled: ShellState.setSounds(!ShellState.sounds)
        }
    }

    Card {
        title: I18n.t("Por app")
        Text {
            visible: page.appList.length === 0
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: I18n.t("Os apps aparecem aqui depois de mandar a primeira notificação.")
            color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 13
        }
        Repeater {
            model: page.appList
            ColumnLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 10
                SetSep { visible: index > 0 }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Image {
                        Layout.preferredWidth: 28; Layout.preferredHeight: 28
                        source: modelData.icon && modelData.icon.startsWith("/") ? "file://" + modelData.icon
                              : ShellState.icon(modelData.icon || modelData.key || "dialog-information", "dialog-information")
                        sourceSize: Qt.size(56, 56)
                    }
                    Text { Layout.fillWidth: true; elide: Text.ElideRight; text: modelData.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
                }
                SetChoice {
                    Layout.fillWidth: true
                    model: [["all", I18n.t("Balão e som")], ["quiet", I18n.t("Só na central")], ["off", I18n.t("Desligadas")]]
                    value: Notifs.ruleOf(modelData.key)
                    onPicked: v => Notifs.setRule(modelData.key, v)
                }
            }
        }
    }
}
