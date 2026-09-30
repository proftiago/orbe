// Tempo de uso (como o do iPhone): quanto tempo cada app ficou em foco, por
// dia e por hora, e quantas vezes você desbloqueou. Só conta com você mexendo
// (2 min sem teclado/mouse param a contagem, exceto vídeo tocando) e com a
// tela desbloqueada. Um arquivo por dia em ~/.local/share/orbe/usage
// (guarda 60 dias). Toda sexta à tarde, a ilha mostra o resumo da semana.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Singleton {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/.local/share/orbe/usage"
    function key(d) { return d.toLocaleDateString(Qt.locale("C"), "yyyy-MM-dd") }
    function emptyDay(k) { return { date: k, apps: {}, hours: Array(24).fill(0), unlocks: 0 } }

    property var today: emptyDay(key(new Date()))
    property var history: ({})          // dias anteriores: "yyyy-MM-dd" → dados
    property bool dirty: false
    property bool loaded: false

    // ---------- Contagem ----------
    IdleMonitor { id: idle; timeout: 120; respectInhibitors: true }
    readonly property var active: ToplevelManager.activeToplevel
    readonly property int step: 5
    Timer {
        interval: root.step * 1000; repeat: true
        running: root.loaded
        onTriggered: {
            const now = new Date(), k = root.key(now)
            if (root.today.date !== k) root.rollover(k)
            if (idle.isIdle || ShellState.locked || !root.active) return
            const id = root.active.appId || "?"
            const t = root.today
            t.apps[id] = (t.apps[id] || 0) + root.step
            t.hours[now.getHours()] += root.step
            root.today = Object.assign({}, t)
            root.dirty = true
        }
    }
    function unlocked() {
        const t = today
        t.unlocks = (t.unlocks || 0) + 1
        today = Object.assign({}, t)
        dirty = true
    }
    function rollover(k) {
        save()
        const h = Object.assign({}, history)
        h[today.date] = today
        history = h
        today = emptyDay(k)
    }

    // ---------- Arquivos ----------
    FileView { id: todayFile; path: root.dir + "/" + root.today.date + ".json"; printErrors: false }
    function save() {
        if (!dirty) return
        todayFile.setText(JSON.stringify(today))
        dirty = false
    }
    Timer { interval: 60000; repeat: true; running: true; onTriggered: root.save() }

    // Na abertura: os últimos 60 dias (e apaga os mais antigos)
    Process {
        running: true
        command: ["sh", "-c", `mkdir -p "$1" && cd "$1" &&
            ls -1 *.json 2>/dev/null | sort | head -n -60 | xargs -r rm -f
            for f in $(ls -1 *.json 2>/dev/null | sort); do printf '%s\\t' "\${f%.json}"; tr -d '\\n' < "$f"; echo; done`,
            "sh", root.dir]
        stdout: StdioCollector {
            onStreamFinished: {
                const h = {}
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t")
                    if (tab < 0) continue
                    try { h[line.slice(0, tab)] = JSON.parse(line.slice(tab + 1)) } catch (e) {}
                }
                const k = root.key(new Date())
                if (h[k]) { root.today = Object.assign(root.emptyDay(k), h[k]); delete h[k] }
                root.history = h
                root.loaded = true
            }
        }
    }

    // ---------- Consultas (para a página e o resumo) ----------
    function day(k) { return k === today.date ? today : (history[k] ?? emptyDay(k)) }
    function total(d) { return Object.values(d.apps || {}).reduce((a, b) => a + b, 0) }
    // Segunda-feira da semana de `d`
    function monday(d) {
        const m = new Date(d.getFullYear(), d.getMonth(), d.getDate())
        m.setDate(m.getDate() - ((m.getDay() + 6) % 7))
        return m
    }
    function weekDays(d) {
        const m = monday(d), out = []
        for (let i = 0; i < 7; i++) { const x = new Date(m); x.setDate(m.getDate() + i); out.push(key(x)) }
        return out
    }
    // Soma apps de vários dias → [{ id, secs }] do maior para o menor
    function ranking(keys) {
        const sum = {}
        for (const k of keys) for (const [id, s] of Object.entries(day(k).apps || {})) sum[id] = (sum[id] || 0) + s
        return Object.entries(sum).map(([id, secs]) => ({ id: id, secs: secs })).sort((a, b) => b.secs - a.secs)
    }
    function appName(id) {
        if (id === "org.quickshell") return "Orbe"          // Configurações, Arquivos…
        const e = DesktopEntries.heuristicLookup(id)
        return e?.name ?? (id === "?" ? I18n.t("Outros") : id)
    }
    function appIcon(id) {
        if (id === "org.quickshell") return Quickshell.iconPath("orbe-settings", "application-x-executable")
        const e = DesktopEntries.heuristicLookup(id)
        return Quickshell.iconPath(e?.icon ?? id.toLowerCase(), "application-x-executable")
    }
    function fmt(secs) {
        const m = Math.round(secs / 60), h = Math.floor(m / 60)
        return h > 0 ? h + " h " + (m % 60) + " min" : m + " min"
    }

    // ---------- Resumo da semana (sexta a partir das 17h) ----------
    FileView { id: weeklyFile; path: Quickshell.statePath("weekly.json"); blockLoading: true; printErrors: false }
    Timer {
        interval: 5 * 60000; repeat: true; running: root.loaded; triggeredOnStart: true
        onTriggered: {
            const now = new Date()
            if (now.getDay() !== 5 || now.getHours() < 17) return
            const wk = root.key(root.monday(now))
            let last = ""
            try { last = JSON.parse(weeklyFile.text() || "{}").week ?? "" } catch (e) {}
            if (last === wk) return
            weeklyFile.setText(JSON.stringify({ week: wk }))
            root.showWeekly()
        }
    }
    function showWeekly() {
        const now = new Date()
        const days = weekDays(now).filter(k => k <= key(now))
        const secs = days.reduce((a, k) => a + total(day(k)), 0)
        const top = ranking(days)[0]
        const m = monday(now).getTime()
        const events = Info.events.filter(e => !e.allDay && e.start >= m && e.start <= now.getTime()).length
        Island.show("weekly", { secs: secs, top: top ? appName(top.id) : "", events: events }, 9000)
    }

    IpcHandler {
        target: "screentime"
        function weekly(): void { root.showWeekly() }
        function flush(): void { root.dirty = true; root.save() }
        // Diagnóstico: app em foco, parado?, total de hoje
        function status(): string {
            return "app=" + (root.active?.appId ?? "nenhum") + " parado=" + idle.isIdle + " bloqueado=" + ShellState.locked
                + " carregado=" + root.loaded + " hoje=" + root.fmt(root.total(root.today)) + " desbloqueios=" + (root.today.unlocks || 0)
        }
    }
}
