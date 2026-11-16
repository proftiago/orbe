// Página Tempo de uso (como a do iPhone): total do dia ou da semana, gráfico
// de barras (por hora ou por dia) e os apps mais usados. Dados de
// services/ScreenTime (contagem só com você usando e a tela desbloqueada).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property bool week: false
    readonly property var now: new Date()
    readonly property string todayKey: ScreenTime.key(new Date())
    readonly property var weekKeys: ScreenTime.weekDays(new Date())
    // Força recalcular a cada minuto (a contagem anda)
    property int tick: 0
    Timer { interval: 30000; repeat: true; running: page.visible; onTriggered: page.tick++ }

    readonly property var keys: { page.tick; return week ? weekKeys.filter(k => k <= todayKey) : [todayKey] }
    readonly property real totalSecs: { page.tick; ScreenTime.today; return keys.reduce((a, k) => a + ScreenTime.total(ScreenTime.day(k)), 0) }
    readonly property var apps: { page.tick; ScreenTime.today; return ScreenTime.ranking(keys).slice(0, 10) }
    readonly property int unlocks: { page.tick; ScreenTime.today; return keys.reduce((a, k) => a + (ScreenTime.day(k).unlocks || 0), 0) }
    // Barras: 24 horas de hoje ou os 7 dias da semana
    readonly property var bars: {
        page.tick; ScreenTime.today
        if (!week) return ScreenTime.today.hours.map((s, h) => ({ v: s, label: h % 6 === 0 ? String(h) : "" }))
        return weekKeys.map(k => {
            const d = new Date(k + "T12:00:00")
            return { v: ScreenTime.total(ScreenTime.day(k)), label: I18n.locale.dayName(d.getDay(), Locale.NarrowFormat).toUpperCase(), today: k === todayKey }
        })
    }
    readonly property real maxBar: Math.max(1, ...bars.map(b => b.v))

    // ---- Hoje / Semana ----
    Row {
        Layout.alignment: Qt.AlignHCenter
        spacing: 4
        Repeater {
            model: [{ w: false, t: I18n.t("Hoje") }, { w: true, t: I18n.t("Semana") }]
            Rectangle {
                required property var modelData
                readonly property bool sel: page.week === modelData.w
                width: 120; height: 36; radius: 18
                color: sel ? ShellState.accent : segArea.containsMouse ? ShellState.s2 : ShellState.s1
                Behavior on color { ColorAnimation { duration: 150 } }
                Text {
                    anchors.centerIn: parent
                    text: parent.modelData.t
                    color: parent.sel ? ShellState.onAccent : ShellState.fg
                    font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: parent.sel
                }
                MouseArea { id: segArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.week = parent.modelData.w }
            }
        }
    }

    // ---- Total + gráfico ----
    Card {
        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                spacing: 2
                Text {
                    text: page.week ? I18n.t("Média por dia") : I18n.t("Tempo de tela hoje")
                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                }
                Text {
                    text: ScreenTime.fmt(page.week ? page.totalSecs / Math.max(1, page.keys.length) : page.totalSecs)
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 24; font.bold: true
                }
            }
            Item { Layout.fillWidth: true }
            ColumnLayout {
                spacing: 2
                Text {
                    Layout.alignment: Qt.AlignRight
                    text: page.week ? I18n.t("Total da semana") : I18n.t("Desbloqueios")
                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                }
                Text {
                    Layout.alignment: Qt.AlignRight
                    text: page.week ? ScreenTime.fmt(page.totalSecs) : page.unlocks
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 20
                }
            }
        }
        // Barras
        Item {
            Layout.fillWidth: true
            implicitHeight: 110
            Row {
                id: barRow
                anchors.fill: parent
                anchors.bottomMargin: 20
                spacing: page.week ? 14 : 3
                Repeater {
                    model: page.bars
                    Item {
                        required property var modelData
                        required property int index
                        width: (barRow.width - barRow.spacing * (page.bars.length - 1)) / page.bars.length
                        height: barRow.height
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Math.max(3, parent.height * parent.modelData.v / page.maxBar)
                            radius: Math.min(6, width / 2)
                            color: parent.modelData.today || (!page.week && parent.index === new Date().getHours())
                                   ? ShellState.accent : Qt.darker(ShellState.accent, 1.8)
                            Behavior on height { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.bottom
                            anchors.topMargin: 4
                            text: parent.modelData.label
                            color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11
                        }
                    }
                }
            }
        }
    }

    // ---- Apps mais usados ----
    Card {
        title: I18n.t("Mais usados")
        Text {
            visible: page.apps.length === 0
            text: I18n.t("Ainda sem dados: a contagem começa agora")
            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
        }
        Repeater {
            model: page.apps
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 12
                IconImage {
                    implicitSize: 30
                    source: ScreenTime.appIcon(parent.modelData.id)
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: ScreenTime.appName(parent.parent.parent.modelData.id)
                            elide: Text.ElideRight
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14
                        }
                        Text {
                            text: ScreenTime.fmt(parent.parent.parent.modelData.secs)
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 5; radius: 2.5
                        color: ShellState.s4
                        Rectangle {
                            width: parent.width * parent.parent.parent.modelData.secs / Math.max(1, page.apps[0]?.secs ?? 1)
                            height: parent.height; radius: 2.5
                            color: ShellState.accent
                        }
                    }
                }
            }
        }
    }

    // ---- Hora de dormir: tela em tons de cinza ----
    Card {
        title: I18n.t("Hora de dormir")
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { text: I18n.t("Tela em tons de cinza"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
                Text {
                    Layout.fillWidth: true
                    text: I18n.t("No horário abaixo (e no foco Dormir) as cores somem aos poucos, para ajudar a largar o computador")
                    color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }
            }
            Rectangle {
                implicitWidth: 52; implicitHeight: 30; radius: 15
                color: Night.bedtime ? ShellState.accent : ShellState.s4
                Behavior on color { ColorAnimation { duration: 150 } }
                Rectangle {
                    width: 24; height: 24; radius: 12; y: 3
                    x: Night.bedtime ? parent.width - width - 3 : 3
                    color: Night.bedtime ? ShellState.onAccent : ShellState.textDim
                    Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Night.setBedtime(!Night.bedtime) }
            }
        }
        // Início e fim (−/+ de 15 em 15 minutos)
        RowLayout {
            Layout.fillWidth: true
            opacity: Night.bedtime ? 1 : 0.4
            spacing: 24
            Repeater {
                model: [
                    { label: I18n.t("Das"), value: Night.bedStart, set: m => Night.setBedStart(m) },
                    { label: I18n.t("às"), value: Night.bedEnd, set: m => Night.setBedEnd(m) }
                ]
                RowLayout {
                    id: bedRow
                    required property var modelData
                    spacing: 8
                    Text { text: bedRow.modelData.label; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13 }
                    Repeater {
                        model: ["−", "time", "+"]
                        Item {
                            required property string modelData
                            implicitWidth: modelData === "time" ? timeText.implicitWidth + 8 : 30
                            implicitHeight: 30
                            Rectangle {
                                anchors.fill: parent
                                visible: parent.modelData !== "time"
                                radius: ShellState.rLg
                                color: stepArea.containsMouse ? ShellState.s4 : ShellState.s2
                            }
                            Text {
                                id: timeText
                                anchors.centerIn: parent
                                text: parent.modelData === "time" ? Night.hhmm(bedRow.modelData.value) : parent.modelData
                                color: ShellState.fg
                                font.family: ShellState.uiFont
                                font.pixelSize: parent.modelData === "time" ? 18 : 16
                                font.features: { "tnum": 1 }
                            }
                            MouseArea {
                                id: stepArea
                                anchors.fill: parent
                                enabled: parent.modelData !== "time"
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    bedRow.modelData.set(bedRow.modelData.value + (parent.modelData === "+" ? 15 : -15))
                                }
                            }
                        }
                    }
                }
            }
            Item { Layout.fillWidth: true }
        }
    }
}
