// Orbe Agenda: a agenda completa em janela (a do Google, pelo link iCal das
// Configurações). Visões Semana (grade de horas), Mês e Lista; setas e "Hoje"
// para navegar; clique num evento mostra horário, local, descrição e o botão
// Entrar (Meet/Zoom). Com a tela compartilhada, os nomes ficam escondidos.
// O link iCal é só leitura: "Novo evento" abre o Google Agenda no navegador.
// Dados: hypr/scripts/orbe-info calendar-range.
//   qs ipc call agenda toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Scope {
    id: root

    property bool shown: false
    property string view: "week"           // week | month | list
    property date anchor: new Date()       // dia de referência da visão
    property var events: []
    property bool loading: false
    property var selected: null
    readonly property var calColors: [ShellState.accent, "#0a84ff", "#30d158", "#bf5af2", "#ff9f0a", "#ff375f"]
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-info"

    IpcHandler {
        target: "agenda"
        function toggle(): void { root.shown = !root.shown; if (root.shown) { root.anchor = new Date(); root.load() } }
        function view(v: string): void { root.shown = true; root.view = v; root.load() }
    }

    // ---------- Datas ----------
    function startOfDay(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()) }
    function addDays(d, n) { const x = new Date(d); x.setDate(x.getDate() + n); return x }
    function weekStart(d) { const x = startOfDay(d); return addDays(x, -((x.getDay() + 6) % 7)) }     // segunda
    readonly property int days: view === "week" && win.width < 820 ? 3 : 7
    readonly property date rangeStart: view === "month" ? weekStart(new Date(anchor.getFullYear(), anchor.getMonth(), 1))
                                     : view === "week" ? (days === 7 ? weekStart(anchor) : startOfDay(anchor)) : startOfDay(anchor)
    readonly property date rangeEnd: view === "month" ? addDays(rangeStart, 42) : view === "week" ? addDays(rangeStart, days) : addDays(rangeStart, 30)
    function iso(d) { return d.toLocaleDateString(Qt.locale("C"), "yyyy-MM-dd") }
    function hm(t) { return new Date(t).toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP") }
    function sameDay(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate() }
    function eventsOn(d) {
        const a = startOfDay(d).getTime(), b = a + 864e5
        return events.filter(e => e.start < b && e.end > a).sort((x, y) => (y.allDay - x.allDay) || x.start - y.start)
    }
    function nameOf(e) { return ScreenShare.active ? I18n.t("Compromisso") : e.title }
    function colorOf(e) { return calColors[(e.cal ?? 0) % calColors.length] }

    readonly property string title: {
        const l = I18n.locale
        if (view === "month") return anchor.toLocaleDateString(l, "MMMM yyyy")
        if (view === "list") return I18n.t("Próximos 30 dias")
        const a = rangeStart, b = addDays(rangeEnd, -1)
        return a.getMonth() === b.getMonth() ? a.getDate() + " – " + b.toLocaleDateString(l, "d MMM yyyy")
                                              : a.toLocaleDateString(l, "d MMM") + " – " + b.toLocaleDateString(l, "d MMM yyyy")
    }
    function move(dir) {
        if (view === "month") anchor = new Date(anchor.getFullYear(), anchor.getMonth() + dir, 1)
        else anchor = addDays(anchor, dir * (view === "week" ? days : 30))
        load()
    }
    function today() { anchor = new Date(); load() }

    // ---------- Busca dos eventos ----------
    Process {
        id: fetcher
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false
                try { const d = JSON.parse(text); if (d.events) root.events = d.events } catch (e) {}
            }
        }
    }
    function load() {
        const a = iso(rangeStart), b = iso(addDays(rangeEnd, 1))
        if (fetcher.running) fetcher.running = false
        loading = true
        fetcher.command = [script, "calendar-range", a, b]
        fetcher.running = true
    }
    onViewChanged: if (shown) load()
    onDaysChanged: if (shown) load()
    Timer { interval: 60000; repeat: true; running: root.shown; onTriggered: root.nowTick = Date.now() }
    property real nowTick: Date.now()

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Agenda")
        implicitWidth: 1150
        implicitHeight: 760
        minimumSize: Qt.size(620, 480)
        color: "#000000"
        onVisibleChanged: if (!visible) root.shown = false
        Shortcut { sequence: "Escape"; onActivated: root.selected ? root.selected = null : root.shown = false }
        Shortcut { sequence: "Left"; onActivated: root.move(-1) }
        Shortcut { sequence: "Right"; onActivated: root.move(1) }
        Shortcut { sequence: "T"; onActivated: root.today() }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 14

            // ---- Topo ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    text: root.title.charAt(0).toUpperCase() + root.title.slice(1)
                    color: "#ffffff"
                    font.family: ShellState.uiFont; font.pixelSize: 24; font.bold: true
                }
                Text { visible: root.loading; text: "󰔟"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                Item { Layout.fillWidth: true }
                IconBtn { glyph: "󰅁"; onClicked: root.move(-1) }
                Tab { text: I18n.t("Hoje"); onClicked: root.today() }
                IconBtn { glyph: "󰅂"; onClicked: root.move(1) }
                Item { implicitWidth: 6 }
                Tab { text: I18n.t("Semana"); selected: root.view === "week"; onClicked: root.view = "week" }
                Tab { text: I18n.t("Mês"); selected: root.view === "month"; onClicked: root.view = "month" }
                Tab { text: I18n.t("Lista"); selected: root.view === "list"; onClicked: root.view = "list" }
                IconBtn { glyph: "󰐕"; onClicked: ShellState.launch(["xdg-open", "https://calendar.google.com/calendar/r/eventedit"]) }
            }

            // ================= Semana =================
            ColumnLayout {
                id: weekView
                visible: root.view === "week"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0
                readonly property real colW: (width - 54) / root.days

                // Cabeçalho dos dias + eventos de dia inteiro
                Row {
                    Layout.leftMargin: 54
                    Repeater {
                        model: root.days
                        Column {
                            required property int index
                            readonly property date d: root.addDays(root.rangeStart, index)
                            readonly property bool isToday: root.sameDay(d, new Date(root.nowTick))
                            width: weekView.colW
                            spacing: 4
                            bottomPadding: 6
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 6
                                Text { anchors.verticalCenter: parent.verticalCenter; text: parent.parent.d.toLocaleDateString(I18n.locale, "ddd"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                                Rectangle {
                                    width: 30; height: 30; radius: 15
                                    color: parent.parent.isToday ? ShellState.accent : "transparent"
                                    Text { anchors.centerIn: parent; text: parent.parent.parent.d.getDate(); color: parent.parent.parent.isToday ? ShellState.onAccent : "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                                }
                            }
                            Repeater {
                                model: root.eventsOn(parent.d).filter(e => e.allDay)
                                Chip { required property var modelData; ev: modelData; width: parent.width - 6; x: 3 }
                            }
                        }
                    }
                }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: "#1c1c1e" }

                // Grade de horas
                Flickable {
                    id: grid
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    readonly property real hourH: Math.max(44, height / 13)
                    contentHeight: hourH * 24
                    boundsBehavior: Flickable.StopAtBounds
                    Component.onCompleted: contentY = hourH * 7
                    Connections { target: root; function onShownChanged() { if (root.shown) grid.contentY = grid.hourH * Math.max(0, new Date().getHours() - 2) } }

                    Repeater {
                        model: 24
                        Item {
                            required property int index
                            y: index * grid.hourH
                            width: grid.width; height: grid.hourH
                            Text { width: 46; horizontalAlignment: Text.AlignRight; y: -7; visible: parent.index > 0; text: (ShellState.clock24 ? String(parent.index).padStart(2, "0") + ":00" : ((parent.index % 12) || 12) + (parent.index < 12 ? " AM" : " PM")); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 10 }
                            Rectangle { x: 54; width: parent.width - 54; height: 1; color: "#141414" }
                        }
                    }
                    // Colunas dos dias
                    Repeater {
                        model: root.days
                        Item {
                            id: dayCol
                            required property int index
                            readonly property date d: root.addDays(root.rangeStart, index)
                            readonly property real dayStart: d.getTime()
                            x: 54 + index * weekView.colW
                            width: weekView.colW
                            height: grid.contentHeight
                            Rectangle { width: 1; height: parent.height; color: "#141414" }
                            // Eventos com hora, em faixas quando se sobrepõem
                            readonly property var laid: {
                                const evs = root.eventsOn(d).filter(e => !e.allDay)
                                const lanes = [], out = []
                                for (const e of evs) {
                                    let l = lanes.findIndex(end => end <= e.start)
                                    if (l < 0) { l = lanes.length; lanes.push(e.end) } else lanes[l] = e.end
                                    out.push({ e: e, lane: l })
                                }
                                return out.map(o => Object.assign(o, { lanes: lanes.length }))
                            }
                            Repeater {
                                model: dayCol.laid
                                Rectangle {
                                    required property var modelData
                                    readonly property var e: modelData.e
                                    readonly property real topH: Math.max(0, (e.start - dayCol.dayStart) / 36e5)
                                    readonly property real bottomH: Math.min(24, (e.end - dayCol.dayStart) / 36e5)
                                    x: 3 + modelData.lane * (dayCol.width - 6) / modelData.lanes
                                    y: topH * grid.hourH + 1
                                    width: (dayCol.width - 6) / modelData.lanes - 2
                                    height: Math.max(20, (bottomH - topH) * grid.hourH - 2)
                                    radius: 8
                                    color: Qt.rgba(root.colorOf(e).r, root.colorOf(e).g, root.colorOf(e).b, evArea.containsMouse ? 0.45 : 0.3)
                                    border.width: root.selected === e ? 2 : 0
                                    border.color: root.colorOf(e)
                                    Rectangle { width: 3; height: parent.height - 8; y: 4; x: 3; radius: 1.5; color: root.colorOf(parent.e) }
                                    Column {
                                        x: 11; y: 4
                                        width: parent.width - 15
                                        Text { width: parent.width; elide: Text.ElideRight; text: root.nameOf(parent.parent.e); color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
                                        Text { width: parent.width; elide: Text.ElideRight; visible: parent.parent.height > 38; text: root.hm(parent.parent.e.start) + " – " + root.hm(parent.parent.e.end); color: Qt.rgba(1, 1, 1, 0.7); font.family: ShellState.uiFont; font.pixelSize: 11 }
                                    }
                                    MouseArea { id: evArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selected = parent.e }
                                }
                            }
                            // Agora
                            Rectangle {
                                visible: root.sameDay(dayCol.d, new Date(root.nowTick))
                                y: (root.nowTick - dayCol.dayStart) / 36e5 * grid.hourH
                                width: parent.width; height: 2
                                color: "#ff453a"
                                Rectangle { x: -4; y: -3; width: 8; height: 8; radius: 4; color: "#ff453a" }
                            }
                        }
                    }
                }
            }

            // ================= Mês =================
            ColumnLayout {
                visible: root.view === "month"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 6
                Row {
                    Repeater {
                        model: 7
                        Text {
                            required property int index
                            width: (parent.parent.width) / 7
                            horizontalAlignment: Text.AlignHCenter
                            text: root.addDays(root.weekStart(new Date()), index).toLocaleDateString(I18n.locale, "ddd")
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                    }
                }
                Grid {
                    id: monthGrid
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    columns: 7
                    readonly property real cellW: width / 7
                    readonly property real cellH: height / 6
                    Repeater {
                        model: 42
                        Rectangle {
                            id: cell
                            required property int index
                            readonly property date d: root.addDays(root.rangeStart, index)
                            readonly property bool inMonth: d.getMonth() === root.anchor.getMonth()
                            readonly property bool isToday: root.sameDay(d, new Date(root.nowTick))
                            readonly property var evs: root.eventsOn(d)
                            readonly property int fit: Math.max(0, Math.floor((height - 30) / 20))
                            width: monthGrid.cellW; height: monthGrid.cellH
                            color: cellArea.containsMouse ? "#0d0d0d" : "transparent"
                            border.width: 1; border.color: "#141414"
                            MouseArea { id: cellArea; anchors.fill: parent; hoverEnabled: true; onDoubleClicked: { root.anchor = cell.d; root.view = "week" } }
                            Rectangle {
                                x: 6; y: 5
                                width: 24; height: 24; radius: 12
                                color: cell.isToday ? ShellState.accent : "transparent"
                                Text { anchors.centerIn: parent; text: cell.d.getDate(); color: cell.isToday ? ShellState.onAccent : cell.inMonth ? "#ffffff" : ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: cell.isToday }
                            }
                            Column {
                                x: 4; y: 32
                                width: parent.width - 8
                                spacing: 2
                                Repeater {
                                    model: cell.evs.slice(0, cell.evs.length > cell.fit ? Math.max(0, cell.fit - 1) : cell.fit)
                                    Chip { required property var modelData; ev: modelData; width: parent.width; compact: true }
                                }
                                Text {
                                    visible: cell.evs.length > cell.fit
                                    leftPadding: 6
                                    text: "+" + (cell.evs.length - Math.max(0, cell.fit - 1)) + " " + I18n.t("mais")
                                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.anchor = cell.d; root.view = "week" } }
                                }
                            }
                        }
                    }
                }
            }

            // ================= Lista =================
            ListView {
                visible: root.view === "list"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                boundsBehavior: Flickable.StopAtBounds
                model: {
                    const out = []
                    for (let i = 0; i < 30; i++) {
                        const d = root.addDays(root.rangeStart, i)
                        const evs = root.eventsOn(d)
                        if (evs.length) out.push({ d: d, evs: evs })
                    }
                    return out
                }
                delegate: Column {
                    required property var modelData
                    width: ListView.view.width
                    spacing: 4
                    topPadding: 8
                    Text {
                        text: modelData.d.toLocaleDateString(I18n.locale, "dddd, d MMMM")
                        color: root.sameDay(modelData.d, new Date()) ? ShellState.accent : ShellState.textDim
                        font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                        bottomPadding: 2
                    }
                    Repeater {
                        model: modelData.evs
                        Rectangle {
                            required property var modelData
                            width: parent.width; height: 52; radius: 14
                            color: lArea.containsMouse ? "#121212" : "#0a0a0a"
                            Rectangle { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 4; height: 30; radius: 2; color: root.colorOf(parent.modelData) }
                            Column {
                                x: 28; anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 140
                                Text { width: parent.width; elide: Text.ElideRight; text: root.nameOf(parent.parent.modelData); color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                                Text { width: parent.width; elide: Text.ElideRight; visible: text !== ""; text: ScreenShare.active ? "" : parent.parent.modelData.location; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11 }
                            }
                            Text {
                                anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                text: parent.modelData.allDay ? I18n.t("Dia todo") : root.hm(parent.modelData.start) + " – " + root.hm(parent.modelData.end)
                                color: "#c7c7c7"; font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                            MouseArea { id: lArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selected = parent.modelData }
                        }
                    }
                }
                Text { anchors.centerIn: parent; visible: parent.count === 0 && !root.loading; text: Info.calendarConfigured ? I18n.t("Nada nos próximos 30 dias") : I18n.t("Conecte a agenda em Configurações › Data e hora"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 14 }
            }
        }

        // ---- Detalhes do evento ----
        Rectangle {
            anchors.fill: parent
            visible: root.selected !== null
            color: "#aa000000"
            MouseArea { anchors.fill: parent; onClicked: root.selected = null }
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(480, parent.width - 40)
                height: dCol.implicitHeight + 44
                radius: 24
                color: "#121212"
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    id: dCol
                    x: 22; y: 22
                    width: parent.width - 44
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        Rectangle { implicitWidth: 12; implicitHeight: 12; radius: 6; color: root.selected ? root.colorOf(root.selected) : "transparent" }
                        Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: root.selected ? root.nameOf(root.selected) : ""; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 20; font.bold: true }
                    }
                    Text {
                        text: !root.selected ? "" : new Date(root.selected.start).toLocaleDateString(I18n.locale, "dddd, d MMMM")
                              + (root.selected.allDay ? "" : "  ·  " + root.hm(root.selected.start) + " – " + root.hm(root.selected.end))
                        color: "#c7c7c7"; font.family: ShellState.uiFont; font.pixelSize: 13
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: !ScreenShare.active && (root.selected?.location ?? "") !== ""
                        wrapMode: Text.WordWrap
                        text: "󰍎  " + (root.selected?.location ?? "")
                        color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: !ScreenShare.active && (root.selected?.desc ?? "") !== ""
                        wrapMode: Text.WordWrap
                        maximumLineCount: 8
                        elide: Text.ElideRight
                        text: root.selected?.desc ?? ""
                        color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        spacing: 8
                        Item { Layout.fillWidth: true }
                        Tab { text: I18n.t("Abrir no Google Agenda"); onClicked: { ShellState.launch(["xdg-open", "https://calendar.google.com/calendar/r/day/" + new Date(root.selected.start).toLocaleDateString(Qt.locale("C"), "yyyy/M/d")]); root.selected = null } }
                        Rectangle {
                            visible: (root.selected?.link ?? "") !== ""
                            implicitWidth: joinT.implicitWidth + 28; implicitHeight: 32; radius: 16
                            color: joinA.containsMouse ? "#28b14c" : "#30d158"
                            Text { id: joinT; anchors.centerIn: parent; text: I18n.t("Entrar"); color: "#000000"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
                            MouseArea { id: joinA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Info.openLink(root.selected.link); root.selected = null } }
                        }
                    }
                }
            }
        }
    }

    component Chip: Rectangle {
        id: chip
        property var ev
        property bool compact: false
        height: compact ? 18 : 22; radius: 6
        color: Qt.rgba(root.colorOf(ev).r, root.colorOf(ev).g, root.colorOf(ev).b, chipArea.containsMouse ? 0.5 : 0.3)
        Text {
            x: 6; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 10
            elide: Text.ElideRight
            text: (chip.ev.allDay ? "" : root.hm(chip.ev.start) + " ") + root.nameOf(chip.ev)
            color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: chip.compact ? 10 : 11
        }
        MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selected = chip.ev }
    }
    component IconBtn: Rectangle {
        id: ib
        property string glyph
        signal clicked()
        implicitWidth: 34; implicitHeight: 34; radius: 17
        color: ibArea.containsMouse ? "#2c2c2e" : "#121212"
        Text { anchors.centerIn: parent; text: ib.glyph; color: "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
        MouseArea { id: ibArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ib.clicked() }
    }
    component Tab: Rectangle {
        id: tb
        property string text
        property bool selected: false
        signal clicked()
        implicitWidth: tbText.implicitWidth + 26; implicitHeight: 32; radius: 16
        color: selected ? ShellState.accent : tbArea.containsMouse ? "#262626" : "#121212"
        Text { id: tbText; anchors.centerIn: parent; text: tb.text; color: tb.selected ? ShellState.onAccent : "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: tb.selected }
        MouseArea { id: tbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tb.clicked() }
    }
}
