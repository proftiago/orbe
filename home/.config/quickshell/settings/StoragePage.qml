// Página Armazenamento: uso de cada disco, o que mais ocupa na pasta pessoal e
// limpezas (cache de pacotes, órfãos, registros, miniaturas, lixeira). As
// limpezas de sistema pedem a senha (pkexec).
import QtQuick
import QtQuick.Layouts
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var info: ({ disks: [], dirs: [], cleanups: [] })   // "data" é reservado do Qt
    property string busy: ""
    function reload() { job.start(["storage"], r => { if (r) page.info = r }) }
    Component.onCompleted: reload()
    Job { id: job; app: page.app }
    Job { id: cleanJob; app: page.app; onEnded: page.busy = "" }

    component Bar_: Rectangle {
        property real frac: 0
        property bool warn: true          // vermelho acima de 90% (só para discos)
        Layout.fillWidth: true
        implicitHeight: 12; radius: 6
        color: "#2c2c2e"
        Rectangle {
            width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, parent.frac)))
            height: parent.height; radius: parent.radius
            color: parent.warn && parent.frac > 0.9 ? "#ff453a" : ShellState.accent
            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        }
    }

    Card {
        title: I18n.t("Discos")
        Repeater {
            model: page.info.disks
            ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 6
                RowLayout {
                    Text { text: "󰋊"; color: "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
                    Text { Layout.fillWidth: true; text: modelData.mount === "/" ? I18n.t("Sistema (/)") : modelData.mount; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 14 }
                    Text { text: modelData.usedH + " de " + modelData.sizeH; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13 }
                }
                Bar_ { frac: modelData.used / modelData.size }
                Text { text: modelData.availH + I18n.t(" livres"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
            }
        }
    }

    Card {
        title: I18n.t("Na sua pasta pessoal")
        Repeater {
            model: page.info.dirs.filter(d => d.bytes > 0)
            ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 4
                RowLayout {
                    Text { text: "󰉋"; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
                    Text { Layout.fillWidth: true; text: modelData.name; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13 }
                    Text { text: modelData.human; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13 }
                }
                Bar_ { implicitHeight: 6; warn: false; frac: page.info.dirs.length ? modelData.bytes / Math.max(1, page.info.dirs[0].bytes) : 0 }
            }
        }
    }

    Card {
        title: I18n.t("Liberar espaço")
        Repeater {
            model: page.info.cleanups
            RowLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 12
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        text: modelData.label + (modelData.size ? "  ·  " + modelData.size : "")
                        color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 14
                    }
                    Text {
                        text: modelData.detail + (modelData.root ? I18n.t("  ·  󰌾 pede a senha") : "")
                        color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
                    }
                }
                PillButton {
                    icon: "󰃢"
                    label: I18n.t("Limpar")
                    enabled: !modelData.empty && modelData.size !== "0 B"
                    busy: page.busy === modelData.id
                    onActivated: {
                        page.busy = modelData.id
                        cleanJob.start(["clean", modelData.id], () => { page.app.showToast(modelData.label + I18n.t(": limpo")); page.reload() })
                    }
                }
            }
        }
    }
}
