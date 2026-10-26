// Lembretes pela busca: "lembrar em 20 min de ligar para o Leo",
// "lembrar às 15h buscar o material", "lembrar amanhã às 9h pagar a conta"
// (também em inglês: "remind me in 20 min to …", "remind at 3pm …").
// Na hora, a ilha avisa com som (mesmo em Não perturbe) até um toque, e fica
// uma notificação na central.
// Ficam salvos: sobrevivem a reiniciar o computador.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var list: []                 // [{ id, text, at (ms) }]
    FileView {
        id: file
        path: Quickshell.statePath("reminders.json")
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: { try { list = JSON.parse(file.text() || "[]") } catch (e) {} }
    function save() { file.setText(JSON.stringify(list)) }

    function add(text, at, quiet) {
        const id = Date.now() + Math.floor(Math.random() * 1000)
        list = list.concat([{ id: id, text: text, at: at }]).sort((a, b) => a.at - b.at)
        save()
        if (!quiet) Island.show("reminder", { text: text, at: at, scheduled: true }, 3500)
        return id
    }
    function remove(id) { list = list.filter(r => r.id !== id); save() }

    // "lembrar em 20 min de X" → { text, at } (ou null se não for um lembrete)
    function parse(q) {
        const s = q.trim()
        const m = s.match(/^(?:lembrar|lembre-me|lembra|lembrete|remind(?: me)?)\s+(.*)$/i)
        if (!m) return null
        let rest = m[1], at = null
        const now = new Date()
        // Daqui a X min / h ("em 20 min", "daqui 1h30", "in 2 hours")
        let r = rest.match(/^(?:em|daqui(?: a)?|in)\s+(\d+)\s*(min(?:utos?)?|m|h(?:oras?|ours?|rs?)?)\s*(\d+)?\s*(?:min(?:utos?)?|m)?\s*(.*)$/i)
        if (r) {
            const n = parseInt(r[1]), unit = r[2].toLowerCase(), extra = parseInt(r[3] || "0")
            const mins = unit.startsWith("h") ? n * 60 + extra : n
            at = now.getTime() + mins * 60000
            rest = r[4]
        } else {
            // A uma hora ("às 15h", "as 9:30", "amanhã às 8h", "at 3pm", "tomorrow at 9")
            r = rest.match(/^(amanh[ãa]|tomorrow)?\s*(?:às|as|at|à)?\s*(\d{1,2})(?:[:h](\d{2}))?\s*(h|am|pm)?\b\s*(.*)$/i)
            if (!r || (!r[1] && !/^(às|as|at|à)\s/i.test(rest) && !r[4])) return null
            let h = parseInt(r[2]), mi = parseInt(r[3] || "0")
            const ap = (r[4] || "").toLowerCase()
            if (ap === "pm" && h < 12) h += 12
            if (ap === "am" && h === 12) h = 0
            if (h > 23 || mi > 59) return null
            const d = new Date(now)
            d.setHours(h, mi, 0, 0)
            if (r[1]) d.setDate(d.getDate() + 1)
            else if (d.getTime() <= now.getTime()) d.setDate(d.getDate() + 1)   // já passou: amanhã
            at = d.getTime()
            rest = r[5]
        }
        const text = rest.replace(/^(?:de|para|pra|que|to|about)\s+/i, "").trim()
        if (!text) return null
        return { text: text, at: at }
    }
    function when(at) {
        const d = new Date(at), today = new Date()
        const t = d.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
        return d.toDateString() === today.toDateString() ? t : I18n.t("amanhã") + " " + t
    }

    Timer {
        id: showLater
        property string text: ""
        interval: 700
        onTriggered: { Island.show("reminder", { text: text }, 0); Island.play("complete", true, "alarm") }
    }

    IpcHandler {
        target: "reminders"
        // qs ipc call reminders add "ligar para o Leo" 20   (minutos)
        function add(text: string, minutes: int): void { root.add(text, Date.now() + minutes * 60000) }
        function list(): string { return JSON.stringify(root.list) }
        function remove(id: string): void { root.remove(Number(id)) }
    }

    // Confere a cada 10 s (também pega os que venceram com o computador desligado)
    Timer {
        interval: 10000; repeat: true; running: root.list.length > 0; triggeredOnStart: true
        onTriggered: {
            const now = Date.now()
            const due = root.list.filter(r => r.at <= now)
            if (!due.length) return
            root.list = root.list.filter(r => r.at > now)
            root.save()
            // A notificação fica na central; a ilha mostra o lembrete logo depois
            // (senão o aviso da notificação toma o lugar) e fica até um toque
            for (const r of due)
                Quickshell.execDetached(["notify-send", "-a", "Orbe", "-i", "alarm-clock", I18n.t("Lembrete"), r.text])
            showLater.text = due[due.length - 1].text
            showLater.restart()
        }
    }

    // ---------- Cobrança do mês (Orbe Aulas) ----------
    // A partir das 9h do dia 1º, um aviso por mês: as aulas do mês que passou
    // estão prontas para cobrar. "Abrir" leva ao Orbe Aulas.
    FileView { id: billFile; path: Quickshell.statePath("billing-reminder.json"); blockLoading: true; printErrors: false }
    Timer {
        interval: 600000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: {
            const now = new Date()
            if (now.getHours() < 9) return
            const key = now.toLocaleDateString(Qt.locale("C"), "yyyy-MM")
            let last = ""
            try { last = JSON.parse(billFile.text() || "{}").month ?? "" } catch (e) {}
            if (last === key) return
            billFile.setText(JSON.stringify({ month: key }))
            if (last === "") return                       // primeira vez: só marca
            const prev = new Date(now.getFullYear(), now.getMonth() - 1, 1).toLocaleDateString(I18n.locale, "MMMM")
            Quickshell.execDetached(["sh", "-c", 'a=$(notify-send -a "Orbe Aulas" -i x-office-address-book -A open="$3" "$1" "$2"); [ "$a" = open ] && qs ipc call aulas toggle',
                "sh", I18n.t("Cobranças de") + " " + prev, I18n.t("As aulas do mês estão somadas no Orbe Aulas, prontas para enviar."), I18n.t("Abrir")])
        }
    }
}
