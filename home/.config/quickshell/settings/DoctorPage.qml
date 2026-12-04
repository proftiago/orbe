// Página Diagnóstico (Orbe Doctor): o que está bem e o que precisa de atenção,
// com o botão de consertar quando dá (hypr/scripts/orbe-doctor, via Health)
import QtQuick
import QtQuick.Layouts
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    readonly property var checks: Health.doctor?.checks ?? []
    readonly property int problems: Health.doctor?.problems ?? 0
    Component.onCompleted: Health.runDoctor()

    function colorOf(level) { return level === "error" ? ShellState.red : level === "warn" ? ShellState.orange : ShellState.green }
    function when(t) {
        if (!t) return ""
        return new Date(t * 1000).toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
    }

    // ---- Resumo ----
    Card {
        RowLayout {
            Layout.fillWidth: true
            spacing: 16
            Rectangle {
                implicitWidth: 52; implicitHeight: 52; radius: 26
                color: Health.doctor === null ? ShellState.s2 : page.problems ? Qt.alpha(ShellState.orange, 0.16) : Qt.alpha(ShellState.green, 0.16)   // tinta do tema (antes: escuro fixo, ruim nos temas claros)
                Text {
                    anchors.centerIn: parent
                    text: Health.doctorRunning && Health.doctor === null ? "󰑓" : page.problems ? "󰀦" : "󰄬"
                    color: Health.doctor === null ? ShellState.fg : page.problems ? ShellState.orange : ShellState.green
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 24
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: Health.doctor === null ? I18n.t("Conferindo…")
                        : page.problems === 0 ? I18n.t("Tudo certo")
                        : page.problems === 1 ? I18n.t("1 ponto de atenção")
                        : page.problems + " " + I18n.t("pontos de atenção")
                    color: ShellState.fg
                    font.family: ShellState.uiFont; font.pixelSize: 18; font.bold: true
                }
                Text {
                    Layout.fillWidth: true
                    text: Health.doctorRunning ? I18n.t("Conferindo agora…")
                        : I18n.t("Conferido às") + " " + page.when(Health.doctor?.time) + " · " + I18n.t("confere sozinho a cada 6 horas")
                    color: ShellState.textDim
                    wrapMode: Text.WordWrap
                    font.family: ShellState.uiFont; font.pixelSize: 12
                }
            }
            PillButton {
                label: I18n.t("Conferir")
                icon: "󰑓"
                enabled: !Health.doctorRunning
                onActivated: Health.runDoctor()
            }
        }
    }

    // ---- Cada checagem ----
    Card {
        title: I18n.t("Checagens")
        visible: page.checks.length > 0
        Repeater {
            model: page.checks
            ColumnLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 12
                Rectangle {
                    visible: index > 0
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: ShellState.s2
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Rectangle {
                        implicitWidth: 10; implicitHeight: 10; radius: 5
                        color: page.colorOf(modelData.level)
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: modelData.name
                            color: ShellState.fg
                            font.family: ShellState.uiFont; font.pixelSize: 14
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: modelData.detail
                            color: modelData.level === "ok" ? ShellState.textDim : ShellState.fgSoft
                            wrapMode: Text.WordWrap
                            font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                    }
                    PillButton {
                        visible: modelData.fix !== "" && modelData.level !== "ok"
                        label: Health.fixing === modelData.id ? I18n.t("Consertando…") : modelData.fix
                        primary: true
                        enabled: Health.fixing === ""
                        onActivated: Health.fixDoctor(modelData.id)
                    }
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        text: I18n.t("Se a ilha fechar ou travar, ela é reaberta sozinha em segundos.")
        color: ShellState.textFaint
        wrapMode: Text.WordWrap
        font.family: ShellState.uiFont; font.pixelSize: 12
    }
}
