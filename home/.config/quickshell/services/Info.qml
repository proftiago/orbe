// Clima e agenda (hypr/scripts/orbe-info). O clima atualiza a cada 30 min e a
// agenda a cada 15. A ilha avisa:
// - 10 minutos antes de cada compromisso ("Aula Joana · em 10 min") e na hora
// - quando vai chover nas próximas horas (uma vez por chuva)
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
                if (mins <= 10 && mins > 1 && !root.warned[key + "|soon"]) {
                    root.mark(key + "|soon")
                    Island.show("event", { title: e.title, minutes: mins }, 8000)
                    Island.play("message")
                } else if (mins <= 1 && mins >= -2 && !root.warned[key + "|now"]) {
                    root.mark(key + "|now")
                    Island.show("event", { title: e.title, minutes: 0 }, 8000)
                }
            }
        }
    }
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
    }
}
