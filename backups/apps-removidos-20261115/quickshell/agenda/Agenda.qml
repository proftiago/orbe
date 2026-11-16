// Orbe Agenda: a agenda completa em janela.
// - Calendários: os do Google (pelo link iCal, só leitura), o "Orbe" (seu,
//   criado aqui: criar, editar, repetir, lembrar), Tarefas (as com data, do
//   Orbe Tarefas) e Feriados nacionais. Cada um liga/desliga na lateral.
// - Visões Dia, Semana, Mês e Lista; mini calendário; busca; fim de semana
//   opcional; linha do "agora".
// - Criar: "+ Novo", escrevendo ("Reunião sexta 15h às 16h"), clicando ou
//   arrastando na grade, ou duplo clique no mês.
// - Eventos do Orbe avisam na ilha antes (5 min a 1 dia) e repetem todo dia,
//   dia útil, semana, mês ou ano. Exporta para .ics (importar no Google).
// - Tela compartilhada: os nomes viram "Compromisso".
// Google: hypr/scripts/orbe-info calendar-range. Orbe: ~/Documents/.orbe-agenda.json
//   qs ipc call agenda toggle | view dia|week|month|list | add "texto"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Scope {
    id: root

    property bool shown: false
    property string view: "week"           // day | week | month | list
    property date anchor: new Date()
    property var google: []                // eventos do Google no período
    property var calNames: []
    property bool loading: false
    property var selected: null            // evento aberto (detalhes)
    property string query: ""
    property real nowTick: Date.now()
    property string toast: ""
    readonly property var calColors: ["#0a84ff", "#30d158", "#bf5af2", "#ff9f0a", "#64d2ff", "#ff375f"]
    readonly property var palette: ["#eebf6d", "#ff453a", "#ff9f0a", "#30d158", "#0a84ff", "#bf5af2", "#ff375f", "#8e8e93"]
    readonly property string script: Paths.lib + "/orbe-info"

    IpcHandler {
        target: "agenda"
        function toggle(): void { root.shown = !root.shown; if (root.shown) { root.anchor = new Date(); root.load() } }
        function view(v: string): void { root.shown = true; root.view = v === "dia" ? "day" : v; root.load() }
        function add(text: string): void { root.shown = true; root.quickAdd(text) }
        function list(): string { return JSON.stringify(root.local) }
    }
    function say(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 2600; onTriggered: root.toast = "" }
    Timer { interval: 30000; repeat: true; running: true; onTriggered: { root.nowTick = Date.now(); root.warn() } }

    // ================= Preferências =================
    FileView { id: prefFile; path: Quickshell.statePath("agenda.json"); blockLoading: true; printErrors: false }
    property var hidden: ({})              // calendários desligados: g0, g1, orbe, tasks, holidays
    property bool weekends: true
    Component.onCompleted: { try { const p = JSON.parse(prefFile.text() || "{}"); hidden = p.hidden ?? {}; weekends = p.weekends ?? true } catch (e) {} }
    function savePrefs() { prefFile.setText(JSON.stringify({ hidden: hidden, weekends: weekends })) }
    function toggleCal(k) { const h = Object.assign({}, hidden); if (h[k]) delete h[k]; else h[k] = true; hidden = h; savePrefs() }

    // ================= Calendário Orbe (seu) =================
    property var local: []                 // { id, title, start, end, allDay, location, desc, link, color, repeat, until, remind, skip: [] }
    FileView {
        id: localFile
        path: Quickshell.env("HOME") + "/Documents/.orbe-agenda.json"
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.local = JSON.parse(text() || "[]") } catch (e) {} }
    }
    function saveLocal() { localFile.setText(JSON.stringify(local, null, 1)) }
    function upsert(ev) {
        const i = local.findIndex(x => x.id === ev.id)
        local = i >= 0 ? local.map(x => x.id === ev.id ? ev : x) : local.concat([ev])
        saveLocal()
    }
    function removeEvent(ev, onlyThis, occStart) {
        if (onlyThis && ev.repeat && ev.repeat !== "none") upsert(Object.assign({}, ev, { skip: (ev.skip ?? []).concat([occStart]) }))
        else { local = local.filter(x => x.id !== ev.id); saveLocal() }
    }

    // Tarefas com data (Orbe Tarefas)
    property var taskList: []
    FileView {
        path: Quickshell.env("HOME") + "/Documents/.orbe-tarefas.json"
        blockLoading: true; printErrors: false; watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.taskList = JSON.parse(text() || "[]") } catch (e) {} }
    }

    // ================= Datas =================
    function sod(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()) }
    function addDays(d, n) { const x = new Date(d); x.setDate(x.getDate() + n); return x }
    function weekStart(d) { const x = sod(d); return addDays(x, -x.getDay()) }      // a semana começa no domingo
    function iso(d) { return d.toLocaleDateString(Qt.locale("C"), "yyyy-MM-dd") }
    function hm(t) { return new Date(t).toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP") }
    function sameDay(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate() }
    readonly property int days: view === "day" ? 1 : view === "week" ? (win.width < 820 ? 3 : weekends ? 7 : 5) : 7
    readonly property date rangeStart: view === "month" ? weekStart(new Date(anchor.getFullYear(), anchor.getMonth(), 1))
                                     : view === "week" && days === 5 ? addDays(weekStart(anchor), 1)     // sem fim de semana: segunda a sexta
                                     : view === "week" && days === 7 ? weekStart(anchor) : sod(anchor)
    readonly property date rangeEnd: view === "month" ? addDays(rangeStart, 42) : view === "list" ? addDays(rangeStart, 60) : addDays(rangeStart, days)
    // Período buscado: a visão + o mês do mini calendário (+ a busca)
    readonly property date fetchStart: { const m = weekStart(new Date(anchor.getFullYear(), anchor.getMonth(), 1)); const a = query ? addDays(sod(new Date()), -60) : rangeStart; return a < m ? a : m }
    readonly property date fetchEnd: { const m = addDays(weekStart(new Date(anchor.getFullYear(), anchor.getMonth(), 1)), 42); const b = query ? addDays(sod(new Date()), 180) : rangeEnd; return b > m ? b : m }

    readonly property string title: {
        const l = I18n.locale
        if (query) return I18n.t("Busca")
        if (view === "month") return anchor.toLocaleDateString(l, "MMMM yyyy")
        if (view === "day") return anchor.toLocaleDateString(l, "dddd, d MMMM")
        if (view === "list") return I18n.t("Próximos 60 dias")
        const a = rangeStart, b = addDays(rangeEnd, -1)
        return a.getMonth() === b.getMonth() ? a.getDate() + " – " + b.toLocaleDateString(l, "d MMM yyyy")
                                              : a.toLocaleDateString(l, "d MMM") + " – " + b.toLocaleDateString(l, "d MMM yyyy")
    }
    function move(dir) {
        if (view === "month") anchor = new Date(anchor.getFullYear(), anchor.getMonth() + dir, 1)
        else anchor = addDays(anchor, dir * (view === "list" ? 30 : view === "week" ? (days === 3 ? 3 : 7) : 1))
        load()
    }
    function goTo(d) { anchor = d; load() }

    // ================= Feriados nacionais =================
    function easter(y) {
        const a = y % 19, b = Math.floor(y / 100), c = y % 100, d = Math.floor(b / 4), e = b % 4, f = Math.floor((b + 8) / 25)
        const g = Math.floor((b - f + 1) / 3), h = (19 * a + b - d - g + 15) % 30, i = Math.floor(c / 4), k = c % 4
        const l = (32 + 2 * e + 2 * i - h - k) % 7, m = Math.floor((a + 11 * h + 22 * l) / 451)
        return new Date(y, Math.floor((h + l - 7 * m + 114) / 31) - 1, ((h + l - 7 * m + 114) % 31) + 1)
    }
    function holidays(y) {
        const e = easter(y)
        return [[new Date(y, 0, 1), I18n.t("Confraternização Universal")], [addDays(e, -48), I18n.t("Carnaval")], [addDays(e, -47), I18n.t("Carnaval")],
                [addDays(e, -2), I18n.t("Sexta-feira Santa")], [e, I18n.t("Páscoa")], [new Date(y, 3, 21), I18n.t("Tiradentes")],
                [new Date(y, 4, 1), I18n.t("Dia do Trabalho")], [addDays(e, 60), I18n.t("Corpus Christi")], [new Date(y, 8, 7), I18n.t("Independência do Brasil")],
                [new Date(y, 9, 12), I18n.t("Nossa Senhora Aparecida")], [new Date(y, 10, 2), I18n.t("Finados")], [new Date(y, 10, 15), I18n.t("Proclamação da República")],
                [new Date(y, 10, 20), I18n.t("Consciência Negra")], [new Date(y, 11, 25), I18n.t("Natal")]]
    }

    // ================= Repetições =================
    function occurrences(ev, a, b) {
        const out = []
        const len = ev.end - ev.start
        const skip = ev.skip ?? []
        const until = ev.until || Infinity
        const push = s => { if (s < b && s + len > a && s <= until && !skip.includes(s)) out.push(s) }
        const r = ev.repeat || "none"
        if (r === "none") { push(ev.start); return out }
        let d = new Date(ev.start), n = 0
        // Pula direto para perto do período (diário/semanal)
        if ((r === "daily" || r === "weekdays" || r === "weekly") && d.getTime() < a - len) {
            const step = r === "weekly" ? 7 : 1
            const k = Math.floor((a - len - d.getTime()) / (step * 864e5))
            d = addDays(d, k * step)
        }
        while (d.getTime() < b && n++ < 800) {
            const s = d.getTime()
            if (s > until) break
            if (r !== "weekdays" || (d.getDay() % 6 !== 0)) push(s)
            if (r === "daily" || r === "weekdays") d = addDays(d, 1)
            else if (r === "weekly") d = addDays(d, 7)
            else if (r === "monthly") { const x = new Date(ev.start); d = new Date(d.getFullYear(), d.getMonth() + 1, x.getDate(), x.getHours(), x.getMinutes()) }
            else if (r === "yearly") d = new Date(d.getFullYear() + 1, d.getMonth(), d.getDate(), d.getHours(), d.getMinutes())
            else break
        }
        return out
    }

    // ================= Todos os eventos do período =================
    readonly property var all: {
        const a = fetchStart.getTime(), b = fetchEnd.getTime()
        const out = []
        if (!hidden.orbe) for (const ev of local) for (const s of occurrences(ev, a, b))
            out.push({ key: ev.id + "@" + s, source: "orbe", title: ev.title, start: s, end: s + (ev.end - ev.start), allDay: ev.allDay,
                       location: ev.location ?? "", desc: ev.desc ?? "", link: ev.link ?? "", color: ev.color || palette[0], ref: ev })
        for (const e of google) if (!hidden["g" + (e.cal ?? 0)])
            out.push(Object.assign({ key: "g" + e.start + e.title, source: "google", color: calColors[(e.cal ?? 0) % calColors.length] }, e))
        if (!hidden.tasks) for (const t of taskList) if (t.due && !t.done && t.due >= a - 864e5 && t.due < b)
            out.push({ key: "t" + t.id, source: "task", title: t.text, start: t.due, end: t.hasTime ? t.due + 1800000 : t.due + 864e5, allDay: !t.hasTime, color: "#64d2ff", ref: t })
        if (!hidden.holidays) for (let y = fetchStart.getFullYear(); y <= fetchEnd.getFullYear(); y++) for (const h of holidays(y)) {
            const s = h[0].getTime()
            if (s >= a - 864e5 && s < b) out.push({ key: "h" + s + h[1], source: "holiday", title: h[1], start: s, end: s + 864e5, allDay: true, color: "#ff375f" })
        }
        return out
    }
    function eventsOn(d) {
        const a = sod(d).getTime(), b = a + 864e5
        return all.filter(e => e.start < b && e.end > a && (!e.allDay || e.start >= a - 1 || e.end > a))
                  .sort((x, y) => (y.allDay - x.allDay) || x.start - y.start)
    }
    function nameOf(e) { return ScreenShare.active && e.source === "google" ? I18n.t("Compromisso") : e.title }
    readonly property var found: {
        const q = query.trim().toLowerCase()
        if (!q) return []
        return all.filter(e => (e.title + " " + (e.location ?? "") + " " + (e.desc ?? "")).toLowerCase().includes(q)).sort((x, y) => x.start - y.start)
    }

    // ================= Busca do Google =================
    Process {
        id: fetcher
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false
                try { const d = JSON.parse(text); if (d.events) root.google = d.events; if (d.calendars) root.calNames = d.calendars } catch (e) {}
            }
        }
    }
    function load() {
        if (fetcher.running) fetcher.running = false
        loading = true
        fetcher.command = [script, "calendar-range", iso(fetchStart), iso(addDays(fetchEnd, 1))]
        fetcher.running = true
    }
    onViewChanged: if (shown) load()
    onDaysChanged: if (shown) load()
    onQueryChanged: if (shown) searchLater.restart()
    Timer { id: searchLater; interval: 400; onTriggered: root.load() }

    // ================= Avisos dos eventos do Orbe =================
    property var warned: ({})
    function warn() {
        const now = Date.now()
        for (const ev of local) {
            if ((ev.remind ?? -1) < 0) continue
            for (const s of occurrences(ev, now - 60000, now + 864e5 * 2)) {
                const at = s - ev.remind * 60000
                const k = ev.id + "@" + s
                if (now >= at && now < at + 120000 && !warned[k]) {
                    const w = Object.assign({}, warned); w[k] = true; warned = w
                    Island.show("event", { title: ev.title, minutes: Math.max(0, Math.round((s - now) / 60000)), link: ev.link ?? "" }, 10000)
                    Island.play("message")
                }
            }
        }
    }

    // ================= Escrever: "Reunião sexta 15h às 16h" =================
    function parseTime(s) {
        const m = (s || "").trim().match(/^(\d{1,2})(?:[:h.](\d{2}))?\s*(h|am|pm)?$/i)
        if (!m) return null
        let h = parseInt(m[1]); const mi = parseInt(m[2] || "0"); const ap = (m[3] || "").toLowerCase()
        if (ap === "pm" && h < 12) h += 12
        if (ap === "am" && h === 12) h = 0
        return h < 24 && mi < 60 ? [h, mi] : null
    }
    function parseDate(s) {
        const t = (s || "").trim().toLowerCase(), now = new Date()
        let m
        if (/^(hoje|today)$/.test(t)) return sod(now)
        if (/^(amanh[ãa]|tomorrow)$/.test(t)) return addDays(sod(now), 1)
        if ((m = t.match(/^(\d{1,2})\/(\d{1,2})(?:\/(\d{2,4}))?$/))) {
            const y = m[3] ? (m[3].length === 2 ? 2000 + parseInt(m[3]) : parseInt(m[3])) : now.getFullYear()
            return new Date(y, parseInt(m[2]) - 1, parseInt(m[1]))
        }
        const names = ["domingo|sunday", "segunda|monday", "terça|terca|tuesday", "quarta|wednesday", "quinta|thursday", "sexta|friday", "sábado|sabado|saturday"]
        for (let k = 0; k < 7; k++) if (new RegExp("^(" + names[k] + ")(-feira)?$").test(t)) { const d = sod(now); return addDays(d, ((k - d.getDay()) + 7) % 7 || 7) }
        return null
    }
    function parseQuick(s) {
        let text = " " + s + " ", day = null, start = null, end = null, dur = 60
        const take = re => { const m = text.match(re); if (m) text = text.replace(m[0], " "); return m }
        let m
        if ((m = take(/\s(hoje|today|amanh[ãa]|tomorrow|(?:segunda|terça|terca|quarta|quinta|sexta)(?:-feira)?|s[áa]bado|domingo|monday|tuesday|wednesday|thursday|friday|saturday|sunday|\d{1,2}\/\d{1,2}(?:\/\d{2,4})?)(?=\s)/i))) day = parseDate(m[1])
        if ((m = take(/\s(?:das|de|from)?\s*(\d{1,2}(?:[:h]\d{2})?\s*(?:h|am|pm)?)\s+(?:às|as|até|ate|a|to|-)\s+(\d{1,2}(?:[:h]\d{2})?\s*(?:h|am|pm)?)(?=\s)/i))) { start = parseTime(m[1]); end = parseTime(m[2]) }
        else if ((m = take(/\s(?:às|as|at)?\s*(\d{1,2}(?:[:h]\d{2})?\s*(?:h|am|pm))(?=\s)|\s(?:às|as|at)\s+(\d{1,2}(?::\d{2})?)(?=\s)/i))) start = parseTime(m[1] ?? m[2])
        if ((m = take(/\s(?:por|for)\s+(\d+(?:[.,]\d+)?)\s*(h|horas?|hours?|min(?:utos?)?)(?=\s)/i))) dur = parseFloat(m[1].replace(",", ".")) * (/^h/i.test(m[2]) ? 60 : 1)
        const title = text.replace(/\s+/g, " ").trim()
        if (!title) return null
        const d = day ?? sod(anchor)
        if (!start) return { title: title, start: d.getTime(), end: addDays(d, 1).getTime(), allDay: true }
        const s0 = new Date(d); s0.setHours(start[0], start[1], 0, 0)
        let e0 = new Date(s0.getTime() + dur * 60000)
        if (end) { e0 = new Date(d); e0.setHours(end[0], end[1], 0, 0); if (e0 <= s0) e0 = new Date(s0.getTime() + 3600000) }
        return { title: title, start: s0.getTime(), end: e0.getTime(), allDay: false }
    }
    function quickAdd(s) {
        const p = parseQuick(s)
        if (!p) return
        const ev = Object.assign({ id: Date.now(), location: "", desc: "", link: "", color: palette[0], repeat: "none", until: 0, remind: p.allDay ? -1 : 10, skip: [] }, p)
        upsert(ev)
        goTo(new Date(ev.start))
        say(I18n.t("Evento criado:") + " " + new Date(ev.start).toLocaleDateString(I18n.locale, "ddd d MMM") + (ev.allDay ? "" : " " + hm(ev.start)))
    }
    // Novo evento (abre o editor)
    function create(start, end, allDay) {
        editor.open({ id: 0, title: "", start: start, end: end, allDay: allDay ?? false, location: "", desc: "", link: "",
                      color: palette[0], repeat: "none", until: 0, remind: allDay ? -1 : 10, skip: [] })
    }
    function exportIcs() {
        const z = d => new Date(d).toISOString().replace(/[-:]/g, "").replace(/\.\d+Z$/, "Z")
        const dd = d => new Date(d).toLocaleDateString(Qt.locale("C"), "yyyyMMdd")
        const esc = s => (s || "").replace(/\\/g, "\\\\").replace(/[,;]/g, m => "\\" + m).replace(/\n/g, "\\n")
        const rr = { daily: "FREQ=DAILY", weekdays: "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR", weekly: "FREQ=WEEKLY", monthly: "FREQ=MONTHLY", yearly: "FREQ=YEARLY" }
        let ics = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Orbe//Agenda//PT\r\nX-WR-CALNAME:Orbe\r\n"
        for (const e of local) {
            ics += "BEGIN:VEVENT\r\nUID:" + e.id + "@orbe\r\nSUMMARY:" + esc(e.title) + "\r\n"
            ics += e.allDay ? "DTSTART;VALUE=DATE:" + dd(e.start) + "\r\nDTEND;VALUE=DATE:" + dd(e.end) + "\r\n" : "DTSTART:" + z(e.start) + "\r\nDTEND:" + z(e.end) + "\r\n"
            if (e.repeat && e.repeat !== "none") ics += "RRULE:" + rr[e.repeat] + (e.until ? ";UNTIL=" + z(e.until) : "") + "\r\n"
            if (e.location) ics += "LOCATION:" + esc(e.location) + "\r\n"
            if (e.desc || e.link) ics += "DESCRIPTION:" + esc([e.desc, e.link].filter(x => x).join("\n")) + "\r\n"
            ics += "END:VEVENT\r\n"
        }
        ics += "END:VCALENDAR\r\n"
        exportFile.setText(ics)
        say(I18n.t("Salvo em Downloads/orbe-agenda.ics — importe no Google Agenda"))
        Quickshell.execDetached(["xdg-open", "https://calendar.google.com/calendar/r/settings/export"])
    }
    FileView { id: exportFile; path: Quickshell.env("HOME") + "/Downloads/orbe-agenda.ics"; printErrors: false }

    // =================================================================
    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Agenda")
        implicitWidth: 1200
        implicitHeight: 780
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false
        readonly property bool wide: width >= 900        // lateral só com espaço (no notebook, some)
        readonly property bool compact: width < 820      // lado a lado com outra janela

        Shortcut { sequence: "Escape"; onActivated: editor.visible ? editor.visible = false : root.selected ? root.selected = null : root.query ? search.text = "" : root.shown = false }
        Shortcut { sequence: "Left"; enabled: !editor.visible; onActivated: root.move(-1) }
        Shortcut { sequence: "Right"; enabled: !editor.visible; onActivated: root.move(1) }
        Shortcut { sequence: "Ctrl+N"; onActivated: quick.forceActiveFocus() }
        Shortcut { sequence: "Ctrl+F"; onActivated: search.forceActiveFocus() }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ================= Lateral =================
            // painel flutuante no estilo do macOS (Calendário)
            Rectangle {
                visible: win.wide
                Layout.preferredWidth: 240
                Layout.maximumWidth: 240
                Layout.fillWidth: false
                Layout.fillHeight: true
                Layout.margins: 8
                Layout.rightMargin: 0
                radius: ShellState.rLg
                color: Qt.alpha(ShellState.fg, ShellState.light ? 0.035 : 0.045)
                border.width: 1
                border.color: Qt.alpha(ShellState.fg, 0.07)
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                clip: true
                spacing: 12

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 32; radius: 9
                    color: newA.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent
                    Text { anchors.centerIn: parent; text: "󰐕  " + I18n.t("Novo evento"); color: ShellState.onAccent; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true }
                    MouseArea {
                        id: newA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { const s = new Date(root.anchor); s.setHours(new Date().getHours() + 1, 0, 0, 0); root.create(s.getTime(), s.getTime() + 3600000) }
                    }
                }

                // Mini calendário
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: { const t = root.anchor.toLocaleDateString(I18n.locale, "MMMM yyyy"); return t.charAt(0).toUpperCase() + t.slice(1) }
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                        }
                        Small { glyph: "󰅁"; onClicked: root.goTo(new Date(root.anchor.getFullYear(), root.anchor.getMonth() - 1, 1)) }
                        Small { glyph: "󰅂"; onClicked: root.goTo(new Date(root.anchor.getFullYear(), root.anchor.getMonth() + 1, 1)) }
                    }
                    Grid {
                        id: mini
                        columns: 7
                        Layout.fillWidth: true
                        readonly property real cw: width / 7
                        readonly property date start: root.weekStart(new Date(root.anchor.getFullYear(), root.anchor.getMonth(), 1))
                        Repeater {
                            model: 7
                            Text { required property int index; width: mini.cw; horizontalAlignment: Text.AlignHCenter; text: root.addDays(root.weekStart(new Date()), index).toLocaleDateString(I18n.locale, "ddd").charAt(0).toUpperCase(); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 10; bottomPadding: 4 }
                        }
                        Repeater {
                            model: 42
                            Item {
                                required property int index
                                readonly property date d: root.addDays(mini.start, index)
                                readonly property bool inMonth: d.getMonth() === root.anchor.getMonth()
                                readonly property bool isToday: root.sameDay(d, new Date(root.nowTick))
                                readonly property bool inView: d >= root.rangeStart && d < root.rangeEnd && root.view !== "month" && root.view !== "list"
                                width: mini.cw; height: 30
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 26; height: 26; radius: 13
                                    color: parent.isToday ? "#ff453a" : parent.inView ? Qt.alpha(ShellState.fg, 0.10) : mdA.containsMouse ? Qt.alpha(ShellState.fg, 0.05) : "transparent"
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: parent.d.getDate()
                                    color: parent.isToday ? "#ffffff" : parent.inMonth ? ShellState.fg : ShellState.textFaint
                                    font.family: ShellState.uiFont; font.pixelSize: 11; font.bold: parent.isToday
                                }
                                Rectangle {
                                    visible: !parent.isToday && root.all.some(e => !e.allDay && root.sameDay(new Date(e.start), parent.d))
                                    anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 1
                                    width: 4; height: 4; radius: 2; color: ShellState.textDim
                                }
                                MouseArea { id: mdA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (root.view === "month" || root.view === "list") root.view = "day"; root.goTo(parent.d) } }
                            }
                        }
                    }
                }

                // Calendários
                Text { text: I18n.t("Calendários"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11; font.weight: Font.DemiBold; topPadding: 4; leftPadding: 6 }
                Repeater {
                    model: root.calNames.map((n, i) => ({ k: "g" + i, name: n, color: root.calColors[i % root.calColors.length], sub: "Google" }))
                        .concat([{ k: "orbe", name: "Orbe", color: root.palette[0], sub: I18n.t("seus eventos") },
                                 { k: "tasks", name: I18n.t("Tarefas"), color: "#64d2ff", sub: "Orbe Tarefas" },
                                 { k: "holidays", name: I18n.t("Feriados"), color: "#ff375f", sub: I18n.t("nacionais") }])
                    Rectangle {
                        required property var modelData
                        readonly property bool on: !root.hidden[modelData.k]
                        Layout.fillWidth: true
                        implicitHeight: 28; radius: 8
                        color: calA.containsMouse ? Qt.alpha(ShellState.fg, 0.05) : "transparent"
                        Rectangle {
                            x: 8; anchors.verticalCenter: parent.verticalCenter
                            width: 15; height: 15; radius: 4
                            color: parent.on ? parent.modelData.color : "transparent"
                            border.width: parent.on ? 0 : 1.5; border.color: parent.modelData.color
                            Text { anchors.centerIn: parent; visible: parent.parent.on; text: "󰄬"; color: "#000000"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11 }
                        }
                        Text { x: 34; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 40; elide: Text.ElideRight; text: parent.modelData.name; color: parent.on ? ShellState.fg : ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13 }
                        MouseArea { id: calA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleCal(parent.modelData.k) }
                    }
                }
                Item { Layout.fillHeight: true }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 28; radius: 8
                    color: wkA.containsMouse ? Qt.alpha(ShellState.fg, 0.05) : "transparent"
                    Text { x: 8; anchors.verticalCenter: parent.verticalCenter; text: (root.weekends ? "󰄲  " : "󰄱  ") + I18n.t("Mostrar fim de semana"); color: ShellState.fgSoft; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                    MouseArea { id: wkA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.weekends = !root.weekends; root.savePrefs() } }
                }
                Rectangle {
                    visible: root.local.length > 0
                    Layout.fillWidth: true
                    implicitHeight: 28; radius: 8
                    color: exA.containsMouse ? Qt.alpha(ShellState.fg, 0.05) : "transparent"
                    Text { x: 8; anchors.verticalCenter: parent.verticalCenter; text: "󰈝  " + I18n.t("Exportar o Orbe (.ics)"); color: ShellState.fgSoft; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                    MouseArea { id: exA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.exportIcs() }
                }
            }
            }

            // ================= Principal =================
            ColumnLayout {
                id: mainCol
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: 10
                Layout.fillHeight: true
                Layout.margins: 18
                spacing: 12

                // Topo
                RowLayout {
                    id: topRow
                    Layout.fillWidth: true
                    spacing: 8
                    // Sem lateral: o "+ novo" fica aqui em cima
                    Small { visible: !win.wide; glyph: "󰐕"; onClicked: { const s = new Date(root.anchor); s.setHours(new Date().getHours() + 1, 0, 0, 0); root.create(s.getTime(), s.getTime() + 3600000) } }
                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: 10            // cede espaço aos botões; o resto ele ocupa
                        elide: Text.ElideRight
                        text: root.title.charAt(0).toUpperCase() + root.title.slice(1)
                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true
                    }
                    Text { visible: root.loading; text: "󰔟"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                    Small { visible: !root.query; glyph: "󰅁"; onClicked: root.move(-1) }
                    Tab { visible: !root.query; text: win.compact ? "󰃶" : I18n.t("Hoje"); onClicked: root.goTo(new Date()) }
                    Small { visible: !root.query; glyph: "󰅂"; onClicked: root.move(1) }
                    Item { implicitWidth: 4 }
                    Tab { visible: !win.compact; text: I18n.t("Dia"); selected: root.view === "day" && !root.query; onClicked: { search.text = ""; root.view = "day" } }
                    Tab { visible: !win.compact; text: I18n.t("Semana"); selected: root.view === "week" && !root.query; onClicked: { search.text = ""; root.view = "week" } }
                    Tab { visible: !win.compact; text: I18n.t("Mês"); selected: root.view === "month" && !root.query; onClicked: { search.text = ""; root.view = "month" } }
                    Tab { visible: !win.compact; text: I18n.t("Lista"); selected: root.view === "list" && !root.query; onClicked: { search.text = ""; root.view = "list" } }
                    // Janela estreita: um botão só, que alterna a visão
                    Tab {
                        visible: win.compact
                        selected: true
                        text: ({ day: I18n.t("Dia"), week: I18n.t("Semana"), month: I18n.t("Mês"), list: I18n.t("Lista") })[root.view] + "  󰅀"
                        onClicked: { search.text = ""; root.view = ({ day: "week", week: "month", month: "list", list: "day" })[root.view] }
                    }
                }
                // Escrever um evento e buscar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 32; radius: 9; color: ShellState.s1
                        Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "󰐕"; color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
                        TextInput {
                            id: quick
                            anchors.fill: parent; anchors.leftMargin: 38; anchors.rightMargin: 14
                            verticalAlignment: TextInput.AlignVCenter
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                            clip: true
                            onAccepted: { root.quickAdd(text); text = "" }
                            Text { anchors.verticalCenter: parent.verticalCenter; visible: !quick.text; text: I18n.t("Novo evento… (ex.: Reunião sexta 15h às 16h)"); color: ShellState.textFaint; font: quick.font; elide: Text.ElideRight; width: parent.width }
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                            visible: quick.text !== ""
                            readonly property var p: root.parseQuick(quick.text)
                            text: p ? "󰃭 " + new Date(p.start).toLocaleDateString(I18n.locale, "ddd d MMM") + (p.allDay ? " · " + I18n.t("dia todo") : " · " + root.hm(p.start) + "–" + root.hm(p.end)) : ""
                            color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                    }
                    Rectangle {
                        visible: !win.compact || root.query !== ""
                        Layout.preferredWidth: win.wide ? 240 : 160
                        implicitHeight: 32; radius: 9; color: ShellState.s1
                        Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
                        TextInput {
                            id: search
                            anchors.fill: parent; anchors.leftMargin: 38; anchors.rightMargin: 14
                            verticalAlignment: TextInput.AlignVCenter
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                            clip: true
                            onTextChanged: root.query = text
                            Text { anchors.verticalCenter: parent.verticalCenter; visible: !search.text; text: I18n.t("Buscar"); color: ShellState.textFaint; font: search.font }
                        }
                    }
                }

                // ============ Dia / Semana ============
                ColumnLayout {
                    id: weekView
                    visible: (root.view === "week" || root.view === "day") && !root.query
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0
                    readonly property real colW: (width - 54) / root.days

                    Row {
                        Layout.leftMargin: 54
                        Layout.preferredWidth: 0            // a largura vem da janela, não das colunas
                        Repeater {
                            model: root.days
                            Column {
                                required property int index
                                readonly property date d: root.addDays(root.rangeStart, index)
                                readonly property bool isToday: root.sameDay(d, new Date(root.nowTick))
                                width: weekView.colW
                                spacing: 3
                                bottomPadding: 6
                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    spacing: 6
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: parent.parent.d.toLocaleDateString(I18n.locale, "ddd"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                                    Rectangle {
                                        width: 30; height: 30; radius: 15
                                        color: parent.parent.isToday ? "#ff453a" : dhA.containsMouse ? Qt.alpha(ShellState.fg, 0.08) : "transparent"
                                        Text { anchors.centerIn: parent; text: parent.parent.parent.d.getDate(); color: parent.parent.parent.isToday ? "#ffffff" : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                                        MouseArea { id: dhA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.view = "day"; root.goTo(parent.parent.parent.d) } }
                                    }
                                }
                                Repeater {
                                    model: root.eventsOn(parent.d).filter(e => e.allDay)
                                    Chip { required property var modelData; ev: modelData; width: weekView.colW - 6; x: 3 }
                                }
                            }
                        }
                    }
                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }

                    Flickable {
                        id: grid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        readonly property real hourH: Math.max(44, height / 13)
                        contentHeight: hourH * 24
                        boundsBehavior: Flickable.StopAtBounds
                        Connections { target: root; function onShownChanged() { if (root.shown) grid.contentY = grid.hourH * Math.max(0, new Date().getHours() - 2) } }
                        Component.onCompleted: contentY = hourH * 7

                        Repeater {
                            model: 24
                            Item {
                                required property int index
                                y: index * grid.hourH
                                width: grid.width; height: grid.hourH
                                Text { width: 46; horizontalAlignment: Text.AlignRight; y: -7; visible: parent.index > 0; text: ShellState.clock24 ? String(parent.index).padStart(2, "0") + ":00" : ((parent.index % 12) || 12) + (parent.index < 12 ? " AM" : " PM"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 10 }
                                Rectangle { x: 54; width: parent.width - 54; height: 1; color: ShellState.s1 }
                            }
                        }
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
                                Rectangle { width: 1; height: parent.height; color: ShellState.s1 }
                                // Clique ou arraste no vazio: novo evento nesse horário
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.CrossCursor
                                    property real y0: -1
                                    function snap(y) { return Math.round(y / grid.hourH * 4) / 4 }    // 15 min
                                    onPressed: m => { y0 = snap(m.y - grid.hourH / 8); sel.visible = true; sel.y = y0 * grid.hourH; sel.height = grid.hourH }
                                    onPositionChanged: m => { if (y0 < 0) return; const y1 = Math.max(y0 + 0.25, snap(m.y)); sel.height = (y1 - y0) * grid.hourH }
                                    onReleased: {
                                        const h0 = sel.y / grid.hourH, h1 = h0 + sel.height / grid.hourH
                                        sel.visible = false; y0 = -1
                                        root.create(dayCol.dayStart + h0 * 36e5, dayCol.dayStart + h1 * 36e5)
                                    }
                                }
                                Rectangle { id: sel; visible: false; x: 3; width: parent.width - 6; radius: ShellState.rXs; color: Qt.rgba(ShellState.accent.r, ShellState.accent.g, ShellState.accent.b, 0.35); border.width: 1; border.color: ShellState.accent }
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
                                        radius: ShellState.rXs
                                        color: Qt.rgba(Qt.color(e.color).r, Qt.color(e.color).g, Qt.color(e.color).b, evA.containsMouse ? 0.45 : 0.3)
                                        Rectangle { width: 3; height: parent.height - 8; y: 4; x: 3; radius: 1.5; color: parent.e.color }
                                        Column {
                                            x: 11; y: 4
                                            width: parent.width - 15
                                            Text { width: parent.width; elide: Text.ElideRight; text: (parent.parent.e.source === "task" ? "󰄱 " : "") + root.nameOf(parent.parent.e); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
                                            Text { width: parent.width; elide: Text.ElideRight; visible: parent.parent.height > 38; text: root.hm(parent.parent.e.start) + " – " + root.hm(parent.parent.e.end) + (parent.parent.e.location && !ScreenShare.active ? "  ·  " + parent.parent.e.location : ""); color: Qt.rgba(1, 1, 1, 0.7); font.family: ShellState.uiFont; font.pixelSize: 11 }
                                        }
                                        Text { visible: parent.e.source === "orbe" && (parent.e.ref.repeat ?? "none") !== "none"; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4; text: "󰑖"; color: Qt.rgba(1, 1, 1, 0.6); font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                                        MouseArea { id: evA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selected = parent.e }
                                    }
                                }
                                Rectangle {
                                    visible: root.sameDay(dayCol.d, new Date(root.nowTick))
                                    y: (root.nowTick - dayCol.dayStart) / 36e5 * grid.hourH
                                    width: parent.width; height: 2
                                    color: ShellState.red
                                    Rectangle { x: -4; y: -3; width: 8; height: 8; radius: 4; color: ShellState.red }
                                }
                            }
                        }
                    }
                }

                // ============ Mês ============
                ColumnLayout {
                    visible: root.view === "month" && !root.query
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 6
                    Row {
                        Layout.preferredWidth: 0
                        Repeater {
                            model: 7
                            Text { required property int index; width: monthGrid.width / 7; horizontalAlignment: Text.AlignHCenter; text: root.addDays(root.weekStart(new Date()), index).toLocaleDateString(I18n.locale, "ddd"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                        }
                    }
                    Grid {
                        id: monthGrid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 0
                        Layout.preferredHeight: 0
                        columns: 7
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
                                width: monthGrid.width / 7; height: monthGrid.height / 6
                                color: cellA.containsMouse ? ShellState.s0 : "transparent"
                                border.width: 1; border.color: ShellState.s1
                                MouseArea {
                                    id: cellA; anchors.fill: parent; hoverEnabled: true
                                    onDoubleClicked: { const s = new Date(cell.d); s.setHours(9); root.create(s.getTime(), s.getTime() + 3600000) }
                                }
                                Rectangle {
                                    x: 6; y: 5; width: 24; height: 24; radius: 12
                                    color: cell.isToday ? "#ff453a" : dnA.containsMouse ? Qt.alpha(ShellState.fg, 0.08) : "transparent"
                                    Text { anchors.centerIn: parent; text: cell.d.getDate(); color: cell.isToday ? "#ffffff" : cell.inMonth ? ShellState.fg : ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: cell.isToday }
                                    MouseArea { id: dnA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.view = "day"; root.goTo(cell.d) } }
                                }
                                // Célula baixa (janela pequena): só a quantidade ao lado do número
                                Text {
                                    visible: cell.height < 54 && cell.evs.length > 0
                                    x: 34; y: 9
                                    text: "· " + cell.evs.length
                                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11
                                }
                                Column {
                                    visible: cell.height >= 54
                                    x: 4; y: 32; width: parent.width - 8; spacing: 2
                                    Repeater {
                                        model: cell.evs.slice(0, cell.evs.length > cell.fit ? Math.max(0, cell.fit - 1) : cell.fit)
                                        Chip { required property var modelData; ev: modelData; width: parent.width; compact: true }
                                    }
                                    Text {
                                        visible: cell.evs.length > cell.fit
                                        leftPadding: 6
                                        text: "+" + (cell.evs.length - Math.max(0, cell.fit - 1)) + " " + I18n.t("mais")
                                        color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.view = "day"; root.goTo(cell.d) } }
                                    }
                                }
                            }
                        }
                    }
                }

                // ============ Lista / busca ============
                ListView {
                    visible: root.view === "list" || root.query !== ""
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    boundsBehavior: Flickable.StopAtBounds
                    model: {
                        const src = root.query ? root.found : root.all.filter(e => e.end > root.rangeStart.getTime() && e.start < root.rangeEnd.getTime())
                        const out = [], idx = {}
                        for (const e of src.slice().sort((x, y) => x.start - y.start)) {
                            const d = root.sod(new Date(Math.max(e.start, root.query ? e.start : root.rangeStart.getTime())))
                            const k = d.getTime()
                            if (!(k in idx)) { idx[k] = out.length; out.push({ d: d, evs: [] }) }
                            out[idx[k]].evs.push(e)
                        }
                        return out
                    }
                    delegate: Column {
                        required property var modelData
                        width: ListView.view.width
                        spacing: 4
                        topPadding: 8
                        Text {
                            text: { const t = modelData.d.toLocaleDateString(I18n.locale, "dddd, d MMMM"); return t.charAt(0).toUpperCase() + t.slice(1) }
                            color: root.sameDay(modelData.d, new Date()) ? ShellState.accent : ShellState.textDim
                            font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true; bottomPadding: 2
                        }
                        Repeater {
                            model: modelData.evs
                            Rectangle {
                                required property var modelData
                                width: parent.width; height: 52; radius: ShellState.rMd
                                color: lA.containsMouse ? ShellState.s1 : ShellState.s0
                                Rectangle { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 4; height: 30; radius: 2; color: parent.modelData.color }
                                Column {
                                    x: 28; anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 170
                                    Text { width: parent.width; elide: Text.ElideRight; text: root.nameOf(parent.parent.modelData); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        readonly property var e: parent.parent.modelData
                                        visible: text !== ""
                                        text: [e.source === "google" ? (root.calNames[e.cal ?? 0] ?? "Google") : e.source === "orbe" ? "Orbe" : e.source === "task" ? I18n.t("Tarefa") : I18n.t("Feriado"),
                                               ScreenShare.active ? "" : (e.location ?? "")].filter(x => x).join("  ·  ")
                                        color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11
                                    }
                                }
                                Text {
                                    anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                    text: parent.modelData.allDay ? I18n.t("Dia todo") : root.hm(parent.modelData.start) + " – " + root.hm(parent.modelData.end)
                                    color: ShellState.fgSoft; font.family: ShellState.uiFont; font.pixelSize: 12
                                }
                                MouseArea { id: lA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selected = parent.modelData }
                            }
                        }
                    }
                    Text { anchors.centerIn: parent; visible: parent.count === 0 && !root.loading; text: root.query ? I18n.t("Nada encontrado") : I18n.t("Nada neste período"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 14 }
                }
            }
        }

        // ================= Detalhes do evento =================
        Rectangle {
            anchors.fill: parent
            visible: root.selected !== null
            color: "#aa000000"
            MouseArea { anchors.fill: parent; onClicked: root.selected = null }
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(480, parent.width - 40)
                height: dCol.implicitHeight + 44
                radius: ShellState.rXl
                color: ShellState.s1
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    id: dCol
                    readonly property var e: root.selected
                    x: 22; y: 22
                    width: parent.width - 44
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        Rectangle { implicitWidth: 12; implicitHeight: 12; radius: 6; color: dCol.e?.color ?? "transparent" }
                        Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: dCol.e ? root.nameOf(dCol.e) : ""; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 20; font.bold: true }
                    }
                    Text {
                        text: !dCol.e ? "" : (() => { const t = new Date(dCol.e.start).toLocaleDateString(I18n.locale, "dddd, d MMMM"); return t.charAt(0).toUpperCase() + t.slice(1) })()
                              + (dCol.e.allDay ? "" : "  ·  " + root.hm(dCol.e.start) + " – " + root.hm(dCol.e.end))
                        color: ShellState.fgSoft; font.family: ShellState.uiFont; font.pixelSize: 13
                    }
                    Text {
                        visible: !!dCol.e
                        text: !dCol.e ? "" : dCol.e.source === "google" ? "󰃭  " + (root.calNames[dCol.e.cal ?? 0] ?? "Google") + " (Google)"
                            : dCol.e.source === "orbe" ? "󰃭  Orbe" + ({ daily: "  ·  " + I18n.t("todo dia"), weekdays: "  ·  " + I18n.t("dias úteis"), weekly: "  ·  " + I18n.t("toda semana"), monthly: "  ·  " + I18n.t("todo mês"), yearly: "  ·  " + I18n.t("todo ano") })[dCol.e.ref.repeat] ?? ""
                            : dCol.e.source === "task" ? "󰄱  " + I18n.t("Tarefa do Orbe Tarefas") : "󰃭  " + I18n.t("Feriado nacional")
                        color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                    }
                    Text { Layout.fillWidth: true; visible: !ScreenShare.active && (dCol.e?.location ?? "") !== ""; wrapMode: Text.WordWrap; text: "󰍎  " + (dCol.e?.location ?? ""); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                    Text { Layout.fillWidth: true; visible: !ScreenShare.active && (dCol.e?.desc ?? "") !== ""; wrapMode: Text.WordWrap; maximumLineCount: 8; elide: Text.ElideRight; text: dCol.e?.desc ?? ""; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                    Flow {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        spacing: 8
                        layoutDirection: Qt.RightToLeft
                        Rectangle {
                            visible: (dCol.e?.link ?? "") !== ""
                            width: joinT.implicitWidth + 28; height: 28; radius: 8
                            color: joinA.containsMouse ? Qt.darker(ShellState.green, 1.15) : ShellState.green
                            Text { id: joinT; anchors.centerIn: parent; text: I18n.t("Entrar"); color: "#000000"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
                            MouseArea { id: joinA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Info.openLink(root.selected.link); root.selected = null } }
                        }
                        Tab { visible: dCol.e?.source === "orbe"; text: I18n.t("Editar"); selected: true; onClicked: { const e = root.selected; root.selected = null; editor.open(Object.assign({}, e.ref)) } }
                        Tab { visible: dCol.e?.source === "orbe"; text: I18n.t("Duplicar"); onClicked: { const r = root.selected.ref; root.selected = null; editor.open(Object.assign({}, r, { id: 0, title: r.title })) } }
                        Tab { visible: dCol.e?.source === "orbe" && (dCol.e?.ref?.repeat ?? "none") !== "none"; text: I18n.t("Apagar só esta"); onClicked: { root.removeEvent(root.selected.ref, true, root.selected.start); root.selected = null } }
                        Tab { visible: dCol.e?.source === "orbe"; text: (dCol.e?.ref?.repeat ?? "none") !== "none" ? I18n.t("Apagar todas") : I18n.t("Apagar"); onClicked: { root.removeEvent(root.selected.ref, false); root.selected = null } }
                        Tab { visible: dCol.e?.source === "google"; text: I18n.t("Abrir no Google Agenda"); onClicked: { ShellState.launch(["xdg-open", "https://calendar.google.com/calendar/r/day/" + new Date(root.selected.start).toLocaleDateString(Qt.locale("C"), "yyyy/M/d")]); root.selected = null } }
                        Tab { visible: dCol.e?.source === "task"; text: I18n.t("Abrir em Tarefas"); onClicked: { Quickshell.execDetached(["qs", "ipc", "call", "tasks", "view", "all"]); root.selected = null } }
                    }
                }
            }
        }

        // ================= Editor do evento =================
        Rectangle {
            id: editor
            property var ev: null
            anchors.fill: parent
            visible: false
            color: "#aa000000"
            function open(e) {
                const s = new Date(e.start), en = new Date(e.end)
                ev = e
                titleIn.text = e.title
                dateIn.text = s.toLocaleDateString(Qt.locale("C"), "dd/MM/yyyy")
                startIn.text = s.toLocaleTimeString(Qt.locale("C"), "HH:mm")
                endIn.text = en.toLocaleTimeString(Qt.locale("C"), "HH:mm")
                allDayOn = e.allDay
                repeat = e.repeat || "none"
                remind = e.remind ?? 10
                color_ = e.color || root.palette[0]
                locIn.text = e.location || ""
                linkIn.text = e.link || ""
                descIn.text = e.desc || ""
                error = ""
                visible = true
                titleIn.forceActiveFocus()
            }
            property bool allDayOn: false
            property string repeat: "none"
            property int remind: 10
            property string color_: root.palette[0]
            property string error: ""
            function save() {
                const t = titleIn.text.trim()
                if (!t) { error = I18n.t("Dê um nome ao evento"); return }
                const d = root.parseDate(dateIn.text)
                if (!d) { error = I18n.t("Data inválida (use 15/10/2026, amanhã, sexta…)"); return }
                let s, e
                if (allDayOn) { s = d.getTime(); e = root.addDays(d, 1).getTime() }
                else {
                    const a = root.parseTime(startIn.text), b = root.parseTime(endIn.text)
                    if (!a) { error = I18n.t("Hora de início inválida"); return }
                    const sd = new Date(d); sd.setHours(a[0], a[1], 0, 0)
                    let ed = new Date(d)
                    if (b) ed.setHours(b[0], b[1], 0, 0); else ed = new Date(sd.getTime() + 3600000)
                    if (ed <= sd) ed = new Date(sd.getTime() + 3600000)
                    s = sd.getTime(); e = ed.getTime()
                }
                // (numa série que repete, editar muda a série toda)
                const nev = Object.assign({}, ev, { id: ev.id || Date.now(), title: t, start: s, end: e, allDay: allDayOn, repeat: repeat, remind: remind,
                                                   color: color_, location: locIn.text.trim(), link: linkIn.text.trim(), desc: descIn.text, skip: ev.skip ?? [] })
                root.upsert(nev)
                visible = false
                root.say(ev.id ? I18n.t("Evento salvo") : I18n.t("Evento criado"))
            }
            MouseArea { anchors.fill: parent; onClicked: editor.visible = false }
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(520, parent.width - 40)
                height: Math.min(parent.height - 40, eCol.implicitHeight + 40)
                radius: ShellState.rXl; color: ShellState.s1
                MouseArea { anchors.fill: parent }
                Flickable {
                    anchors.fill: parent; anchors.margins: 20
                    contentHeight: eCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ColumnLayout {
                        id: eCol
                        width: parent.width
                        spacing: 10
                        Field { id: titleIn; Layout.fillWidth: true; big: true; hint: I18n.t("Nome do evento"); onAccepted: editor.save() }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Field { id: dateIn; Layout.fillWidth: true; hint: "15/10/2026"; onAccepted: editor.save() }
                            Field { id: startIn; visible: !editor.allDayOn; Layout.preferredWidth: 80; hint: "15:00"; onAccepted: editor.save() }
                            Text { visible: !editor.allDayOn; text: "–"; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 14 }
                            Field { id: endIn; visible: !editor.allDayOn; Layout.preferredWidth: 80; hint: "16:00"; onAccepted: editor.save() }
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Pill { text: I18n.t("Dia todo"); selected: editor.allDayOn; onClicked: editor.allDayOn = !editor.allDayOn }
                        }
                        Text { text: I18n.t("Repetir"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: [["none", I18n.t("Não")], ["daily", I18n.t("Todo dia")], ["weekdays", I18n.t("Dias úteis")], ["weekly", I18n.t("Toda semana")], ["monthly", I18n.t("Todo mês")], ["yearly", I18n.t("Todo ano")]]
                                Pill { required property var modelData; text: modelData[1]; selected: editor.repeat === modelData[0]; onClicked: editor.repeat = modelData[0] }
                            }
                        }
                        Text { text: I18n.t("Avisar na ilha"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: [[-1, I18n.t("Não")], [0, I18n.t("Na hora")], [5, "5 min"], [10, "10 min"], [30, "30 min"], [60, "1 h"], [1440, I18n.t("1 dia")]]
                                Pill { required property var modelData; text: modelData[1]; selected: editor.remind === modelData[0]; onClicked: editor.remind = modelData[0] }
                            }
                        }
                        Text { text: I18n.t("Cor"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                        Row {
                            spacing: 8
                            Repeater {
                                model: root.palette
                                Rectangle {
                                    required property string modelData
                                    width: 24; height: 24; radius: 12
                                    color: modelData
                                    border.width: editor.color_ === modelData ? 3 : 0; border.color: ShellState.fg
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: editor.color_ = parent.modelData }
                                }
                            }
                        }
                        Field { id: locIn; Layout.fillWidth: true; hint: I18n.t("Local") }
                        Field { id: linkIn; Layout.fillWidth: true; hint: I18n.t("Link da reunião (Meet, Zoom…)") }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Math.max(70, descIn.contentHeight + 22); radius: ShellState.rMd; color: ShellState.s2
                            TextEdit {
                                id: descIn
                                anchors.fill: parent; anchors.margins: 11
                                wrapMode: TextEdit.Wrap
                                color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                                Text { visible: !descIn.text; text: I18n.t("Anotações"); color: ShellState.textFaint; font: descIn.font }
                            }
                        }
                        Text { visible: editor.error !== ""; text: editor.error; color: ShellState.red; font.family: ShellState.uiFont; font.pixelSize: 12 }
                        RowLayout {
                            Layout.fillWidth: true
                            Item { Layout.fillWidth: true }
                            Tab { text: I18n.t("Cancelar"); onClicked: editor.visible = false }
                            Tab { text: I18n.t("Salvar"); selected: true; onClicked: editor.save() }
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: root.toast !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            width: toastT.implicitWidth + 32; height: 28; radius: 8
            color: ShellState.s2; z: 30
            Text { id: toastT; anchors.centerIn: parent; text: root.toast; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        }
    }

    component Chip: Rectangle {
        id: chip
        property var ev
        property bool compact: false
        height: compact ? 18 : 22; radius: ShellState.rXs
        color: Qt.rgba(Qt.color(ev.color).r, Qt.color(ev.color).g, Qt.color(ev.color).b, chipA.containsMouse ? 0.5 : 0.3)
        Text {
            x: 6; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 10
            elide: Text.ElideRight
            text: (chip.ev.source === "task" ? "󰄱 " : "") + (chip.ev.allDay ? "" : root.hm(chip.ev.start) + " ") + root.nameOf(chip.ev)
            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: chip.compact ? 10 : 11
        }
        MouseArea { id: chipA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selected = chip.ev }
    }
    component Small: Rectangle {
        id: sm
        property string glyph
        signal clicked()
        implicitWidth: 32; implicitHeight: 32; radius: 16
        color: smA.containsMouse ? ShellState.s4 : ShellState.s1
        Text { anchors.centerIn: parent; text: sm.glyph; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
        MouseArea { id: smA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sm.clicked() }
    }
    component Tab: Rectangle {
        id: tb
        property string text
        property bool selected: false
        signal clicked()
        implicitWidth: tbT.implicitWidth + 26; implicitHeight: 28; radius: 8
        width: implicitWidth; height: implicitHeight
        color: selected ? ShellState.accent : tbA.containsMouse ? Qt.alpha(ShellState.fg, 0.12) : Qt.alpha(ShellState.fg, 0.07)
        Text { id: tbT; anchors.centerIn: parent; text: tb.text; color: tb.selected ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: tb.selected }
        MouseArea { id: tbA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tb.clicked() }
    }
    component Pill: Rectangle {
        id: pl
        property string text
        property bool selected: false
        signal clicked()
        width: plT.implicitWidth + 22; height: 28; radius: 8
        color: selected ? ShellState.accent : plA.containsMouse ? Qt.alpha(ShellState.fg, 0.12) : Qt.alpha(ShellState.fg, 0.07)
        Text { id: plT; anchors.centerIn: parent; text: pl.text; color: pl.selected ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: pl.selected }
        MouseArea { id: plA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pl.clicked() }
    }
    component Field: Rectangle {
        id: fd
        property alias text: fIn.text
        property string hint
        property bool big: false
        signal accepted()
        function forceActiveFocus() { fIn.forceActiveFocus() }
        implicitHeight: big ? 46 : 38; radius: ShellState.rMd
        color: ShellState.s2
        TextInput {
            id: fIn
            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: fd.big ? 17 : 13; font.bold: fd.big
            clip: true
            onAccepted: fd.accepted()
            Text { anchors.verticalCenter: parent.verticalCenter; visible: !fIn.text; text: fd.hint; color: ShellState.textFaint; font: fIn.font }
        }
    }
}
