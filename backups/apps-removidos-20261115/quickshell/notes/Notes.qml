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
    property var journal: ({ folder: "", streak: 0, today: false, count: 0 })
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
    readonly property bool narrow: win.width < 600
    property bool listShown: false
    onNarrowChanged: listShown = false
    property bool outlineOn: false
    property bool menuOpen: moreMenu.visible || moveMenu.visible || iconMenu.visible || spellPop.visible || tplMenu.visible || cardMenu.visible
    property string toast: ""
    property int words: 0
    property var trashItems: []
    readonly property string script: Paths.lib + "/orbe-notes"
    readonly property string mono: "JetBrainsMono Nerd Font"
    readonly property var currentNote: notes.find(n => n.path === current) ?? null
    property alias blockList: blockList

    IpcHandler {
        target: "notes"
        function toggle(): void { root.shown ? root.close() : root.open() }
        function quick(): void { quickNote.toggle() }
        function focusMode(): void { root.focusMode = !root.focusMode }
        function outline(): void { root.outlineOn = !root.outlineOn }
        function lesson(): void { if (!root.shown) root.open(); root.openLesson() }
        function daily(): void { if (!root.shown) root.open(); root.folder = root.journal.folder; root.openDaily() }
        // Testes
        function openPath(path: string, line: int): void { root.shown = true; root.relist(); root.select(path, line); focusLater.restart() }
        function shownState(): string { return JSON.stringify({ path: root.current, first: blocks.count ? blocks.get(0).t : "", loading: root.loadingPath !== "" }) }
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
            const first = shownNotes[0] ?? notes[0]
            if (first) select(first.path)
            else newNote()
        })
        loadTemplates()
    }
    function close() {
        flush(); dropIfEmpty(); editIndex = -1; clearSel()
        shown = false; current = ""; blocks.clear()
        if (recorder.running || whisper.running) stopDictation()
    }
    property var toastAction: null         // { label, act } — botão no aviso (ex.: Desfazer)
    function say(t, action) { toast = t; toastAction = action ?? null; toastTimer.interval = action ? 6000 : 2600; toastTimer.restart() }
    // A janela acabou de abrir: devolve o foco à linha em edição
    Timer { id: focusLater; interval: 200; onTriggered: if (root.editor) root.editor.forceActiveFocus() }
    Timer { id: toastTimer; interval: 2600; onTriggered: { root.toast = ""; root.toastAction = null } }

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
                    if (d.journal) root.journal = d.journal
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
    // Abrir uma nota: o conteúdo vem do próprio arquivo (cat), e só depois de lido
    // a nota aparece e aceita edição — assim nunca mostra (nem grava por cima) o
    // texto de outra nota
    property string loadingPath: ""
    property string pendingTitle: ""
    function select(p, line) {
        if (narrow) listShown = false
        if (p !== current) {
            flush(); dropIfEmpty()
            editIndex = -1; clearSel()
            current = p
            loadingPath = p
            blocks.clear(); blocks.append({ t: "" })
            reader.line = line === undefined ? -2 : line
            reader.command = ["cat", "--", p]
            reader.running = true
            return
        }
        afterLoad(line)
    }
    function afterLoad(line) {
        if (line !== undefined && line >= 0) edit(Math.min(line, blocks.count - 1), 1e9)
        else if (blocks.count === 1 && blocks.get(0).t === "") edit(0, 0)
    }
    Process {
        id: reader
        property int line: -2
        stdout: StdioCollector {
            onStreamFinished: {
                const want = reader.command[2]
                if (root.current !== want) return          // trocou de nota enquanto lia
                root.setText(text.replace(/\n$/, ""))
                root.undoStack = []; root.redoStack = []; root.lastSnap = root.textOf()
                root.folded = ({}); root.updateMasks()
                root.dirty = false
                root.loadingPath = ""
                // Nota criada por um link [[…]]: o título entra depois de ler o arquivo
                if (root.pendingTitle) { blocks.setProperty(0, "t", root.pendingTitle); root.pendingTitle = ""; root.updateMasks(); root.changed() }
                root.afterLoad(reader.line === -2 ? undefined : reader.line)
            }
        }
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
        if (!dirty || !current || loadingPath) return
        noteFile.setText(textOf() + "\n")
        dirty = false
        Quickshell.execDetached([script, "snapshot", current])     // histórico (no máximo 1 a cada 10 min)
    }
    // Nota nova que ficou em branco: some. Quem decide é o arquivo no disco (se a
    // nota tem conteúdo lá, nunca é apagada, mesmo que a tela ainda não tenha carregado)
    function dropIfEmpty() {
        if (current && !dirty && !loadingPath && textOf().trim() === "") Quickshell.execDetached([script, "drop-if-empty", current])
    }
    Timer { id: wordsLater; interval: 800; onTriggered: root.countWords() }
    function countWords() { words = textOf().split(/\s+/).filter(w => /[\wÀ-ÿ]/.test(w)).length }

    function removeNote(path) {
        const p = path || current
        if (!p) return
        const wasCurrent = p === current
        if (wasCurrent) { flush(); current = ""; blocks.clear(); dirty = false; editIndex = -1 }
        run(["sh-trash", p], () => {
            say(I18n.t("Nota apagada"), { label: I18n.t("Desfazer"), act: () => root.undoRemove(p) })
            relist(() => { if (wasCurrent) { if (shownNotes.length) select(shownNotes[0].path); else if (notes.length) select(notes[0].path) } })
        })
    }
    // Desfazer: a nota mais recente com esse caminho volta da lixeira
    function undoRemove(p) {
        run(["trash"], r => {
            let l = []
            try { l = JSON.parse(r) } catch (e) {}
            const it = l.find(x => x.path === p)
            if (it) untrash(it.id)
        })
    }
    function purgeTrash(id) { run(["purge", id], () => loadTrash()) }
    function emptyTrash() { run(["empty-trash"], () => { loadTrash(); say(I18n.t("Lixeira esvaziada")) }) }
    function relTime(t) {
        const s = Date.now() / 1000 - t
        if (s < 60) return I18n.t("agora")
        const ago = v => I18n.isPortuguese ? "há " + v : v + " ago"
        if (s < 3600) return ago(Math.floor(s / 60) + " min")
        const d = new Date(t * 1000), today = new Date()
        if (d.toDateString() === today.toDateString()) return ago(Math.floor(s / 3600) + " h")
        const y = new Date(today); y.setDate(today.getDate() - 1)
        if (d.toDateString() === y.toDateString()) return I18n.t("ontem")
        if (s < 6 * 86400) return d.toLocaleDateString(I18n.locale, "dddd")
        return d.toLocaleDateString(I18n.locale, d.getFullYear() === today.getFullYear() ? "d MMM" : "d MMM yyyy")
    }
    property var cardMenuNote: null        // clique direito numa nota da lista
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
        if (slashLine >= 0 && slashLine !== editIndex) slashLine = -1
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
            slashCheck(i, text)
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
        if (slashKey(e)) { e.accepted = true; return }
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
    // Barra de formatação: envolve a seleção (negrito, itálico…) ou muda o tipo da linha
    function wrapSel(a, b) {
        const ed = editor
        if (!ed) return
        const s0 = ed.selectionStart, s1 = ed.selectionEnd
        const sel = ed.text.slice(s0, s1)
        b = b ?? a
        // Já formatado: tira a marcação
        if (sel.startsWith(a) && sel.endsWith(b) && sel.length >= a.length + b.length) {
            ed.remove(s0, s1); ed.insert(s0, sel.slice(a.length, sel.length - b.length))
            ed.select(s0, s1 - a.length - b.length)
            return
        }
        ed.remove(s0, s1); ed.insert(s0, a + sel + b)
        ed.select(s0 + a.length, s0 + a.length + sel.length)
    }
    function linkSel() {
        const ed = editor
        if (!ed) return
        const s0 = ed.selectionStart, s1 = ed.selectionEnd
        const sel = ed.text.slice(s0, s1)
        ed.remove(s0, s1); ed.insert(s0, "[" + sel + "]()")
        ed.cursorPosition = s0 + sel.length + 3
    }
    readonly property var lineKindRe: /^(\s*)(#{1,3}\s+|- \[[ xX]\] |[-*] |\d+\. |> )?/
    function setLineType(prefix) {
        const ed = editor
        if (!ed) return
        const m = ed.text.match(lineKindRe)
        const cur = m[2] ?? ""
        const body = ed.text.slice(m[0].length)
        const pos = ed.cursorPosition - m[0].length
        const np = cur.trim() === prefix.trim() ? "" : prefix      // de novo = volta a texto
        ed.text = m[1] + np + body
        ed.cursorPosition = Math.max(0, m[1].length + np.length + pos)
    }

    // Menu "/": digite / numa linha vazia e escolha o que inserir
    property int slashLine: -1
    property string slashQuery: ""
    property int slashSel: 0
    readonly property var slashItems: [
        { g: "󰉫", t: I18n.t("Título"), k: "titulo heading h1", act: () => setSlashLine("# ") },
        { g: "󰉬", t: I18n.t("Subtítulo"), k: "subtitulo heading h2", act: () => setSlashLine("## ") },
        { g: "󰄲", t: I18n.t("Checklist"), k: "checklist tarefa todo", act: () => setSlashLine("- [ ] ") },
        { g: "󰉹", t: I18n.t("Lista"), k: "lista bullet", act: () => setSlashLine("- ") },
        { g: "󰉻", t: I18n.t("Lista numerada"), k: "numerada numbered", act: () => setSlashLine("1. ") },
        { g: "󰝗", t: I18n.t("Citação"), k: "citacao quote", act: () => setSlashLine("> ") },
        { g: "󰘦", t: I18n.t("Bloco de código"), k: "codigo code", act: () => slashLines(["```", "", "```"], 1) },
        { g: "󰓫", t: I18n.t("Tabela"), k: "tabela table", act: () => slashLines(["| " + I18n.t("Coluna") + " 1 | " + I18n.t("Coluna") + " 2 | " + I18n.t("Coluna") + " 3 |", "| --- | --- | --- |", "|  |  |  |"], 2) },
        { g: "󰇜", t: I18n.t("Linha divisória"), k: "linha divisor divider rule", act: () => slashLines(["---", ""], 1) },
        { g: "󰃭", t: I18n.t("Data de hoje"), k: "data hoje date today", act: () => setSlashLine(new Date().toLocaleDateString(I18n.locale, "dddd, d 'de' MMMM 'de' yyyy").replace(/^./, c => c.toUpperCase()) + " ") },
        { g: "󰥔", t: I18n.t("Hora"), k: "hora time", act: () => setSlashLine(new Date().toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP") + " ") },
        { g: "󰌹", t: I18n.t("Link para outra nota"), k: "link nota wiki", act: () => setSlashLine("[[", 2) },
        { g: "󰋩", t: I18n.t("Imagem da área de transferência"), k: "imagem image foto colar", act: () => { setSlashLine(""); paster.target = editor; paster.running = true } },
        { g: "󰀠", t: I18n.t("Lembrete"), k: "lembrete reminder alarme", act: () => setSlashLine("- [ ]  @" + I18n.t("amanhã 9h"), 6) }
    ]
    readonly property var slashShown: {
        const q = plain(slashQuery)
        if (!q) return slashItems
        // Primeiro os que começam com o que foi digitado, depois os que só contêm
        const starts = slashItems.filter(x => plain(x.t).startsWith(q) || x.k.split(" ").some(k => k.startsWith(q)))
        return starts.concat(slashItems.filter(x => !starts.includes(x) && (plain(x.t).includes(q) || x.k.includes(q))))
    }
    function slashCheck(i, text) {
        const m = text.match(/^\/([^\s/]{0,20})$/)
        if (m && i === editIndex) { slashLine = i; slashQuery = m[1]; slashSel = 0 }
        else if (slashLine >= 0) slashLine = -1
    }
    function setSlashLine(text, cursor) {
        const i = slashLine
        slashLine = -1
        if (i < 0) return
        checkpoint()
        blocks.setProperty(i, "t", text)
        updateMasks(); changed()
        editIndex = -1
        edit(i, cursor ?? text.length)
    }
    function slashLines(lines, focusOffset) {
        const i = slashLine
        slashLine = -1
        if (i < 0) return
        checkpoint()
        blocks.setProperty(i, "t", lines[0])
        for (let k = 1; k < lines.length; k++) blocks.insert(i + k, { t: lines[k] })
        updateMasks(); changed()
        editIndex = -1
        edit(i + focusOffset, 1e9)
    }
    function slashKey(e) {
        if (slashLine < 0 || slashShown.length === 0) return false
        if (e.key === Qt.Key_Down) { slashSel = (slashSel + 1) % slashShown.length; return true }
        if (e.key === Qt.Key_Up) { slashSel = (slashSel - 1 + slashShown.length) % slashShown.length; return true }
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Tab) { slashShown[Math.min(slashSel, slashShown.length - 1)].act(); return true }
        if (e.key === Qt.Key_Escape) { slashLine = -1; return true }
        return false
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
        command: [Paths.lib + "/orbe-spell"]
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
        // A primeira linha é o título da nota (mesmo sem #)
        if (i === 0 && t.trim() !== "" && !/^\s*([-*>]|\d+\.|!\[|\|)/.test(t)) return { kind: "heading", level: 1, html: inline(t), title: true }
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
    function sizeFor(level) { return level === 1 ? 26 : level === 2 ? 20 : level === 3 ? 17 : 15 }
    function openLink(link) {
        if (link.startsWith("tag:")) { query = "#" + link.slice(4); search.text = query; return }
        if (link.startsWith("note:")) {
            const name = link.slice(5)
            const n = notes.find(x => bare(x.title) === bare(name) || plain(x.name) === plain(name))
            if (n) { select(n.path); return }
            // Ainda não existe: cria com esse título
            flush(); dropIfEmpty()
            run(["new", folder.startsWith("__") ? "" : folder], p => { pendingTitle = "# " + name; select(p, 0); relist() })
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

    // Diário: humor do dia ("Humor: 🙂") e sequência de dias
    readonly property bool inJournal: !!currentNote && journal.folder !== "" && currentNote.folder === journal.folder
    readonly property var moods: ["😞", "😕", "😐", "🙂", "😄"]
    property int moodVersion: 0
    readonly property string mood: {
        moodVersion
        for (let i = 0; i < Math.min(blocks.count, 6); i++) {
            const m = blocks.get(i).t.match(/^(?:Humor|Mood):\s*(\S*)/i)
            if (m) return m[1]
        }
        return ""
    }
    function setMood(e) {
        checkpoint()
        let i = -1
        for (let k = 0; k < Math.min(blocks.count, 6); k++) if (/^(?:Humor|Mood):/i.test(blocks.get(k).t)) { i = k; break }
        const line = I18n.t("Humor:") + " " + e
        if (i >= 0) blocks.setProperty(i, "t", line)
        else { blocks.insert(Math.min(1, blocks.count), { t: line }) }
        updateMasks(); changed(); moodVersion++
    }

    // Aula começando: aviso com "Abrir nota da aula"
    property string lessonWarned: ""
    Timer {
        interval: 60000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: {
            const t = Date.now()
            const e = Info.events.find(x => !x.allDay && t >= x.start && t - x.start < 5 * 60000 && /^\s*aulas?\b/i.test(x.title))
            if (!e) return
            const k = e.start + "|" + e.title
            if (root.lessonWarned === k) return
            root.lessonWarned = k
            const who = e.title.replace(/^\s*aulas?\s*(de\s+|com\s+)?/i, "").replace(/\(.*?\)/g, "").trim()
            Quickshell.execDetached(["sh", "-c", 'a=$(notify-send -a "Orbe Notas" -i accessories-text-editor -A open="$3" "$1" "$2"); [ "$a" = open ] && qs ipc call notes lesson',
                "sh", I18n.t("Aula começou") + (who ? " · " + who : ""), I18n.t("Anote o que vocês veem e o dever de casa"), I18n.t("Abrir nota da aula")])
        }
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
        color: "#000000"
        onVisibleChanged: if (!visible && root.shown) root.close()

        Shortcut { sequence: "Ctrl+N"; onActivated: root.newNote() }
        Shortcut { sequence: "Ctrl+F"; onActivated: { root.focusMode = false; search.forceActiveFocus() } }
        Shortcut { sequence: "Ctrl+Shift+F"; onActivated: root.focusMode = !root.focusMode }
        Shortcut { sequence: "Ctrl+D"; onActivated: root.dictateIntoNote() }
        Shortcut { sequence: "Ctrl+Del"; onActivated: root.removeNote() }

        // Recebe o teclado quando nenhuma linha está em edição (seleção, Esc, desfazer)
        Item {
            id: keyCatcher
            Keys.onPressed: e => root.selKey(e)
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ============ Esquerda: busca, pastas, etiquetas, notas ============
            // painel flutuante no estilo do macOS Tahoe
            Rectangle {
                visible: !root.focusMode && (!root.narrow || root.listShown)
                Layout.preferredWidth: win.width >= 1000 ? 300 : 230
                Layout.maximumWidth: win.width >= 1000 ? 300 : 230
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
                anchors.margins: 10
                anchors.topMargin: 12
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        leftPadding: 4
                        text: I18n.t("Notas")
                        color: ShellState.fg
                        font.family: ShellState.uiFont; font.pixelSize: 20; font.bold: true
                    }
                    IconBtn { glyph: "󰃭"; tip: I18n.t("Diário de hoje"); onClicked: root.openDaily() }
                    IconBtn { glyph: "󰈛"; tip: I18n.t("Nova nota de um modelo"); onClicked: { root.loadTemplates(); tplMenu.visible = !tplMenu.visible } }
                    IconBtn { glyph: "󰎜"; tip: I18n.t("Nova nota (Ctrl+N)"); onClicked: root.newNote() }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30; radius: 8
                    color: Qt.alpha(ShellState.fg, 0.07)
                    Text { x: 9; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: ShellState.textFaint; font.family: root.mono; font.pixelSize: 15 }
                    TextInput {
                        id: search
                        anchors.fill: parent; anchors.leftMargin: 30; anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        color: ShellState.fg
                        font.family: ShellState.uiFont; font.pixelSize: 13
                        clip: true
                        onTextChanged: root.query = text
                        Keys.onEscapePressed: { text = ""; keyCatcher.forceActiveFocus() }
                        Text { anchors.verticalCenter: parent.verticalCenter; visible: !search.text; text: I18n.t("Buscar (ou #etiqueta)"); color: ShellState.textFaint; font: search.font }
                    }
                }

                // Pastas (lista, como no Apple Notas)
                Column {
                    Layout.fillWidth: true
                    spacing: 1
                    readonly property var counts: {
                        const c = { "": 0, __pinned: 0 }
                        for (const n of root.notes) {
                            if (n.vault) continue
                            c[""]++
                            if (n.pinned) c.__pinned++
                            c[n.folder] = (c[n.folder] || 0) + 1
                        }
                        return c
                    }
                    FolderRow { glyph: "󰈙"; label: I18n.t("Todas as notas"); count: parent.counts[""] ?? 0; selected: root.folder === ""; onClicked: root.folder = "" }
                    FolderRow { visible: (parent.counts.__pinned ?? 0) > 0; glyph: "󰐃"; label: I18n.t("Fixadas"); count: parent.counts.__pinned ?? 0; selected: root.folder === "__pinned"; onClicked: root.folder = "__pinned" }
                    FolderRow {
                        glyph: "󰃭"; label: I18n.t("Diário")
                        badge: root.journal.streak > 1 ? "🔥 " + root.journal.streak : ""
                        count: parent.counts[root.journal.folder] ?? 0
                        selected: root.journal.folder !== "" && root.folder === root.journal.folder
                        onClicked: { root.folder = root.journal.folder; root.openDaily() }
                    }
                    Repeater {
                        model: root.folders.filter(f => f !== root.journal.folder)
                        FolderRow { required property string modelData; glyph: "󰉋"; label: modelData; count: parent.counts[modelData] ?? 0; selected: root.folder === modelData; onClicked: root.folder = modelData }
                    }
                    FolderRow {
                        visible: root.vault.exists
                        glyph: root.vault.open ? "󰌿" : "󰌾"; label: I18n.t("Cofre")
                        selected: root.folder === "__vault"
                        onClicked: { if (!root.vault.open) Privacy.openVault(); root.folder = "__vault" }
                    }
                    FolderRow { glyph: "󰩹"; label: I18n.t("Lixeira"); selected: root.folder === "__trash"; onClicked: { root.folder = "__trash"; root.loadTrash() } }
                    // Nova pasta
                    Rectangle {
                        id: newFolder
                        property bool typing: false
                        width: parent.width; height: 30; radius: ShellState.rSm
                        color: nfArea.containsMouse && !typing ? ShellState.s0 : "transparent"
                        Text { visible: !newFolder.typing; x: 10; anchors.verticalCenter: parent.verticalCenter; text: "󰉗  " + I18n.t("Nova pasta"); color: ShellState.textFaint; font.family: root.mono; font.pixelSize: 12 }
                        MouseArea { id: nfArea; visible: !newFolder.typing; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { newFolder.typing = true; folderInput.forceActiveFocus() } }
                        Rectangle {
                            visible: newFolder.typing
                            anchors.fill: parent; radius: ShellState.rSm; color: ShellState.s2
                            TextInput {
                                id: folderInput
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                verticalAlignment: TextInput.AlignVCenter
                                color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12
                                clip: true
                                onAccepted: {
                                    const name = text.trim()
                                    text = ""; newFolder.typing = false
                                    if (name) root.run(["mkdir", name], n => { root.relist(); if (n) root.folder = n })
                                }
                                Keys.onEscapePressed: { text = ""; newFolder.typing = false }
                                onActiveFocusChanged: if (!activeFocus && !text) newFolder.typing = false
                                Text { anchors.verticalCenter: parent.verticalCenter; visible: !folderInput.text; text: I18n.t("Nome da pasta"); color: ShellState.textFaint; font: folderInput.font }
                            }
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
                    implicitHeight: 42; radius: ShellState.rMd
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

                // Lixeira: esvaziar
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.folder === "__trash" && root.trashItems.length > 0
                    Text {
                        Layout.fillWidth: true
                        leftPadding: 4
                        text: root.trashItems.length + " " + (root.trashItems.length === 1 ? I18n.t("nota na lixeira") : I18n.t("notas na lixeira"))
                        color: ShellState.textFaint
                        font.family: ShellState.uiFont; font.pixelSize: 11
                    }
                    Text {
                        text: emptyArm.running ? I18n.t("Clique de novo para apagar tudo") : "󰆴 " + I18n.t("Esvaziar")
                        color: ShellState.red
                        font.family: ShellState.uiFont; font.pixelSize: 11; font.bold: emptyArm.running
                        Timer { id: emptyArm; interval: 3000 }
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { if (emptyArm.running) { emptyArm.stop(); root.emptyTrash() } else emptyArm.start() }
                        }
                    }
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
                        height: cardCol.implicitHeight + 18; radius: ShellState.rMd
                        color: sel ? ShellState.s2 : nArea.containsMouse ? ShellState.s0 : "transparent"
                        MouseArea {
                            id: nArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: m => {
                                if (card.trash) return
                                if (m.button === Qt.RightButton) {
                                    root.cardMenuNote = card.modelData
                                    const pt = mapToItem(null, m.x, m.y)
                                    cardMenu.x = Math.min(pt.x, win.width - cardMenu.width - 10); cardMenu.y = Math.min(pt.y, win.height - cardMenu.height - 10)
                                    cardMenu.visible = true
                                } else root.select(card.modelData.path)
                            }
                        }
                        Text {
                            id: icon
                            visible: (card.modelData.icon ?? "") !== ""
                            x: 10; y: 10
                            text: card.modelData.icon ?? ""
                            font.pixelSize: 18
                        }
                        ColumnLayout {
                            id: cardCol
                            y: 9
                            x: icon.visible ? 38 : 12
                            width: parent.width - x - (actions.visible ? actions.width + 14 : 12)
                            spacing: 2
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 5
                                Text { visible: card.modelData.pinned ?? false; text: "󰐃"; color: ShellState.accent; font.family: root.mono; font.pixelSize: 11 }
                                Text { visible: card.modelData.vault ?? false; text: "󰌾"; color: ShellState.accent; font.family: root.mono; font.pixelSize: 11 }
                                Text {
                                    Layout.fillWidth: true
                                    text: card.modelData.title || I18n.t("Nota nova")
                                    elide: Text.ElideRight
                                    color: card.modelData.title ? ShellState.fg : ShellState.textDim
                                    font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Text {
                                    text: card.trash ? I18n.t("Apagada") + " " + (card.modelData.deleted ?? "").replace("T", " ").slice(0, 16)
                                        : root.relTime(card.modelData.mtime) + (card.modelData.folder && root.folder !== card.modelData.folder ? "  ·  " + card.modelData.folder : "")
                                    color: ShellState.textFaint
                                    font.family: ShellState.uiFont; font.pixelSize: 11
                                }
                                Rectangle {
                                    visible: (card.modelData.total ?? 0) > 0
                                    implicitWidth: cText.implicitWidth + 10; implicitHeight: 16; radius: 8
                                    color: card.modelData.done === card.modelData.total ? Qt.alpha(ShellState.green, 0.2) : ShellState.s2
                                    Text {
                                        id: cText
                                        anchors.centerIn: parent
                                        text: "󰄬 " + card.modelData.done + "/" + card.modelData.total
                                        color: card.modelData.done === card.modelData.total ? ShellState.green : ShellState.textDim
                                        font.family: ShellState.uiFont; font.pixelSize: 10
                                    }
                                }
                                Item { Layout.fillWidth: true }
                            }
                            Text {
                                visible: (card.modelData.preview ?? "") !== ""
                                Layout.fillWidth: true
                                text: card.modelData.preview ?? ""
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                color: ShellState.textDim
                                font.family: ShellState.uiFont; font.pixelSize: 11
                            }
                        }
                        // Ações ao passar o mouse
                        Row {
                            id: actions
                            visible: nArea.containsMouse || card.trash && nArea.containsMouse
                            anchors.right: parent.right; anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            MiniBtn { visible: card.trash; glyph: "󰑓"; tip: I18n.t("Restaurar"); onClicked: root.untrash(card.modelData.id) }
                            MiniBtn { visible: card.trash; glyph: "󰆴"; danger: true; tip: I18n.t("Apagar de vez"); onClicked: root.purgeTrash(card.modelData.id) }
                            MiniBtn { visible: !card.trash; glyph: "󰩹"; danger: true; tip: I18n.t("Apagar"); onClicked: root.removeNote(card.modelData.path) }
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
            }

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
                    IconBtn { visible: root.narrow && !root.focusMode; glyph: "󰍜"; tip: I18n.t("Notas"); active: root.listShown; onClicked: root.listShown = !root.listShown }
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
                        color: root.dictating ? ShellState.red : dArea.containsMouse ? ShellState.s4 : "transparent"
                        Behavior on implicitWidth { NumberAnimation { duration: 150 } }
                        Text {
                            id: dictText
                            anchors.centerIn: parent
                            text: root.dictating ? "󰍬 " + Math.floor((root.dictNow - root.dictStart) / 1000) + "s · " + I18n.t("parar")
                                : root.transcribing ? "󰔟 " + I18n.t("Escrevendo…") : "󰍬"
                            color: ShellState.fg
                            font.family: root.dictating || root.transcribing ? ShellState.uiFont : root.mono
                            font.pixelSize: root.dictating || root.transcribing ? 12 : 16
                        }
                        MouseArea { id: dArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.dictateIntoNote() }
                    }
                    IconBtn { glyph: root.currentNote?.pinned ? "󰐃" : "󰤰"; tip: root.currentNote?.pinned ? I18n.t("Desafixar") : I18n.t("Fixar no topo"); active: root.currentNote?.pinned ?? false; onClicked: root.togglePin() }
                    IconBtn { glyph: "󰉒"; tip: I18n.t("Mover para pasta"); onClicked: moveMenu.visible = !moveMenu.visible }
                    IconBtn { glyph: "󰙅"; tip: I18n.t("Sumário"); active: root.outlineOn; onClicked: root.outlineOn = !root.outlineOn }
                    IconBtn { glyph: root.focusMode ? "󰘕" : "󰘖"; tip: I18n.t("Modo foco (Ctrl+Shift+F)"); active: root.focusMode; onClicked: root.focusMode = !root.focusMode }
                    IconBtn { glyph: "󰩹"; tip: I18n.t("Apagar nota"); onClicked: root.removeNote() }
                    IconBtn { glyph: "󰇙"; tip: I18n.t("Mais"); onClicked: moreMenu.visible = !moreMenu.visible }
                }

                // Diário: humor e dias seguidos
                Item {
                    id: moodBar
                    anchors.top: topBar.bottom
                    anchors.left: parent.left; anchors.right: parent.right
                    height: root.inJournal ? 48 : 0
                    visible: root.inJournal
                    Row {
                        x: 40; anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Como foi o dia?"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12; rightPadding: 6 }
                        Repeater {
                            model: root.moods
                            Rectangle {
                                required property string modelData
                                readonly property bool on: root.mood === modelData
                                anchors.verticalCenter: parent.verticalCenter
                                width: 36; height: 36; radius: 18
                                color: on ? Qt.rgba(ShellState.accent.r, ShellState.accent.g, ShellState.accent.b, 0.25) : mdA.containsMouse ? ShellState.s2 : "transparent"
                                border.width: on ? 1 : 0; border.color: ShellState.accent
                                Text { anchors.centerIn: parent; text: parent.modelData; font.pixelSize: 19; opacity: parent.on || root.mood === "" || mdA.containsMouse ? 1 : 0.45 }
                                MouseArea { id: mdA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setMood(parent.modelData) }
                            }
                        }
                        Text {
                            visible: root.journal.streak > 0
                            anchors.verticalCenter: parent.verticalCenter
                            leftPadding: 14
                            text: "🔥 " + root.journal.streak + " " + (root.journal.streak === 1 ? I18n.t("dia seguido") : I18n.t("dias seguidos"))
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                    }
                }

                RowLayout {
                    anchors.top: moodBar.bottom; anchors.topMargin: 4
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
                                x: 26; y: 8
                                text: I18n.t("Título")
                                color: ShellState.s5
                                font.family: ShellState.uiFont; font.pixelSize: 26; font.bold: true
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
                        radius: ShellState.rLg
                        color: ShellState.s0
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
                                    color: oArea.containsMouse ? ShellState.accent : modelData.level === 1 ? ShellState.fg : ShellState.fgSoft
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
                        { glyph: "󰩹", text: I18n.t("Apagar nota") + "  (Ctrl+Del)", act: () => root.removeNote() }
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
                    radius: ShellState.rLg; color: ShellState.s1; z: 20
                    Grid {
                        id: iconGrid
                        x: 8; y: 8
                        columns: 8
                        Repeater {
                            model: ["", "📚", "✏️", "📝", "📌", "⭐", "💡", "✅", "📅", "🎓", "🧑‍🏫", "💰", "🏠", "🛒", "❤️", "🎵", "🎮", "✈️", "🍳", "💪", "🧠", "📷", "🔒", "🌱"]
                            Rectangle {
                                required property string modelData
                                width: 38; height: 38; radius: ShellState.rSm
                                color: eArea.containsMouse ? ShellState.s4 : "transparent"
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
                    radius: ShellState.rLg; color: ShellState.s1; z: 20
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
                                Text { Layout.fillWidth: true; text: I18n.t("Histórico de versões"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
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
                                    width: hCol.width; height: 52; radius: ShellState.rMd
                                    color: vArea.containsMouse ? ShellState.s2 : "transparent"
                                    Column {
                                        x: 10; anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 20
                                        Text {
                                            text: new Date(parent.parent.modelData.time * 1000).toLocaleString(I18n.locale, ShellState.clock24 ? "d MMM, HH:mm" : "d MMM, h:mm AP")
                                                  + "  ·  " + parent.parent.modelData.words + " " + I18n.t("palavras") + (vArea.containsMouse ? "  ·  " + I18n.t("Restaurar") : "")
                                            color: vArea.containsMouse ? ShellState.accent : ShellState.fg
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

        // Barra de formatação (aparece ao selecionar texto numa linha)
        Rectangle {
            id: formatBar
            readonly property var ed: root.editor
            readonly property bool hasSel: ed !== null && ed.selectedText.length > 0
            readonly property point at: {
                if (!hasSel) return Qt.point(0, 0)
                ed.selectionStart; ed.selectionEnd
                const r = ed.positionToRectangle(ed.selectionStart)
                return ed.mapToItem(null, r.x, r.y)
            }
            visible: hasSel && !root.menuOpen
            x: Math.max(8, Math.min(at.x - 30, win.width - width - 8))
            y: at.y - height - 8 < 50 ? at.y + 30 : at.y - height - 8
            width: fRow.implicitWidth + 12; height: 40; radius: 20
            color: ShellState.s2; z: 45
            border.width: 1; border.color: ShellState.s4
            Row {
                id: fRow
                anchors.centerIn: parent
                spacing: 0
                FmtBtn { label: "B"; bold: true; tip: I18n.t("Negrito (Ctrl+B)"); onClicked: root.wrapSel("**") }
                FmtBtn { label: "I"; italic: true; tip: I18n.t("Itálico (Ctrl+I)"); onClicked: root.wrapSel("*") }
                FmtBtn { label: "S"; strike: true; tip: I18n.t("Riscado"); onClicked: root.wrapSel("~~") }
                FmtBtn { glyph: "󰅩"; tip: I18n.t("Código"); onClicked: root.wrapSel("`") }
                FmtBtn { glyph: "󰌹"; tip: I18n.t("Link"); onClicked: root.linkSel() }
                Rectangle { width: 1; height: 22; anchors.verticalCenter: parent.verticalCenter; color: ShellState.s5 }
                FmtBtn { label: "H1"; tip: I18n.t("Título"); onClicked: root.setLineType("# ") }
                FmtBtn { label: "H2"; tip: I18n.t("Subtítulo"); onClicked: root.setLineType("## ") }
                FmtBtn { glyph: "󰉹"; tip: I18n.t("Lista"); onClicked: root.setLineType("- ") }
                FmtBtn { glyph: "󰄲"; tip: I18n.t("Checklist"); onClicked: root.setLineType("- [ ] ") }
                FmtBtn { glyph: "󰝗"; tip: I18n.t("Citação"); onClicked: root.setLineType("> ") }
            }
        }
        // Menu "/" (inserir)
        Rectangle {
            id: slashPop
            readonly property point at: {
                if (root.slashLine < 0 || !root.editor) return Qt.point(0, 0)
                root.slashQuery
                return root.editor.mapToItem(null, 0, root.editor.height)
            }
            visible: root.slashLine >= 0 && root.slashShown.length > 0
            x: Math.max(8, Math.min(at.x, win.width - width - 8))
            y: at.y + height + 6 > win.height ? at.y - height - 34 : at.y + 4
            width: 260; height: Math.min(340, spCol.implicitHeight + 16)
            radius: ShellState.rMd; color: ShellState.s1; z: 45
            border.width: 1; border.color: ShellState.s2
            Flickable {
                id: spFlick
                anchors.fill: parent; anchors.margins: 8
                contentHeight: spCol.implicitHeight
                clip: true
                Column {
                    id: spCol
                    width: parent.width
                    Text { leftPadding: 10; bottomPadding: 4; text: I18n.t("Inserir"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                    Repeater {
                        model: root.slashShown
                        Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool hi: index === root.slashSel
                            width: spCol.width; height: 34; radius: ShellState.rSm
                            color: hi ? ShellState.s4 : spArea.containsMouse ? ShellState.s2 : "transparent"
                            onHiChanged: if (hi) { const yy = y; if (yy < spFlick.contentY) spFlick.contentY = yy; else if (yy + height > spFlick.contentY + spFlick.height) spFlick.contentY = yy + height - spFlick.height }
                            Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData.g; color: ShellState.accent; font.family: root.mono; font.pixelSize: 15 }
                            Text { x: 38; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData.t; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            MouseArea { id: spArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.modelData.act() }
                        }
                    }
                }
            }
        }
        // Clique direito numa nota da lista
        Menu_ {
            id: cardMenu
            items: !root.cardMenuNote ? [] : [
                { glyph: "󰈈", text: I18n.t("Abrir"), act: () => root.select(root.cardMenuNote.path) },
                { glyph: root.cardMenuNote.pinned ? "󰐄" : "󰐃", text: root.cardMenuNote.pinned ? I18n.t("Desafixar") : I18n.t("Fixar"),
                  act: () => root.run(["pin", root.cardMenuNote.path], () => root.relist()) },
                { glyph: "󰩹", text: I18n.t("Apagar"), act: () => root.removeNote(root.cardMenuNote.path) }
            ]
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
            radius: ShellState.rMd; color: ShellState.s1; z: 30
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
            onClicked: { moreMenu.visible = false; moveMenu.visible = false; iconMenu.visible = false; spellPop.visible = false; tplMenu.visible = false; historyPanel.visible = false; cardMenu.visible = false }
        }
        // Aviso rápido
        Rectangle {
            visible: root.toast !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            width: toastRow.implicitWidth + 32; height: 38; radius: 19
            color: ShellState.s2; z: 40
            Row {
                id: toastRow
                anchors.centerIn: parent
                spacing: 14
                Text { id: toastText; anchors.verticalCenter: parent.verticalCenter; text: root.toast; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                Text {
                    visible: root.toastAction !== null
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.toastAction?.label ?? ""
                    color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: { const a = root.toastAction; root.toast = ""; root.toastAction = null; if (a) a.act() } }
                }
            }
        }
    }

    // =================================================================
    component IconBtn: Rectangle {
        id: ib
        property string glyph
        property string tip: ""
        property bool active: false
        signal clicked()
        implicitWidth: 34; implicitHeight: 34; radius: 17
        color: ibArea.containsMouse ? ShellState.s4 : "transparent"
        Text { anchors.centerIn: parent; text: ib.glyph; color: ib.active ? ShellState.accent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
        property bool tipShown: false
        MouseArea {
            id: ibArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: { ib.tipShown = false; ib.clicked() }
            onContainsMouseChanged: { ib.tipShown = false; if (containsMouse && ib.tip) tipDelay.restart(); else tipDelay.stop() }
        }
        // Nome do botão (depois de um instante com o mouse em cima)
        Timer { id: tipDelay; interval: 450; onTriggered: ib.tipShown = true }
        Rectangle {
            visible: ib.tipShown && ibArea.containsMouse
            anchors.top: parent.bottom; anchors.topMargin: 6
            x: Math.min(0, (parent.width - width) / 2)
            width: tipT.implicitWidth + 18; height: 26; radius: 13
            color: ShellState.s4; z: 60
            Text { id: tipT; anchors.centerIn: parent; text: ib.tip; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11 }
        }
    }
    component FolderRow: Rectangle {
        id: fr
        property string glyph
        property string label
        property int count: -1
        property string badge: ""
        property bool selected: false
        signal clicked()
        width: parent ? parent.width : 200
        height: visible ? 30 : 0
        radius: 8
        color: selected ? Qt.alpha(ShellState.fg, ShellState.light ? 0.10 : 0.12) : frArea.containsMouse ? Qt.alpha(ShellState.fg, 0.05) : "transparent"
        // pastas amarelas, como no Apple Notas
        Text { id: frG; x: 8; width: 18; horizontalAlignment: Text.AlignHCenter; anchors.verticalCenter: parent.verticalCenter; text: fr.glyph; color: "#ffb340"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
        Text {
            anchors.left: frG.right; anchors.leftMargin: 10
            anchors.right: frC.left; anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: fr.label + (fr.badge ? "  " + fr.badge : "")
            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.weight: fr.selected ? Font.Medium : Font.Normal
        }
        Text { id: frC; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; visible: fr.count > 0; text: fr.count; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
        MouseArea { id: frArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: fr.clicked() }
    }
    component FmtBtn: Rectangle {
        id: fb
        property string label: ""
        property string glyph: ""
        property string tip: ""
        property bool bold: false
        property bool italic: false
        property bool strike: false
        signal clicked()
        width: 34; height: 34; radius: 17
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        color: fbArea.containsMouse ? ShellState.s4 : "transparent"
        Text {
            anchors.centerIn: parent
            text: fb.glyph || fb.label
            color: ShellState.fg
            font.family: fb.glyph ? "JetBrainsMono Nerd Font" : ShellState.uiFont
            font.pixelSize: fb.glyph ? 15 : 13
            font.bold: fb.bold || fb.label.startsWith("H"); font.italic: fb.italic; font.strikeout: fb.strike
        }
        // Não tira o foco da linha (a seleção continua)
        MouseArea { id: fbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: fb.clicked() }
        Rectangle {
            visible: fbArea.containsMouse && fb.tip !== ""
            anchors.bottom: parent.top; anchors.bottomMargin: 6; anchors.horizontalCenter: parent.horizontalCenter
            width: fbT.implicitWidth + 16; height: 24; radius: 12; color: ShellState.s4
            Text { id: fbT; anchors.centerIn: parent; text: fb.tip; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11 }
        }
    }
    component MiniBtn: Rectangle {
        id: mb
        property string glyph
        property string tip: ""
        property bool danger: false
        signal clicked()
        width: 28; height: 28; radius: 14
        color: mbArea.containsMouse ? (danger ? Qt.alpha(ShellState.red, 0.22) : ShellState.s4) : ShellState.s1
        Text { anchors.centerIn: parent; text: mb.glyph; color: mb.danger && mbArea.containsMouse ? ShellState.red : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13 }
        MouseArea { id: mbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mb.clicked() }
    }
    component Chip: Rectangle {
        id: ch
        property string label
        property bool selected: false
        signal clicked()
        width: chText.implicitWidth + 24; height: 30; radius: 15
        color: selected ? ShellState.accent : chArea.containsMouse ? ShellState.s3 : ShellState.s2
        Text { id: chText; anchors.centerIn: parent; text: ch.label; color: ch.selected ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: ch.selected }
        MouseArea { id: chArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ch.clicked() }
    }
    component MenuItem_: Rectangle {
        id: mi
        property string glyph: ""
        property string text
        signal clicked()
        width: parent ? parent.width : 200; height: 34; radius: ShellState.rSm
        color: miArea.containsMouse ? ShellState.s2 : "transparent"
        Text {
            x: 12; anchors.verticalCenter: parent.verticalCenter
            text: (mi.glyph ? mi.glyph + "  " : "") + mi.text
            color: ShellState.fg
            font.family: ShellState.uiFont; font.pixelSize: 13
        }
        MouseArea { id: miArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mi.clicked() }
    }
    component Menu_: Rectangle {
        id: menu
        property var items: []
        visible: false
        width: 230; height: mCol.implicitHeight + 16
        radius: ShellState.rMd; color: ShellState.s1; z: 20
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
