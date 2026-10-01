// Notas do Orbe (SUPER + N)
//
// Escrita: editor "ao vivo" (como Obsidian/Typora) — cada linha aparece
// formatada e só a linha em edição mostra o texto cru (Block.qml). Títulos,
// negrito, itálico, riscado, código, listas, citações, blocos de código,
// tabelas, imagens (Ctrl+V ou arrastar), checklists clicáveis, links entre
// notas ([[Nome]]), etiquetas (#prova), lembretes na linha ("@amanhã 9h"),
// corretor ortográfico (pt + en; clique direito sugere), ditado por voz
// (Whisper, no computador), seleção de várias linhas (arrastar ou Shift+↑↓),
// desfazer/refazer na nota toda (Ctrl+Z / Ctrl+Shift+Z) e recolher seções.
//
// Organização: busca (texto ou #etiqueta), pastas, fixadas, ícone por nota,
// ordem (recentes/nome/criação), modelos (Aula, Reunião…), nota do dia, nota
// do aluno durante a aula, notas no cofre, lixeira, histórico de versões,
// PDF, enviar ao celular, sumário e modo foco.
//
// Arquivos .md em ~/Documents/Notes (hypr/scripts/orbe-notes), no backup do Drive.
//   qs ipc call notes toggle | quick
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Scope {
    id: root

    property bool shown: false
    property var notes: []
    property var folders: []
    property var templates: []
    property var vault: ({ exists: false, open: false })
    property string folder: ""             // "" todas | "__pinned" | "__trash" | "__vault" | pasta
    property string query: ""
    property string sortBy: "recent"       // recent | name | created
    property string current: ""
    property int editIndex: -1
    property int pendingCursor: 0
    property var editor: null              // a linha em edição (TextEdit)
    property bool dirty: false
    property var codeMask: []
    property var tableMask: []
    property var hiddenMask: []
    property var folded: ({})              // "nível|texto" dos títulos recolhidos
    property bool focusMode: false
    // Janela estreita: a lista de notas vira um painel que abre pelo botão
    readonly property bool narrow: win.width < 800
    property bool listShown: false
    onNarrowChanged: listShown = false
    property bool outlineOn: false
    property bool menuOpen: moreMenu.visible || moveMenu.visible || iconMenu.visible || spellPop.visible || tplMenu.visible
    property string toast: ""
    property int words: 0
    property var trashItems: []
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-notes"
    readonly property string mono: "JetBrainsMono Nerd Font"
    readonly property var currentNote: notes.find(n => n.path === current) ?? null
    property alias blockList: blockList

    IpcHandler {
        target: "notes"
        function toggle(): void { root.shown ? root.close() : root.open() }
        function quick(): void { quickNote.toggle() }
        function focusMode(): void { root.focusMode = !root.focusMode }
        function outline(): void { root.outlineOn = !root.outlineOn }
        // Testes
        function openPath(path: string, line: int): void { root.shown = true; root.relist(); root.select(path, line); focusLater.restart() }
        function debug(): string {
            const e = root.editor
            return JSON.stringify({ edit: root.editIndex, selA: root.selA, selB: root.selB,
                                    cur: e ? [e.cursorRectangle.y, e.cursorRectangle.height, e.height, e.bottomPadding, e.cursorPosition, e.length] : null })
        }
    }

    // =================================================================
    // Abrir / fechar
    function open() {
        shown = true
        focusLater.restart()
        relist(() => {
            if (current) return
            const first = shownNotes[0]
            if (first && !first.title) select(first.path, 0)
            else newNote()
        })
        loadTemplates()
    }
    function close() {
        flush(); dropIfEmpty(); editIndex = -1; clearSel()
        shown = false; current = ""; blocks.clear()
        if (recorder.running || whisper.running) stopDictation()
    }
    function say(t) { toast = t; toastTimer.restart() }
    // A janela acabou de abrir: devolve o foco à linha em edição
    Timer { id: focusLater; interval: 200; onTriggered: if (root.editor) root.editor.forceActiveFocus() }
    Timer { id: toastTimer; interval: 2600; onTriggered: root.toast = "" }

    // =================================================================
    // Script (orbe-notes)
    Process {
        id: lister
        property var then: null
        command: [root.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text)
                    root.notes = d.notes; root.folders = d.folders; root.vault = d.vault
                } catch (e) {}
                if (lister.then) { const t = lister.then; lister.then = null; t() }
            }
        }
    }
    function relist(then) {
        if (then) lister.then = then
        if (!lister.running) lister.running = true
    }
    Timer { id: relistLater; interval: 1200; onTriggered: root.relist() }
    Connections { target: Privacy; function onVaultOpenChanged() { root.relist() } }

    // Fila de comandos: um de cada vez, cada um com a sua resposta
    property var queue: []
    Process {
        id: runner
        property var then: null
        stdout: StdioCollector {
            onStreamFinished: {
                const t = runner.then; runner.then = null
                if (t) t(text.trim())
                root.next()
            }
        }
    }
    function run(args, then) { queue = queue.concat([{ args: args, then: then ?? null }]); if (!runner.running) next() }
    function next() {
        if (runner.running || !queue.length) return
        const j = queue[0]; queue = queue.slice(1)
        runner.then = j.then
        runner.command = [script].concat(j.args)
        runner.running = true
    }

    function loadTemplates() { run(["templates"], r => { try { templates = JSON.parse(r) } catch (e) {} }) }
    function newNote(template) {
        flush(); dropIfEmpty()
        const f = folder.startsWith("__") ? "" : folder
        run(["new", f, template ?? "", lessonName], p => { select(p, template ? 1e9 : 0); relist() })
    }
    function openDaily() { flush(); dropIfEmpty(); run(["daily"], p => { current = ""; select(p, 1e9); relist() }) }

    // =================================================================
    // Lista
    function plain(s) { return (s ?? "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase() }
    // Título para ligar notas: sem as #etiquetas
    function bare(s) { return plain((s ?? "").replace(/(^|\s)#\S+/g, "").trim()) }
    readonly property var allTags: {
        const s = {}
        for (const n of notes) for (const t of n.tags) s[t] = (s[t] || 0) + 1
        return Object.keys(s).sort((a, b) => s[b] - s[a]).slice(0, 12)
    }
    readonly property var shownNotes: {
        const q = query.trim()
        let l = notes.filter(n =>
            (folder === "" ? !n.vault : folder === "__pinned" ? n.pinned : folder === "__vault" ? n.vault : n.folder === folder && !n.vault)
            && (!q || (q.startsWith("#") ? n.tags.some(t => plain(t) === plain(q.slice(1))) : plain(n.title + " " + n.text).includes(plain(q)))))
        if (sortBy === "name") l = l.slice().sort((a, b) => (b.pinned - a.pinned) || (a.title || "~").localeCompare(b.title || "~"))
        else if (sortBy === "created") l = l.slice().sort((a, b) => (b.pinned - a.pinned) || b.created - a.created)
        return l
    }
    function loadTrash() { run(["trash"], r => { try { trashItems = JSON.parse(r) } catch (e) {} }) }
    function untrash(id) { run(["untrash", id], p => { folder = ""; relist(() => { current = ""; select(p) }); say(I18n.t("Nota restaurada")) }) }

    // =================================================================
    // Nota aberta
    ListModel { id: blocks }
    FileView {
        id: noteFile
        path: root.current || Quickshell.statePath("notes-none")
        blockLoading: true
        printErrors: false
    }
    function select(p, line) {
        if (narrow) listShown = false
        if (p !== current) {
            flush(); dropIfEmpty()
            editIndex = -1; clearSel()
            current = p
            setText(noteFile.text().replace(/\n$/, ""))
            undoStack = []; redoStack = []; lastSnap = textOf()
            folded = ({}); updateMasks()
        }
        if (line !== undefined && line >= 0) edit(Math.min(line, blocks.count - 1), 1e9)
        else if (blocks.count === 1 && blocks.get(0).t === "") edit(0, 0)
    }
    function setText(text) {
        blocks.clear()
        for (const l of text.split("\n")) blocks.append({ t: l })
        if (blocks.count === 0) blocks.append({ t: "" })
        updateMasks()
        countWords()
    }
    function textOf() {
        const out = []
        for (let i = 0; i < blocks.count; i++) out.push(blocks.get(i).t)
        return out.join("\n")
    }
    Timer { id: saveLater; interval: 600; onTriggered: root.flush() }
    function changed() { dirty = true; saveLater.restart(); relistLater.restart(); snapLater.restart(); wordsLater.restart() }
    function flush() {
        if (!dirty || !current) return
        noteFile.setText(textOf() + "\n")
        dirty = false
        Quickshell.execDetached([script, "snapshot", current])     // histórico (no máximo 1 a cada 10 min)
    }
    function dropIfEmpty() {
        if (current && textOf().trim() === "") Quickshell.execDetached(["rm", "-f", current])
    }
    Timer { id: wordsLater; interval: 800; onTriggered: root.countWords() }
    function countWords() { words = textOf().split(/\s+/).filter(w => /[\wÀ-ÿ]/.test(w)).length }

    function removeNote() {
        if (!current) return
        Quickshell.execDetached(["gio", "trash", current])
        current = ""; blocks.clear(); dirty = false; editIndex = -1
        say(I18n.t("Na lixeira — dá para restaurar"))
        relist(() => { if (shownNotes.length) select(shownNotes[0].path); else newNote() })
    }
    function togglePin() { if (current) { flush(); run(["pin", current], () => relist()) } }
    function moveTo(f) { if (current) { flush(); run(["move", current, f], p => { current = p; relist() }) } }
    function setIcon(e) { if (current) run(["icon", current, e], () => relist()) }
    function lockNote() {
        if (!current) return
        if (!vault.exists || !vault.open) { Privacy.openVault(); say(I18n.t("Abra o cofre e tente de novo")); return }
        flush()
        run([currentNote?.vault ? "unlock" : "lock", current], p => {
            if (!p) return
            current = p; relist()
            say(currentNote?.vault ? I18n.t("Nota fora do cofre") : I18n.t("Nota trancada no cofre"))
        })
    }
    function exportPdf(then) {
        if (!current) return
        flush()
        say(I18n.t("Gerando o PDF…"))
        run(["pdf", current], p => {
            if (!p) { say(I18n.t("Não deu para gerar o PDF")); return }
            if (then) then(p)
            else { say(I18n.t("PDF salvo em Documentos/PDF")); Quickshell.execDetached(["qs", "ipc", "call", "files", "open", p.replace(/\/[^\/]*$/, "")]) }
        })
    }
    function sendToPhone() {
        if (!Devices.connected) { say(I18n.t("Celular não conectado (KDE Connect)")); return }
        exportPdf(p => { Devices.share([p]); say(I18n.t("Enviado para") + " " + Devices.phone.name) })
    }

    // Histórico
    property var versions: []
    function loadVersions() { flush(); run(["versions", current], r => { try { versions = JSON.parse(r) } catch (e) { versions = [] } }) }
    function restoreVersion(f) {
        const p = current
        run(["restore-version", p, f], () => { current = ""; select(p); historyPanel.visible = false; say(I18n.t("Versão restaurada")) })
    }

    // =================================================================
    // Máscaras: código, tabelas e linhas recolhidas
    function updateMasks() {
        const code = [], table = [], hide = []
        let inside = false
        let hideUntil = 0            // esconde enquanto o título for de nível maior que este
        for (let i = 0; i < blocks.count; i++) {
            const t = blocks.get(i).t
            const fence = t.trim().startsWith("```")
            code.push(inside || fence)
            if (fence) inside = !inside
            const isTable = !code[i] && /^\s*\|.*\|\s*$/.test(t)
            const nextT = i + 1 < blocks.count ? blocks.get(i + 1).t : ""
            table.push(!isTable ? "" : /^\s*\|[\s:|-]+\|\s*$/.test(t) && t.includes("-") ? "sep" : /^\s*\|[\s:|-]+\|\s*$/.test(nextT) && nextT.includes("-") ? "head" : "row")
            const h = !code[i] ? t.match(/^(#{1,3})\s+(.*)$/) : null
            if (hideUntil && (!h || h[1].length > hideUntil)) { hide.push(true); continue }
            hideUntil = 0
            hide.push(false)
            if (h && folded[h[1].length + "|" + h[2]]) hideUntil = h[1].length
        }
        codeMask = code; tableMask = table; hiddenMask = hide
    }
    function isFolded(i) {
        const b = i >= 0 && i < blocks.count ? blocks.get(i) : null
        const h = b && b.t !== undefined ? b.t.match(/^(#{1,3})\s+(.*)$/) : null
        return !!h && !!folded[h[1].length + "|" + h[2]]
    }
    function foldToggle(i) {
        const h = blocks.get(i).t.match(/^(#{1,3})\s+(.*)$/)
        if (!h) return
        const f = Object.assign({}, folded)
        const k = h[1].length + "|" + h[2]
        if (f[k]) delete f[k]; else f[k] = true
        folded = f
        editIndex = -1
        updateMasks()
    }

    // =================================================================
    // Edição
    function edit(i, cursor) {
        clearSel()
        if (hiddenMask[i]) { folded = ({}); updateMasks() }
        pendingCursor = cursor
        editIndex = i
        blockList.positionViewAtIndex(i, ListView.Contain)
    }
    // Saiu de uma linha: confere se ela marcou um lembrete ("@amanhã 9h")
    property int lastEdit: -1
    onEditIndexChanged: {
        if (lastEdit >= 0 && lastEdit !== editIndex) lineLeft(lastEdit)
        lastEdit = editIndex
        if (editIndex < 0) keyCatcher.forceActiveFocus()
    }
    function edited(i, text) {
        if (text.includes("\n")) {
            checkpoint()
            const parts = text.split("\n")
            blocks.setProperty(i, "t", parts[0])
            for (let k = 1; k < parts.length; k++) blocks.insert(i + k, { t: parts[k] })
            updateMasks()
            edit(i + parts.length - 1, parts[parts.length - 1].length)
        } else {
            const was = blocks.get(i).t
            blocks.setProperty(i, "t", text)
            if (/^\s*(```|\||#)/.test(was) || /^\s*(```|\||#)/.test(text)) updateMasks()
        }
        changed()
    }
    readonly property var listRe: /^(\s*)(- \[[ xX]\] |[-*] |(\d+)\. |> )/
    function keyIn(e, ed, i) {
        const ctrl = e.modifiers & Qt.ControlModifier
        const shift = e.modifiers & Qt.ShiftModifier
        const pos = ed.cursorPosition
        if (ctrl && e.key === Qt.Key_Z) { e.accepted = true; shift ? redo() : undo(); return }
        if (ctrl && e.key === Qt.Key_Y) { e.accepted = true; redo(); return }
        if (ctrl && e.key === Qt.Key_A && (ed.selectedText === ed.text || ed.text === "")) { e.accepted = true; selectAll(); return }
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
            e.accepted = true
            checkpoint()
            const before = ed.text.slice(0, pos), after = ed.text.slice(pos)
            const m = before.match(listRe)
            if (m && before === m[0] && after === "") { ed.text = ""; return }
            let prefix = ""
            if (m) prefix = m[1] + (m[2].startsWith("- [") ? "- [ ] " : m[3] ? (parseInt(m[3]) + 1) + ". " : m[2])
            ed.text = before
            blocks.insert(i + 1, { t: prefix + after })
            updateMasks(); changed()
            edit(i + 1, prefix.length)
        } else if (e.key === Qt.Key_Backspace && pos === 0 && ed.selectedText === "" && i > 0) {
            e.accepted = true
            checkpoint()
            const prev = blocks.get(i - 1).t
            blocks.setProperty(i - 1, "t", prev + ed.text)
            blocks.remove(i)
            updateMasks(); changed()
            edit(i - 1, prev.length)
        } else if (e.key === Qt.Key_Backspace && ed.selectedText === "") {
            const m = ed.text.match(listRe)
            if (m && pos === m[0].length) { e.accepted = true; ed.text = m[1] + ed.text.slice(pos); ed.cursorPosition = m[1].length }
        } else if ((e.key === Qt.Key_Up || e.key === Qt.Key_Down) && shift && !ctrl) {
            const atEdge = e.key === Qt.Key_Up ? ed.cursorRectangle.y < 4 : ed.cursorRectangle.y + ed.cursorRectangle.height >= ed.height - ed.bottomPadding - 4
            if (atEdge) { e.accepted = true; startSel(i, e.key === Qt.Key_Up ? -1 : 1) }
        } else if (e.key === Qt.Key_Up && i > 0 && ed.cursorRectangle.y < 4) {
            e.accepted = true; edit(prevVisible(i), pos)
        } else if (e.key === Qt.Key_Down && i < blocks.count - 1 && ed.cursorRectangle.y + ed.cursorRectangle.height >= ed.height - ed.bottomPadding - 4) {
            e.accepted = true; edit(nextVisible(i), pos)
        } else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
            e.accepted = true
            if (e.key === Qt.Key_Backtab || shift) {
                if (ed.text.startsWith("  ")) { ed.text = ed.text.slice(2); ed.cursorPosition = Math.max(0, pos - 2) }
            } else { ed.text = "  " + ed.text; ed.cursorPosition = pos + 2 }
        } else if (ctrl && (e.key === Qt.Key_B || e.key === Qt.Key_I)) {
            e.accepted = true
            const mark = e.key === Qt.Key_B ? "**" : "*"
            const a = ed.selectionStart, b = ed.selectionEnd
            const sel = ed.text.slice(a, b)
            ed.remove(a, b); ed.insert(a, mark + sel + mark)
            ed.cursorPosition = sel ? a + sel.length + mark.length * 2 : a + mark.length
        } else if (ctrl && e.key === Qt.Key_V) {
            e.accepted = true
            paster.target = ed
            paster.running = true
        } else if (e.key === Qt.Key_Escape) {
            e.accepted = true
            editIndex = -1
        }
    }
    function prevVisible(i) { let j = i - 1; while (j > 0 && hiddenMask[j]) j--; return j }
    function nextVisible(i) { let j = i + 1; while (j < blocks.count - 1 && hiddenMask[j]) j++; return j }

    Process {
        id: paster
        property var target: null
        command: ["wl-paste", "--list-types"]
        stdout: StdioCollector {
            onStreamFinished: {
                const ed = paster.target
                if (!ed) return
                if (/image\/png/.test(text)) {
                    root.flush()
                    root.run(["attach", root.current], r => { if (r) root.insertLines(["![](" + r + ")", ""]) })
                } else ed.paste()
            }
        }
    }
    // Põe linhas depois da linha em edição (ou no fim) e continua na última
    function insertLines(lines) {
        checkpoint()
        const i = editIndex >= 0 ? editIndex : blocks.count - 1
        if (i >= 0 && blocks.get(i).t === "") { blocks.setProperty(i, "t", lines[0]); lines = lines.slice(1) }
        for (let k = 0; k < lines.length; k++) blocks.insert(i + 1 + k, { t: lines[k] })
        updateMasks(); changed()
        edit(Math.min(i + lines.length, blocks.count - 1), 1e9)
    }
    function toggleCheck(i) {
        checkpoint()
        const t = blocks.get(i).t
        blocks.setProperty(i, "t", t.replace(/- \[( |x|X)\]/, m => m === "- [ ]" ? "- [x]" : "- [ ]"))
        changed()
    }

    // =================================================================
    // Desfazer / refazer (na nota toda)
    property var undoStack: []
    property var redoStack: []
    property string lastSnap: ""
    Timer { id: snapLater; interval: 900; onTriggered: root.checkpoint() }
    function checkpoint() {
        const cur = textOf()
        if (cur === lastSnap) return
        undoStack = undoStack.concat([lastSnap]).slice(-200)
        redoStack = []
        lastSnap = cur
    }
    function restoreText(t) {
        const keep = editIndex
        editIndex = -1
        setText(t)
        lastSnap = t
        changed()
        if (keep >= 0) edit(Math.min(keep, blocks.count - 1), 1e9)
    }
    function undo() {
        checkpoint()
        if (!undoStack.length) return
        redoStack = redoStack.concat([textOf()])
        const t = undoStack[undoStack.length - 1]
        undoStack = undoStack.slice(0, -1)
        restoreText(t)
    }
    function redo() {
        if (!redoStack.length) return
        undoStack = undoStack.concat([textOf()])
        const t = redoStack[redoStack.length - 1]
        redoStack = redoStack.slice(0, -1)
        restoreText(t)
    }

    // =================================================================
    // Seleção de várias linhas
    property int selA: -1
    property int selB: -1
    property int pressIndex: -1
    function inSelection(i) { return selA >= 0 && i >= Math.min(selA, selB) && i <= Math.max(selA, selB) }
    function clearSel() { selA = -1; selB = -1 }
    function pressAt(i) { pressIndex = i }
    function dragTo(j) {
        if (selA < 0) { selA = pressIndex; if (editIndex >= 0) editIndex = -1 }
        selB = j
    }
    function startSel(i, dir) { editIndex = -1; selA = i; selB = Math.max(0, Math.min(blocks.count - 1, i + dir)) }
    function selectAll() { editIndex = -1; selA = 0; selB = blocks.count - 1 }
    function selText() {
        const out = []
        for (let i = Math.min(selA, selB); i <= Math.max(selA, selB); i++) out.push(blocks.get(i).t)
        return out.join("\n")
    }
    function deleteSel() {
        checkpoint()
        const a = Math.min(selA, selB), b = Math.max(selA, selB)
        for (let i = b; i >= a; i--) blocks.remove(i)
        if (blocks.count === 0) blocks.append({ t: "" })
        clearSel(); updateMasks(); changed()
        edit(Math.min(a, blocks.count - 1), 0)
    }
    function selKey(e) {
        const ctrl = e.modifiers & Qt.ControlModifier
        if (ctrl && e.key === Qt.Key_Z) { (e.modifiers & Qt.ShiftModifier) ? redo() : undo(); e.accepted = true; return }
        if (ctrl && e.key === Qt.Key_Y) { redo(); e.accepted = true; return }
        if (ctrl && e.key === Qt.Key_N) { newNote(); e.accepted = true; return }
        if (selA < 0) {
            if (e.key === Qt.Key_Escape) { close(); e.accepted = true }
            return
        }
        e.accepted = true
        if (ctrl && (e.key === Qt.Key_C || e.key === Qt.Key_X)) {
            Quickshell.execDetached(["wl-copy", "--", selText()])
            if (e.key === Qt.Key_X) deleteSel()
            else say(I18n.t("Copiado"))
        } else if (ctrl && e.key === Qt.Key_A) selectAll()
        else if (e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete) deleteSel()
        else if (e.key === Qt.Key_Escape) clearSel()
        else if ((e.modifiers & Qt.ShiftModifier) && e.key === Qt.Key_Up) selB = Math.max(0, selB - 1)
        else if ((e.modifiers & Qt.ShiftModifier) && e.key === Qt.Key_Down) selB = Math.min(blocks.count - 1, selB + 1)
        else if (e.key === Qt.Key_Up || e.key === Qt.Key_Down || e.key === Qt.Key_Return) edit(selB, 1e9)
        else e.accepted = false
    }

    // =================================================================
    // Lembretes na linha: "- [ ] ligar para o Leo @amanhã 9h"
    FileView {
        id: remFile
        path: Quickshell.statePath("notes-reminders.json")
        blockLoading: true
        printErrors: false
    }
    property var scheduled: { try { return JSON.parse(remFile.text() || "{}") } catch (e) { return {} } }
    readonly property var remRe: /\s@((?:amanh[ãa]|tomorrow|em|in|daqui|às|as|at|\d)[^@]*)$/i
    function lineLeft(i) {
        if (i >= blocks.count) return
        const t = blocks.get(i).t
        const m = t.match(remRe)
        if (!m || /- \[[xX]\]/.test(t)) return
        const k = current + "|" + t
        if (scheduled[k]) return
        const task = t.slice(0, m.index).replace(listRe, "").trim()
        const r = Reminders.parse("lembrar " + m[1].trim() + " " + (task || I18n.t("Lembrete da nota")))
        if (!r) return
        Reminders.add(r.text, r.at)
        const s = Object.assign({}, scheduled); s[k] = r.at
        scheduled = s
        remFile.setText(JSON.stringify(s))
    }

    // =================================================================
    // Corretor ortográfico (hypr/scripts/orbe-spell)
    property var bad: ({})                 // palavra → true (errada)
    property var checked: ({})             // palavras já conferidas
    property int spellVersion: 0
    property var pending: ({})
    property int spellId: 0
    Process {
        id: speller
        running: root.shown
        stdinEnabled: true
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-spell"]
        stdout: SplitParser {
            onRead: line => {
                const p = line.split(" ")
                if (p[0] === "bad") {
                    const b = Object.assign({}, root.bad)
                    for (const w of p.slice(2)) if (w) b[w] = true
                    root.bad = b
                    root.spellVersion++
                } else if (p[0] === "sug") {
                    spellPop.suggestions = (p.slice(2).join(" ") || "").split("|").filter(s => s)
                } else if (p[0] === "added") {
                    const b = Object.assign({}, root.bad); delete b[p[1]]; root.bad = b; root.spellVersion++
                }
            }
        }
    }
    Timer {
        id: spellLater
        interval: 300
        onTriggered: {
            const ws = Object.keys(root.pending)
            root.pending = ({})
            if (!ws.length || !speller.running) return
            const c = Object.assign({}, root.checked)
            for (const w of ws) c[w] = true
            root.checked = c
            speller.write("check " + (++root.spellId) + " " + ws.join(" ") + "\n")
        }
    }
    readonly property var wordRe: /[A-Za-zÀ-ÖØ-öø-ÿ][A-Za-zÀ-ÖØ-öø-ÿ'’-]*[A-Za-zÀ-ÖØ-öø-ÿ]/g
    function queueWords(s) {
        let any = false
        const p = pending
        for (const w of (s.match(wordRe) || [])) if (w.length > 2 && !checked[w] && !p[w]) { p[w] = true; any = true }
        if (any) { pending = p; spellLater.restart() }
    }
    function spellMenu(i, word, pt) {
        spellPop.line = i; spellPop.word = word; spellPop.suggestions = []
        spellPop.x = Math.min(pt.x, win.width - spellPop.width - 10); spellPop.y = Math.min(pt.y + 8, win.height - 260)
        spellPop.visible = true
        speller.write("suggest " + word + "\n")
    }
    function replaceWord(i, word, sug) {
        checkpoint()
        blocks.setProperty(i, "t", blocks.get(i).t.replace(new RegExp("(^|[^A-Za-zÀ-ÿ])" + word.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "(?![A-Za-zÀ-ÿ])"), "$1" + sug))
        changed()
    }

    // =================================================================
    // Como cada linha aparece
    function esc(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
    function inline(s) {
        // Protege o que não é texto corrido (código, links, endereços, [[notas]])
        const keep = []
        let h = s.replace(/`[^`]+`|\[\[[^\]]+\]\]|!?\[[^\]]*\]\([^)]*\)|https?:\/\/\S+|(?:^|\s)@[^@]+$/g, m => { keep.push(m); return "\u0001" + (keep.length - 1) + "\u0002" })
        queueWords(h)
        // Palavras erradas: marcadas antes de escapar o texto, viram links sublinhados (clique direito sugere)
        h = h.replace(wordRe, w => bad[w] ? "\u0003" + w + "\u0004" : w)
        h = esc(h)
        h = h.replace(/\u0003([^\u0004]+)\u0004/g, '<a href="spell:$1"><font color="#ff8a80"><u>$1</u></font></a>')
        h = h.replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>").replace(/__([^_]+)__/g, "<b>$1</b>")
        h = h.replace(/(^|[^*])\*([^*]+)\*/g, "$1<i>$2</i>").replace(/(^|\W)_([^_]+)_(?=\W|$)/g, "$1<i>$2</i>")
        h = h.replace(/~~([^~]+)~~/g, "<s>$1</s>")
        h = h.replace(/(^|\s)#([^\s#.,;:!?()<>]+)/g, '$1<a href="tag:$2">#$2</a>')
        h = h.replace(/\u0001(\d+)\u0002/g, (_m, k) => {
            const p = keep[k]
            let m
            if ((m = p.match(/^`([^`]+)`$/))) return '<font face="JetBrainsMono Nerd Font" color="#ff9f0a">' + esc(m[1]) + "</font>"
            if ((m = p.match(/^\[\[([^\]]+)\]\]$/))) return '<a href="note:' + esc(m[1]) + '">' + esc(m[1]) + "</a>"
            if ((m = p.match(/^\[([^\]]*)\]\(([^)]*)\)$/))) return '<a href="' + esc(m[2]) + '">' + esc(m[1] || m[2]) + "</a>"
            if ((m = p.match(/^(\s?)@(.+)$/))) return m[1] + '<font color="' + ShellState.accent + '">󰀠 ' + esc(m[2].trim()) + "</font>"
            if (/^https?:/.test(p)) return '<a href="' + esc(p) + '">' + esc(p) + "</a>"
            return esc(p)
        })
        return h
    }
    // { kind, level, indent, html, checked, marker, src, cells, cols, header }
    function render(t, i, _v, cm, tm) {
        if (cm[i]) return { kind: t.trim().startsWith("```") ? "fence" : "code", html: esc(t) }
        if (tm[i] === "sep") return { kind: "rule" }
        if (tm[i]) {
            const cells = t.trim().replace(/^\|/, "").replace(/\|$/, "").split("|").map(c => inline(c.trim()))
            return { kind: "table", cells: cells, cols: cells.length, header: tm[i] === "head" }
        }
        const indent = (t.match(/^\s*/)[0].length / 2) | 0
        let m
        if ((m = t.match(/^(#{1,3})\s+(.*)$/))) return { kind: "heading", level: m[1].length, html: inline(m[2]) + (isFolded(i) ? '  <font color="#6b6b6b">…</font>' : "") }
        if ((m = t.match(/^\s*- \[( |x|X)\]\s?(.*)$/))) return { kind: "check", indent: indent, checked: m[1] !== " ", html: inline(m[2]) }
        if ((m = t.match(/^\s*[-*]\s+(.*)$/))) return { kind: "bullet", indent: indent, marker: "•", html: inline(m[1]) }
        if ((m = t.match(/^\s*(\d+)\.\s+(.*)$/))) return { kind: "bullet", indent: indent, marker: m[1] + ".", html: inline(m[2]) }
        if ((m = t.match(/^>\s?(.*)$/))) return { kind: "quote", html: inline(m[1]) }
        if (/^\s*(---|\*\*\*|___)\s*$/.test(t)) return { kind: "rule" }
        if ((m = t.match(/^\s*!\[[^\]]*\]\(([^)]+)\)\s*$/))) return { kind: "image", src: m[1] }
        return { kind: "text", html: inline(t) }
    }
    function imageUrl(src) {
        if (/^(https?|file):/.test(src)) return src
        if (src.startsWith("/")) return "file://" + src
        return "file://" + current.replace(/\/[^\/]*$/, "") + "/" + decodeURIComponent(src)
    }
    function sizeFor(level) { return level === 1 ? 28 : level === 2 ? 22 : level === 3 ? 18 : 15 }
    function openLink(link) {
        if (link.startsWith("tag:")) { query = "#" + link.slice(4); search.text = query; return }
        if (link.startsWith("note:")) {
            const name = link.slice(5)
            const n = notes.find(x => bare(x.title) === bare(name) || plain(x.name) === plain(name))
            if (n) { select(n.path); return }
            // Ainda não existe: cria com esse título
            flush(); dropIfEmpty()
            run(["new", folder.startsWith("__") ? "" : folder], p => { select(p, 0); blocks.setProperty(0, "t", "# " + name); changed(); relist() })
            return
        }
        if (/^(https?|mailto):/.test(link)) ShellState.launch(["xdg-open", link])
        else ShellState.launch(["xdg-open", decodeURIComponent(imageUrl(link).replace("file://", ""))])
    }
    // Quem fala desta nota ([[título]] ou [[nome do arquivo]])
    readonly property var backlinks: {
        const c = currentNote
        if (!c) return []
        return notes.filter(n => n.path !== c.path && n.links.some(l => bare(l) === bare(c.title) || plain(l) === plain(c.name)))
    }
    // Sumário: títulos da nota
    property int outlineVersion: 0
    readonly property var outline: {
        outlineVersion
        const out = []
        for (let i = 0; i < blocks.count; i++) {
            if (codeMask[i]) continue
            const m = blocks.get(i).t.match(/^(#{1,3})\s+(.*)$/)
            if (m) out.push({ index: i, level: m[1].length, text: m[2].replace(/[*_~`]/g, "") })
        }
        return out
    }
    onCodeMaskChanged: outlineVersion++

    // =================================================================
    // Ditado por voz (Whisper, no próprio computador)
    readonly property string model: Quickshell.env("HOME") + "/.local/share/whisper/ggml-small-q5_1.bin"
    readonly property string wav: Quickshell.env("XDG_RUNTIME_DIR") + "/orbe-ditado.wav"
    property var dictTarget: null          // função que recebe o texto
    property real dictStart: 0
    property real dictNow: 0
    Timer { interval: 250; repeat: true; running: recorder.running; onTriggered: root.dictNow = Date.now() }
    Process {
        id: recorder
        command: ["pw-record", "--rate", "16000", "--channels", "1", "--format", "s16", root.wav]
        onExited: if (root.dictTarget) whisper.running = true
    }
    Process {
        id: whisper
        command: ["whisper-cli", "-m", root.model, "-l", "pt", "-t", "8", "-nt", "-np", "-f", root.wav]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.replace(/\[[^\]]*\]/g, "").replace(/\s+/g, " ").trim()
                const cb = root.dictTarget; root.dictTarget = null
                if (cb && t) cb(t)
                else if (!t) root.say(I18n.t("Não entendi o áudio"))
            }
        }
    }
    readonly property bool dictating: recorder.running
    readonly property bool transcribing: whisper.running
    function startDictation(cb) {
        if (recorder.running || whisper.running) return
        dictTarget = cb
        dictStart = Date.now(); dictNow = dictStart
        recorder.running = true
    }
    function stopDictation() { if (recorder.running) Quickshell.execDetached(["pkill", "-INT", "-f", "pw-record --rate 16000 --channels 1 --format s16 " + wav]) }
    function dictateIntoNote() {
        if (dictating) { stopDictation(); return }
        startDictation(t => insertLines([t]))
    }

    // =================================================================
    // Aula agora: nota do aluno
    property real now: Date.now()
    Timer { interval: 30000; repeat: true; running: root.shown; onTriggered: root.now = Date.now() }
    readonly property var lesson: Info.events.find(e => !e.allDay && e.start - now < 10 * 60000 && e.end > now) ?? null
    readonly property string lessonName: lesson ? lesson.title.replace(/^\s*(aula|aulas|class|lesson)\s+(de\s+|com\s+|with\s+)?/i, "").trim() : ""
    function openLesson() {
        if (!lesson) return
        flush(); dropIfEmpty()
        run(["student", lesson.title], r => {
            try { const o = JSON.parse(r); current = ""; select(o.path, o.line); relist() } catch (e) {}
        })
    }

    function ago(t) {
        const d = new Date(t * 1000), today = new Date()
        return d.toDateString() === today.toDateString()
            ? d.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
            : d.toLocaleDateString(I18n.locale, "d MMM")
    }

    // =================================================================
    // Nota rápida pela ilha (SUPER + SHIFT + N)
    QuickNote { id: quickNote; n: root }

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Notas")
        implicitWidth: 1100
        implicitHeight: 700
        minimumSize: Qt.size(560, 420)
        color: "#000000"
        onVisibleChanged: if (!visible && root.shown) root.close()

        Shortcut { sequence: "Ctrl+N"; onActivated: root.newNote() }
        Shortcut { sequence: "Ctrl+F"; onActivated: { root.focusMode = false; search.forceActiveFocus() } }
        Shortcut { sequence: "Ctrl+Shift+F"; onActivated: root.focusMode = !root.focusMode }
        Shortcut { sequence: "Ctrl+D"; onActivated: root.dictateIntoNote() }

        // Recebe o teclado quando nenhuma linha está em edição (seleção, Esc, desfazer)
        Item {
            id: keyCatcher
            Keys.onPressed: e => root.selKey(e)
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ============ Esquerda: busca, pastas, etiquetas, notas ============
            ColumnLayout {
                visible: !root.focusMode && (!root.narrow || root.listShown)
                Layout.preferredWidth: win.width >= 1000 ? 310 : 250
                Layout.maximumWidth: win.width >= 1000 ? 310 : 250
                Layout.fillWidth: false
                Layout.fillHeight: true
                Layout.margins: 16
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        leftPadding: 4
                        text: I18n.t("Notas")
                        color: "#ffffff"
                        font.family: ShellState.uiFont; font.pixelSize: 24; font.bold: true
                    }
                    IconBtn { glyph: "󰃭"; onClicked: root.openDaily() }                       // nota do dia
                    IconBtn { glyph: "󰈛"; onClicked: { root.loadTemplates(); tplMenu.visible = !tplMenu.visible } }   // modelos
                    IconBtn { glyph: "󰎜"; onClicked: root.newNote() }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 38; radius: 19
                    color: "#121212"
                    Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: ShellState.textFaint; font.family: root.mono; font.pixelSize: 15 }
                    TextInput {
                        id: search
                        anchors.fill: parent; anchors.leftMargin: 38; anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#ffffff"
                        font.family: ShellState.uiFont; font.pixelSize: 13
                        clip: true
                        onTextChanged: root.query = text
                        Keys.onEscapePressed: { text = ""; keyCatcher.forceActiveFocus() }
                        Text { anchors.verticalCenter: parent.verticalCenter; visible: !search.text; text: I18n.t("Buscar (ou #etiqueta)"); color: ShellState.textFaint; font: search.font }
                    }
                }

                // Pastas
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Chip { label: I18n.t("Todas"); selected: root.folder === ""; onClicked: root.folder = "" }
                    Chip { label: "󰐃 " + I18n.t("Fixadas"); selected: root.folder === "__pinned"; onClicked: root.folder = "__pinned" }
                    Repeater {
                        model: root.folders
                        Chip { required property string modelData; label: "󰉋 " + modelData; selected: root.folder === modelData; onClicked: root.folder = modelData }
                    }
                    Chip {
                        visible: root.vault.exists
                        label: (root.vault.open ? "󰌿 " : "󰌾 ") + I18n.t("Cofre")
                        selected: root.folder === "__vault"
                        onClicked: { if (!root.vault.open) Privacy.openVault(); root.folder = "__vault" }
                    }
                    Chip { label: "󰩹"; selected: root.folder === "__trash"; onClicked: { root.folder = "__trash"; root.loadTrash() } }
                    Rectangle {
                        id: newFolder
                        property bool typing: false
                        width: typing ? 140 : 32; height: 30; radius: 15
                        color: "#1c1c1e"
                        Text { visible: !newFolder.typing; anchors.centerIn: parent; text: "󰉗"; color: "#ffffff"; font.family: root.mono; font.pixelSize: 14 }
                        MouseArea { visible: !newFolder.typing; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { newFolder.typing = true; folderInput.forceActiveFocus() } }
                        TextInput {
                            id: folderInput
                            visible: newFolder.typing
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12
                            clip: true
                            onAccepted: {
                                const name = text.trim()
                                text = ""; newFolder.typing = false
                                if (name) root.run(["mkdir", name], n => { root.relist(); if (n) root.folder = n })
                            }
                            Keys.onEscapePressed: { text = ""; newFolder.typing = false }
                            onActiveFocusChanged: if (!activeFocus && !text) newFolder.typing = false
                            Text { anchors.verticalCenter: parent.verticalCenter; visible: !folderInput.text; text: I18n.t("Nova pasta"); color: ShellState.textFaint; font: folderInput.font }
                        }
                    }
                }
                // Etiquetas mais usadas
                Flow {
                    visible: root.allTags.length > 0
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: root.allTags
                        Text {
                            required property string modelData
                            text: "#" + modelData
                            color: root.query === "#" + modelData ? ShellState.accent : ShellState.textDim
                            font.family: ShellState.uiFont; font.pixelSize: 12
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { const q = root.query === "#" + parent.modelData ? "" : "#" + parent.modelData; search.text = q } }
                        }
                    }
                }

                // Aula acontecendo
                Rectangle {
                    visible: root.lesson !== null
                    Layout.fillWidth: true
                    implicitHeight: 42; radius: 16
                    color: lessonArea.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                        spacing: 8
                        Text { text: "󰑴"; color: ShellState.onAccent; font.family: root.mono; font.pixelSize: 16 }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: ScreenShare.active ? I18n.t("Nota da aula de agora") : I18n.t("Nota de") + " " + root.lessonName
                            color: ShellState.onAccent
                            font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                        }
                        Text { text: "󰁔"; color: ShellState.onAccent; font.family: root.mono; font.pixelSize: 14 }
                    }
                    MouseArea { id: lessonArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openLesson() }
                }

                // Ordem
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.folder !== "__trash"
                    Text {
                        Layout.fillWidth: true
                        leftPadding: 4
                        text: root.shownNotes.length + " " + (root.shownNotes.length === 1 ? I18n.t("nota") : I18n.t("notas"))
                        color: ShellState.textFaint
                        font.family: ShellState.uiFont; font.pixelSize: 11
                    }
                    Text {
                        text: "󰒺 " + ({ recent: I18n.t("Recentes"), name: I18n.t("Nome"), created: I18n.t("Criação") })[root.sortBy]
                        color: ShellState.textDim
                        font.family: ShellState.uiFont; font.pixelSize: 11
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.sortBy = ({ recent: "name", name: "created", created: "recent" })[root.sortBy]
                        }
                    }
                }

                // Notas (ou a lixeira)
                ListView {
                    id: noteList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    model: root.folder === "__trash" ? root.trashItems : root.shownNotes
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: Rectangle {
                        id: card
                        required property var modelData
                        readonly property bool trash: root.folder === "__trash"
                        readonly property bool sel: !trash && modelData.path === root.current
                        width: ListView.view.width
                        height: 64; radius: 16
                        color: sel ? "#1c1c1e" : nArea.containsMouse ? "#0e0e0e" : "transparent"
                        MouseArea {
                            id: nArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: card.trash ? root.untrash(card.modelData.id) : root.select(card.modelData.path)
                        }
                        Text {
                            id: icon
                            visible: (card.modelData.icon ?? "") !== ""
                            x: 12; anchors.verticalCenter: parent.verticalCenter
                            text: card.modelData.icon ?? ""
                            font.pixelSize: 20
                        }
                        ColumnLayout {
                            anchors.verticalCenter: parent.verticalCenter
                            x: icon.visible ? 44 : 14; width: parent.width - x - 14
                            spacing: 3
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Text { visible: card.modelData.pinned ?? false; text: "󰐃"; color: ShellState.accent; font.family: root.mono; font.pixelSize: 11 }
                                Text { visible: card.modelData.vault ?? false; text: "󰌾"; color: ShellState.accent; font.family: root.mono; font.pixelSize: 11 }
                                Text {
                                    Layout.fillWidth: true
                                    text: card.modelData.title || I18n.t("Nota nova")
                                    elide: Text.ElideRight
                                    color: card.modelData.title ? "#ffffff" : ShellState.textDim
                                    font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                                }
                                Rectangle {
                                    visible: (card.modelData.total ?? 0) > 0
                                    implicitWidth: cText.implicitWidth + 12; implicitHeight: 18; radius: 9
                                    color: card.modelData.done === card.modelData.total ? "#1f3a26" : "#1c1c1e"
                                    Text {
                                        id: cText
                                        anchors.centerIn: parent
                                        text: "󰄬 " + card.modelData.done + "/" + card.modelData.total
                                        color: card.modelData.done === card.modelData.total ? "#30d158" : ShellState.textDim
                                        font.family: ShellState.uiFont; font.pixelSize: 10
                                    }
                                }
                                Text {
                                    visible: card.trash && nArea.containsMouse
                                    text: I18n.t("Restaurar")
                                    color: ShellState.accent
                                    font.family: ShellState.uiFont; font.pixelSize: 11; font.bold: true
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: card.trash ? (card.modelData.deleted ?? "").replace("T", " ").slice(0, 16) + (card.modelData.preview ? "  ·  " + card.modelData.preview : "")
                                    : root.ago(card.modelData.mtime) + (card.modelData.folder && root.folder !== card.modelData.folder ? "  ·  " + card.modelData.folder : "")
                                      + (card.modelData.preview ? "  ·  " + card.modelData.preview : "")
                                elide: Text.ElideRight
                                color: ShellState.textDim
                                font.family: ShellState.uiFont; font.pixelSize: 11
                            }
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 20
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        visible: noteList.count === 0
                        text: root.folder === "__trash" ? I18n.t("Lixeira vazia")
                            : root.folder === "__vault" && !root.vault.open ? I18n.t("Abra o cofre para ver as notas trancadas")
                            : root.query ? I18n.t("Nada encontrado") : I18n.t("Nenhuma nota aqui")
                        color: ShellState.textFaint
                        font.family: ShellState.uiFont; font.pixelSize: 13
                    }
                }
            }
            Rectangle { visible: !root.focusMode && (!root.narrow || root.listShown); Layout.fillHeight: true; implicitWidth: 1; color: "#141414" }

            // ============ Editor ============
            Item {
                id: editorArea
                Layout.fillWidth: true
                Layout.fillHeight: true

                RowLayout {
                    id: topBar
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 4
                    // Janela estreita: mostra/esconde a lista de notas
                    IconBtn { visible: root.narrow && !root.focusMode; glyph: "󰍜"; active: root.listShown; onClicked: root.listShown = !root.listShown }
                    Text {
                        Layout.fillWidth: true
                        leftPadding: 12
                        elide: Text.ElideRight
                        text: root.currentNote ? (root.currentNote.vault ? "󰌾 " : "") + (root.currentNote.folder || I18n.t("Notas"))
                                                 + "  ·  " + root.words + " " + I18n.t("palavras") + "  ·  " + (root.dirty ? I18n.t("Salvando…") : I18n.t("Salvo")) : ""
                        color: ShellState.textFaint
                        font.family: ShellState.uiFont; font.pixelSize: 11
                    }
                    // Ditado
                    Rectangle {
                        implicitWidth: root.dictating || root.transcribing ? dictText.implicitWidth + 24 : 34
                        implicitHeight: 34; radius: 17
                        color: root.dictating ? "#ff453a" : dArea.containsMouse ? "#2c2c2e" : "transparent"
                        Behavior on implicitWidth { NumberAnimation { duration: 150 } }
                        Text {
                            id: dictText
                            anchors.centerIn: parent
                            text: root.dictating ? "󰍬 " + Math.floor((root.dictNow - root.dictStart) / 1000) + "s · " + I18n.t("parar")
                                : root.transcribing ? "󰔟 " + I18n.t("Escrevendo…") : "󰍬"
                            color: "#ffffff"
                            font.family: root.dictating || root.transcribing ? ShellState.uiFont : root.mono
                            font.pixelSize: root.dictating || root.transcribing ? 12 : 16
                        }
                        MouseArea { id: dArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.dictateIntoNote() }
                    }
                    IconBtn { glyph: root.currentNote?.pinned ? "󰐃" : "󰤰"; active: root.currentNote?.pinned ?? false; onClicked: root.togglePin() }
                    IconBtn { glyph: "󰉒"; onClicked: moveMenu.visible = !moveMenu.visible }
                    IconBtn { glyph: "󰙅"; active: root.outlineOn; onClicked: root.outlineOn = !root.outlineOn }
                    IconBtn { glyph: root.focusMode ? "󰘕" : "󰘖"; active: root.focusMode; onClicked: root.focusMode = !root.focusMode }
                    IconBtn { glyph: "󰇙"; onClicked: moreMenu.visible = !moreMenu.visible }
                }

                RowLayout {
                    anchors.top: topBar.bottom; anchors.topMargin: 4
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    spacing: 0

                    // Linhas da nota
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        ListView {
                            id: blockList
                            anchors.top: parent.top; anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(parent.width - 40, root.focusMode ? 780 : 9999)
                            clip: true
                            model: blocks
                            // Sem "item atual": senão a lista passa o foco para a 1ª linha e tira da linha em edição
                            currentIndex: -1
                            keyNavigationEnabled: false
                            spacing: 2
                            boundsBehavior: Flickable.StopAtBounds
                            cacheBuffer: 3000
                            delegate: Block { n: root }
                            footer: Item {
                                width: ListView.view.width
                                height: 260 + backCol.implicitHeight
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.IBeamCursor
                                    onClicked: {
                                        const last = blocks.count - 1
                                        if (last < 0) return
                                        if (blocks.get(last).t !== "") { blocks.append({ t: "" }); root.updateMasks(); root.changed(); root.edit(last + 1, 0) }
                                        else root.edit(last, 0)
                                    }
                                }
                                // Mencionada em (links [[…]] de outras notas)
                                Column {
                                    id: backCol
                                    x: 26; y: 40
                                    width: parent.width - 26
                                    spacing: 8
                                    visible: root.backlinks.length > 0
                                    Text { text: I18n.t("Mencionada em"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                                    Flow {
                                        width: parent.width
                                        spacing: 6
                                        Repeater {
                                            model: root.backlinks
                                            Chip { required property var modelData; label: "󰌹 " + (modelData.title || I18n.t("Nota nova")); onClicked: root.select(modelData.path) }
                                        }
                                    }
                                }
                            }
                            Text {
                                visible: blocks.count === 1 && root.editIndex !== 0 && (blocks.get(0)?.t ?? "") === ""
                                x: 26; y: 2
                                text: I18n.t("Escreva aqui… a primeira linha vira o título")
                                color: ShellState.textFaint
                                font.family: ShellState.uiFont; font.pixelSize: 15
                            }
                        }
                        // Arrastar arquivos/imagens para a nota
                        DropArea {
                            anchors.fill: parent
                            keys: ["text/uri-list"]
                            onDropped: drop => {
                                const urls = drop.urls.map(u => u.toString())
                                for (const u of urls) {
                                    root.run(["attach-file", root.current, u], rel => {
                                        if (!rel) return
                                        const name = decodeURIComponent(rel.replace(/^.*\//, ""))
                                        root.insertLines([/\.(png|jpe?g|gif|webp|svg|avif|bmp)$/i.test(name) ? "![](" + rel + ")" : "[󰈙 " + name + "](" + rel + ")"])
                                    })
                                }
                            }
                        }
                    }

                    // Sumário
                    Rectangle {
                        visible: root.outlineOn && win.width >= 980     // sumário só se couber
                        Layout.preferredWidth: 220
                        Layout.fillHeight: true
                        Layout.rightMargin: 12
                        Layout.bottomMargin: 12
                        radius: 18
                        color: "#0b0b0b"
                        Column {
                            x: 14; y: 14
                            width: parent.width - 28
                            spacing: 2
                            Text { text: I18n.t("Sumário"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12; bottomPadding: 6 }
                            Text {
                                visible: root.outline.length === 0
                                width: parent.width
                                wrapMode: Text.WordWrap
                                text: I18n.t("Use # e ## para criar títulos")
                                color: ShellState.textFaint
                                font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                            Repeater {
                                model: root.outline
                                Text {
                                    required property var modelData
                                    width: parent.width
                                    leftPadding: (modelData.level - 1) * 12
                                    elide: Text.ElideRight
                                    text: modelData.text
                                    color: oArea.containsMouse ? ShellState.accent : modelData.level === 1 ? "#ffffff" : "#c7c7c7"
                                    font.family: ShellState.uiFont; font.pixelSize: modelData.level === 1 ? 13 : 12; font.bold: modelData.level === 1
                                    topPadding: 4; bottomPadding: 4
                                    MouseArea { id: oArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: blockList.positionViewAtIndex(parent.modelData.index, ListView.Beginning) }
                                }
                            }
                        }
                    }
                }

                // ---------- Menus ----------
                Menu_ {
                    id: moreMenu
                    anchors.right: parent.right; anchors.rightMargin: 14
                    y: topBar.y + topBar.height + 4
                    items: [
                        { glyph: "󰞅", text: I18n.t("Ícone da nota"), act: () => { iconMenu.visible = true } },
                        { glyph: "󰋚", text: I18n.t("Histórico de versões"), act: () => { root.loadVersions(); historyPanel.visible = true } },
                        { glyph: "󰈦", text: I18n.t("Exportar PDF"), act: () => root.exportPdf() },
                        { glyph: "󰄜", text: I18n.t("Enviar ao celular"), act: () => root.sendToPhone() },
                        { glyph: root.currentNote?.vault ? "󰌿" : "󰌾", text: root.currentNote?.vault ? I18n.t("Tirar do cofre") : I18n.t("Trancar no cofre"), act: () => root.lockNote() },
                        { glyph: "󰩹", text: I18n.t("Apagar"), act: () => root.removeNote() }
                    ]
                }
                Menu_ {
                    id: moveMenu
                    anchors.right: parent.right; anchors.rightMargin: 120
                    y: topBar.y + topBar.height + 4
                    items: [{ glyph: "󰈙", text: I18n.t("Sem pasta"), act: () => root.moveTo("") }]
                        .concat(root.folders.map(f => ({ glyph: "󰉋", text: f + ((root.currentNote?.folder ?? "") === f ? "  ✓" : ""), act: () => root.moveTo(f) })))
                }
                // Ícones
                Rectangle {
                    id: iconMenu
                    visible: false
                    anchors.right: parent.right; anchors.rightMargin: 14
                    y: topBar.y + topBar.height + 4
                    width: 8 * 38 + 16; height: iconGrid.implicitHeight + 16
                    radius: 18; color: "#121212"; z: 20
                    Grid {
                        id: iconGrid
                        x: 8; y: 8
                        columns: 8
                        Repeater {
                            model: ["", "📚", "✏️", "📝", "📌", "⭐", "💡", "✅", "📅", "🎓", "🧑‍🏫", "💰", "🏠", "🛒", "❤️", "🎵", "🎮", "✈️", "🍳", "💪", "🧠", "📷", "🔒", "🌱"]
                            Rectangle {
                                required property string modelData
                                width: 38; height: 38; radius: 12
                                color: eArea.containsMouse ? "#2c2c2e" : "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    text: parent.modelData || "󰅖"
                                    color: ShellState.textDim
                                    font.family: parent.modelData ? ShellState.uiFont : root.mono
                                    font.pixelSize: parent.modelData ? 20 : 15
                                }
                                MouseArea { id: eArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { iconMenu.visible = false; root.setIcon(parent.modelData) } }
                            }
                        }
                    }
                }
                // Histórico
                Rectangle {
                    id: historyPanel
                    visible: false
                    anchors.right: parent.right; anchors.rightMargin: 14
                    y: topBar.y + topBar.height + 4
                    width: 380; height: Math.min(parent.height - y - 20, hCol.implicitHeight + 24)
                    radius: 18; color: "#121212"; z: 20
                    Flickable {
                        anchors.fill: parent; anchors.margins: 12
                        contentHeight: hCol.implicitHeight
                        clip: true
                        Column {
                            id: hCol
                            width: parent.width
                            spacing: 4
                            RowLayout {
                                width: parent.width
                                Text { Layout.fillWidth: true; text: I18n.t("Histórico de versões"); color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                                IconBtn { glyph: "󰅖"; onClicked: historyPanel.visible = false }
                            }
                            Text {
                                visible: root.versions.length === 0
                                width: parent.width
                                wrapMode: Text.WordWrap
                                text: I18n.t("Ainda sem versões. Uma é guardada a cada 10 minutos de edição.")
                                color: ShellState.textFaint
                                font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                            Repeater {
                                model: root.versions
                                Rectangle {
                                    required property var modelData
                                    width: hCol.width; height: 52; radius: 14
                                    color: vArea.containsMouse ? "#1c1c1e" : "transparent"
                                    Column {
                                        x: 10; anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 20
                                        Text {
                                            text: new Date(parent.parent.modelData.time * 1000).toLocaleString(I18n.locale, ShellState.clock24 ? "d MMM, HH:mm" : "d MMM, h:mm AP")
                                                  + "  ·  " + parent.parent.modelData.words + " " + I18n.t("palavras") + (vArea.containsMouse ? "  ·  " + I18n.t("Restaurar") : "")
                                            color: vArea.containsMouse ? ShellState.accent : "#ffffff"
                                            font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true
                                        }
                                        Text { width: parent.width; elide: Text.ElideRight; text: parent.parent.modelData.preview; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11 }
                                    }
                                    MouseArea { id: vArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.restoreVersion(parent.modelData.file) }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Modelos
        Menu_ {
            id: tplMenu
            x: 220; y: 52
            items: root.templates.map(t => ({ glyph: "󰈛", text: t, act: () => root.newNote(t) }))
        }
        // Corretor: sugestões
        Rectangle {
            id: spellPop
            property int line: -1
            property string word: ""
            property var suggestions: []
            visible: false
            width: 220; height: sCol.implicitHeight + 16
            radius: 16; color: "#121212"; z: 30
            Column {
                id: sCol
                x: 8; y: 8
                width: parent.width - 16
                Text { leftPadding: 10; bottomPadding: 4; text: "“" + spellPop.word + "”"; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                Text { visible: spellPop.suggestions.length === 0; leftPadding: 10; text: I18n.t("Procurando…"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                Repeater {
                    model: spellPop.suggestions
                    MenuItem_ { required property string modelData; text: modelData; onClicked: { spellPop.visible = false; root.replaceWord(spellPop.line, spellPop.word, modelData) } }
                }
                MenuItem_ { glyph: "󰐕"; text: I18n.t("Adicionar ao dicionário"); onClicked: { spellPop.visible = false; speller.write("add " + spellPop.word + "\n") } }
            }
        }
        // Clique fora fecha os menus
        MouseArea {
            anchors.fill: parent
            visible: root.menuOpen || historyPanel.visible
            z: 15
            onClicked: { moreMenu.visible = false; moveMenu.visible = false; iconMenu.visible = false; spellPop.visible = false; tplMenu.visible = false; historyPanel.visible = false }
        }
        // Aviso rápido
        Rectangle {
            visible: root.toast !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            width: toastText.implicitWidth + 32; height: 36; radius: 18
            color: "#1c1c1e"; z: 40
            Text { id: toastText; anchors.centerIn: parent; text: root.toast; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13 }
        }
    }

    // =================================================================
    component IconBtn: Rectangle {
        id: ib
        property string glyph
        property bool active: false
        signal clicked()
        implicitWidth: 34; implicitHeight: 34; radius: 17
        color: ibArea.containsMouse ? "#2c2c2e" : "transparent"
        Text { anchors.centerIn: parent; text: ib.glyph; color: ib.active ? ShellState.accent : "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
        MouseArea { id: ibArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ib.clicked() }
    }
    component Chip: Rectangle {
        id: ch
        property string label
        property bool selected: false
        signal clicked()
        width: chText.implicitWidth + 24; height: 30; radius: 15
        color: selected ? ShellState.accent : chArea.containsMouse ? "#262626" : "#1c1c1e"
        Text { id: chText; anchors.centerIn: parent; text: ch.label; color: ch.selected ? ShellState.onAccent : "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: ch.selected }
        MouseArea { id: chArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ch.clicked() }
    }
    component MenuItem_: Rectangle {
        id: mi
        property string glyph: ""
        property string text
        signal clicked()
        width: parent ? parent.width : 200; height: 34; radius: 12
        color: miArea.containsMouse ? "#1c1c1e" : "transparent"
        Text {
            x: 12; anchors.verticalCenter: parent.verticalCenter
            text: (mi.glyph ? mi.glyph + "  " : "") + mi.text
            color: "#ffffff"
            font.family: ShellState.uiFont; font.pixelSize: 13
        }
        MouseArea { id: miArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mi.clicked() }
    }
    component Menu_: Rectangle {
        id: menu
        property var items: []
        visible: false
        width: 230; height: mCol.implicitHeight + 16
        radius: 16; color: "#121212"; z: 20
        Column {
            id: mCol
            x: 8; y: 8
            width: parent.width - 16
            Repeater {
                model: menu.items
                MenuItem_ { required property var modelData; glyph: modelData.glyph; text: modelData.text; onClicked: { menu.visible = false; modelData.act() } }
            }
        }
    }
}
