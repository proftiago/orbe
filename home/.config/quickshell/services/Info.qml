// Clima e agenda (hypr/scripts/orbe-info). O clima atualiza a cada 30 min e a
// agenda a cada 15. A ilha avisa:
// - 10 minutos antes de cada compromisso ("Aula Joana · em 10 min") e na hora
// - quando vai chover nas próximas horas (uma vez por chuva)
// - "Bom dia, Tiago · 24° · 3 compromissos hoje, o 1º às 8:00" na primeira
//   entrada do dia (login ou desbloqueio)
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-info"

    property var weather: null      // { city, temp, code, day, desc, max, min, rain }
    property var events: []         // [{ title, location, start, end, allDay }]
    property bool calendarConfigured: false

    function refresh() { weatherProc.running = true; calendarProc.running = true }

    // ---------- Saudação do dia ----------
    property string userName: ""
    Process {
        running: true
        command: ["sh", "-c", "getent passwd \"$USER\" | cut -d: -f5 | cut -d, -f1"]
        stdout: StdioCollector { onStreamFinished: root.userName = text.trim() || Quickshell.env("USER") }
    }
    FileView {
        id: greetFile
        path: Quickshell.statePath("greeting.json")
        blockLoading: true
        printErrors: false
    }
    function greet(force) {
        const now = new Date()
        const day = now.toLocaleDateString(Qt.locale("C"), "yyyy-MM-dd")
        let last = ""
        try { last = JSON.parse(greetFile.text() || "{}").day ?? "" } catch (e) {}
        if (!force && last === day) return
        greetFile.setText(JSON.stringify({ day: day }))
        const h = now.getHours()
        const upcoming = eventsOn(now).filter(e => !e.allDay && e.end > now.getTime())
        Island.show("greeting", {
            hello: h < 12 ? I18n.t("Bom dia") : h < 18 ? I18n.t("Boa tarde") : I18n.t("Boa noite"),
            name: userName.split(" ")[0],
            temp: weather?.temp,
            glyph: weather ? glyph(weather.code, weather.day) : "",
            count: upcoming.length,
            first: upcoming.length ? new Date(upcoming[0].start) : null
        }, 7000)
    }
    // Ao entrar na sessão: espera o clima e a agenda chegarem
    Timer { interval: 9000; running: true; onTriggered: root.greet(false) }

    Process {
        id: weatherProc
        command: [root.script, "weather"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const w = JSON.parse(text)
                    if (w.temp === undefined) return
                    root.weather = w
                    // Chuva chegando: avisa uma vez por horário
                    if (w.rain && root.rainWarned !== w.rain.time && !w.stale) {
                        root.rainWarned = w.rain.time
                        Island.show("rain", w.rain, 6000)
                    }
                } catch (e) {}
            }
        }
    }
    property string rainWarned: ""

    Process {
        id: calendarProc
        command: [root.script, "calendar"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const c = JSON.parse(text)
                    if (!c.events) return
                    root.events = c.events
                    root.calendarConfigured = c.configured !== false
                } catch (e) {}
            }
        }
    }

    Timer { interval: 4000; running: true; onTriggered: root.refresh() }
    Timer { interval: 30 * 60000; repeat: true; running: true; onTriggered: weatherProc.running = true }
    Timer { interval: 15 * 60000; repeat: true; running: true; onTriggered: calendarProc.running = true }

    // ---------- Compromissos de um dia ----------
    function eventsOn(date) {
        const a = new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime()
        const b = a + 864e5
        return events.filter(e => e.start < b && e.end > a)
    }
    function hasEvents(date) { return eventsOn(date).length > 0 }

    // ---------- Avisos na ilha ----------
    property var warned: ({})    // "início|título|tipo" → true
    Timer {
        interval: 30000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: {
            const now = Date.now()
            for (const e of root.events) {
                if (e.allDay) continue
                const mins = Math.round((e.start - now) / 60000)
                const key = e.start + "|" + e.title
                const left = Math.round((e.end - now) / 60000)
                if (mins <= 10 && mins > 1 && !root.warned[key + "|soon"]) {
                    root.mark(key + "|soon")
                    Island.show("event", { title: e.title, minutes: mins, link: e.link ?? "" }, 10000)
                    Island.play("message")
                } else if (mins <= 1 && mins >= -2 && !root.warned[key + "|now"]) {
                    root.mark(key + "|now")
                    Island.show("event", { title: e.title, minutes: 0, link: e.link ?? "" }, 10000)
                } else if (mins < 0 && left <= 5 && left > 0 && e.end - e.start > 15 * 60000 && !root.warned[key + "|end"]) {
                    // Aula acabando: aviso discreto, sem som
                    root.mark(key + "|end")
                    Island.show("event", { title: e.title, ending: left }, 6000)
                }
            }
        }
    }
    // Compromisso acontecendo agora (a contagem ao lado da hora)
    property real nowTick: Date.now()
    Timer { interval: 20000; repeat: true; running: true; onTriggered: root.nowTick = Date.now() }
    readonly property var current: events.find(e => !e.allDay && e.start <= nowTick && e.end > nowTick
                                                && e.end - e.start <= 4 * 3600000) ?? null
    readonly property int currentLeft: current ? Math.ceil((current.end - nowTick) / 60000) : 0
    function openLink(link) { if (link) ShellState.launch(["xdg-open", link]) }

    function mark(k) { const w = Object.assign({}, warned); w[k] = true; warned = w }

    // Glifo do clima (Nerd Font) pelo código WMO
    function glyph(code, day) {
        if (code === 0 || code === 1) return day ? "󰖙" : "󰖔"
        if (code === 2) return day ? "󰖕" : "󰼱"
        if (code === 3) return "󰖐"
        if (code === 45 || code === 48) return "󰖑"
        if (code >= 51 && code <= 67 || code >= 80 && code <= 82) return "󰖗"
        if (code >= 71 && code <= 77 || code === 85 || code === 86) return "󰖘"
        if (code >= 95) return "󰖓"
        return "󰖐"
    }

    IpcHandler {
        target: "info"
        function refresh(): void { root.refresh() }
        // qs ipc call info greet — mostra o resumo do dia de novo
        function greet(): void { root.greet(true) }
    }
}
