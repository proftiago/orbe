// Página Data e hora: relógio, sincronização automática, fuso horário (com
// busca), data/hora manual (sem sincronização) e o formato do relógio da ilha.
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var info: ({ timezone: "", ntp: true, synced: false })
    property var zones: []
    property string filter: ""
    property bool zoneOpen: false
    function reload() { infoJob.start(["time-info"], r => { if (r) page.info = r }) }
    Component.onCompleted: { reload(); zonesJob.start(["timezones"], r => { if (r) page.zones = r }) }
    Job { id: infoJob; app: page.app }
    Job { id: zonesJob; app: page.app }
    Job { id: actJob; app: page.app }

    SystemClock { id: clock; precision: SystemClock.Seconds }
    readonly property var loc: I18n.locale

    // Relógio grande
    Card {
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: clock.date.toLocaleString(page.loc, ShellState.clock24 ? "HH:mm:ss" : "hh:mm:ss AP")
            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 30
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: { const s = clock.date.toLocaleString(page.loc, I18n.t("dddd, d 'de' MMMM 'de' yyyy")); return s.charAt(0).toUpperCase() + s.slice(1) }
            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 14
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: page.info.timezone + (page.info.synced ? I18n.t("  ·  sincronizado") : "")
            color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
        }
    }

    component SwitchRow: RowLayout {
        id: sr
        property string label
        property string sub: ""
        property bool on
        signal toggled()
        Layout.fillWidth: true
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 1000   // empurra o interruptor para a direita
            spacing: 0
            Text { text: sr.label; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
            Text { visible: sr.sub !== ""; text: sr.sub; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
        }
        Rectangle {
            implicitWidth: 48; implicitHeight: 28; radius: 14
            color: sr.on ? ShellState.accent : ShellState.s4
            Behavior on color { ColorAnimation { duration: 150 } }
            Rectangle {
                width: 22; height: 22; radius: 11
                anchors.verticalCenter: parent.verticalCenter
                x: sr.on ? parent.width - width - 3 : 3
                color: sr.on ? ShellState.onAccent : ShellState.textDim
                Behavior on x { NumberAnimation { duration: 160 } }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sr.toggled() }
        }
    }

    Card {
        title: I18n.t("Ajustes")
        SwitchRow {
            Layout.fillWidth: true
            label: I18n.t("Data e hora automáticas")
            sub: I18n.t("Sincroniza pela internet")
            on: page.info.ntp
            onToggled: { const on = !page.info.ntp; page.info = Object.assign({}, page.info, { ntp: on }); actJob.start(["time-ntp", on ? "on" : "off"], () => page.reload()) }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
        SwitchRow {
            Layout.fillWidth: true
            label: I18n.t("Relógio de 24 horas")
            sub: I18n.t("Na ilha e no calendário")
            on: ShellState.clock24
            onToggled: ShellState.setClock24(!ShellState.clock24)
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
        // Fuso horário
        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: I18n.t("Fuso horário"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
            Text {
                text: page.info.timezone.replace(/_/g, " ") + "  ▾"
                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: page.zoneOpen = !page.zoneOpen }
            }
        }
        ColumnLayout {
            visible: page.zoneOpen
            Layout.fillWidth: true
            spacing: 6
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 38; radius: 19
                color: ShellState.s0
                TextInput {
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                    verticalAlignment: TextInput.AlignVCenter
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                    clip: true
                    onTextChanged: page.filter = text.toLowerCase().replace(/ /g, "_")
                    onVisibleChanged: if (visible) forceActiveFocus()
                    Text { visible: !parent.text; text: I18n.t("Buscar cidade (ex.: Sao Paulo, Lisbon)"); color: ShellState.textFaint; font: parent.font; anchors.verticalCenter: parent.verticalCenter }
                }
            }
            ListView {
                Layout.fillWidth: true
                Layout.preferredHeight: 220
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: page.zones.filter(z => !page.filter || z.toLowerCase().includes(page.filter))
                delegate: Rectangle {
                    required property string modelData
                    width: ListView.view.width; height: 36; radius: ShellState.rSm
                    color: zArea.containsMouse ? ShellState.s2 : "transparent"
                    Text {
                        x: 12; anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData.replace(/_/g, " ")
                        color: parent.modelData === page.info.timezone ? ShellState.accent : ShellState.fg
                        font.family: ShellState.uiFont; font.pixelSize: 13
                    }
                    MouseArea {
                        id: zArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { page.zoneOpen = false; actJob.start(["time-tz", parent.modelData], () => page.reload()) }
                    }
                }
            }
        }
    }

    // Manual (só sem sincronização)
    Card {
        title: I18n.t("Definir manualmente")
        visible: !page.info.ntp
        RowLayout {
            spacing: 10
            Repeater {
                model: [{ id: "date", ph: I18n.t("DD/MM/AAAA") }, { id: "time", ph: "HH:MM" }]
                Rectangle {
                    required property var modelData
                    implicitWidth: modelData.id === "date" ? 160 : 110; implicitHeight: 40; radius: 20
                    color: ShellState.s0
                    TextInput {
                        id: ti
                        objectName: parent.modelData.id
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                        verticalAlignment: TextInput.AlignVCenter
                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14
                        text: parent.modelData.id === "date" ? clock.date.toLocaleString(page.loc, "dd/MM/yyyy") : clock.date.toLocaleString(page.loc, "HH:mm")
                        onTextEdited: page[parent.modelData.id + "Text"] = text
                    }
                }
            }
            PillButton {
                primary: true; label: I18n.t("Definir")
                onActivated: {
                    const d = (page.dateText || clock.date.toLocaleString(page.loc, "dd/MM/yyyy")).split("/")
                    const t = page.timeText || clock.date.toLocaleString(page.loc, "HH:mm")
                    if (d.length !== 3) { page.app.showToast(I18n.t("Data no formato DD/MM/AAAA")); return }
                    actJob.start(["time-set", d[2] + "-" + d[1] + "-" + d[0] + " " + t], () => { page.app.showToast(I18n.t("Data e hora definidas")); page.reload() })
                }
            }
        }
    }
    property string dateText: ""
    property string timeText: ""
}
