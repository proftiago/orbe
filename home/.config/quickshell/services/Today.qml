// O dia de hoje num lugar só, para o resumo da manhã (today/Morning.qml) e os
// widgets da área de trabalho (today/Widgets.qml): compromissos e aulas de
// hoje (Info), tarefas para hoje e atrasadas (Orbe Tarefas) e o mês das aulas
// (hypr/scripts/orbe-aulas: quantas aulas e quanto, se os valores estão no
// Orbe Aulas).
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property real now: Date.now()
    Timer { interval: 30000; running: true; repeat: true; onTriggered: root.now = Date.now() }

    // ---------- Compromissos ----------
    readonly property var events: { now; return Info.eventsOn(new Date()).filter(e => !e.allDay).sort((a, b) => a.start - b.start) }
    readonly property var upcoming: events.filter(e => e.end > now)
    function isClass(e) { return /^\s*aulas?\b/i.test(e.title) }
    readonly property int classesToday: events.filter(isClass).length

    // ---------- Tarefas ----------
    property var tasks: []
    FileView {
        path: Quickshell.env("HOME") + "/Documents/.orbe-tarefas.json"
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.tasks = JSON.parse(text() || "[]") } catch (e) { root.tasks = [] } }
    }
    readonly property var tasksToday: []   // Orbe Tarefas removido
    readonly property var tasksTodayOld: {
        const end = new Date(new Date(now).setHours(23, 59, 59, 999)).getTime()
        return tasks.filter(t => !t.done && t.due && t.due <= end).sort((a, b) => (b.prio ?? 0) - (a.prio ?? 0) || a.due - b.due)
    }
    function overdue(t) { return t.due < new Date(new Date(now).setHours(0, 0, 0, 0)).getTime() }

    // ---------- Mês das aulas ----------
    property var month: null              // { classes, done, total, students, priced }
    Process {
        id: monthProc
        command: [Paths.lib + "/orbe-aulas", "month"]
        stdout: StdioCollector { onStreamFinished: { try { root.month = JSON.parse(text) } catch (e) {} } }
    }
    function refresh() { if (!monthProc.running) monthProc.running = true }
    Timer { interval: 1800000; running: false; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }   // Orbe Aulas removido

    // ---------- Textos ----------
    function hello() { const h = new Date(now).getHours(); return h < 12 ? I18n.t("Bom dia") : h < 18 ? I18n.t("Boa tarde") : I18n.t("Boa noite") }
    function time(ms) { return new Date(ms).toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP") }
    function money(v) { return "R$ " + Number(v).toLocaleString(Qt.locale("pt_BR"), "f", 2) }
    // Nome do compromisso escondido quando a tela está sendo compartilhada
    function title(e) { return ScreenShare.active ? (isClass(e) ? I18n.t("Aula") : I18n.t("Compromisso")) : e.title }
}
