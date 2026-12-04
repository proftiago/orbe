// App Arquivos, no formato do resto do sistema (preto, minimalista, Android),
// com as visualizações do Finder do macOS: Ícones, Lista, Colunas e Galeria.
// Abas, busca, pendrives/discos, pré-visualização (painel e "espaço" para ver
// rápido), compactar/extrair, lixeira e desfazer.
//
// Abre com `qs ipc call files open [pasta]` (SUPER + E e "abrir pasta" nos
// outros apps). O trabalho com arquivos fica no ~/.config/hypr/scripts/files.py,
// que roda junto e conversa por JSON (uma mensagem por linha).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Scope {
    id: fm
    property bool open: false
    readonly property var fmRef: fm
    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string script: Paths.lib + "/files.py"
    readonly property string home: Quickshell.env("HOME")

    IpcHandler {
        target: "files"
        // Aceita caminho, file:// ou vazio (pasta pessoal)
        function open(target: string): void {
            let p = (target || "").trim()
            if (p.startsWith("file://")) p = decodeURIComponent(p.slice(7))
            if (!p) p = fm.home
            fm.open = true
            if (fm.tabs.length === 0) fm.newTab(p)
            else fm.navigate(p)
        }
        function toggle(): void { fm.open = !fm.open; if (fm.open && fm.tabs.length === 0) fm.newTab(fm.home) }
        // Abre o conteúdo de um compactado (.zip, .rar, .7z…) na pasta dele
        function archive(file: string): void {
            let p = (file || "").trim()
            if (p.startsWith("file://")) p = decodeURIComponent(p.slice(7))
            if (!p) return
            const dir = p.slice(0, p.lastIndexOf("/")) || "/"
            fm.open = true
            if (fm.tabs.length === 0) fm.newTab(dir); else fm.navigate(dir)
            fm.openArchive(p)
        }
        // Abre a pasta do arquivo com ele selecionado (Orbe Visualizador › Mostrar no Arquivos)
        function reveal(file: string): void {
            let p = (file || "").trim()
            if (p.startsWith("file://")) p = decodeURIComponent(p.slice(7))
            if (!p) return
            const dir = p.replace(/\/[^\/]*$/, "") || "/"
            fm.pendingSelect = p
            fm.open = true
            if (fm.tabs.length === 0) fm.newTab(dir)
            else if (fm.path === dir) fm.selectPending()
            else fm.navigate(dir)
        }
        // Escolher arquivos para outro app (orbe-escolher): spec em JSON
        // { out, multiple, start, globs: ["*.jpg", ...], title }. A resposta vai
        // para o arquivo "out": {"files": [...]} (vazio = cancelado).
        function pick(spec: string): void {
            let s
            try { s = JSON.parse(spec) } catch (e) { return }
            if (!s?.out) return
            if (fm.picking) fm.finishPick(null)
            fm.pickSaved = { wasOpen: fm.open, tabs: fm.tabs, cur: fm.cur }
            fm.pick = s
            const start = s.start || fm.home
            fm.tabs = [{ path: start, back: [], fwd: [] }]
            fm.cur = 0
            fm.open = true
            fm.load()
            pickFocus.restart()
        }
    }
    // ---------- Modo "escolher" (anexar arquivos em outro app) ----------
    property var pick: null                  // { out, multiple, start, globs, title }
    property var pickSaved: null             // abas de antes, para voltar depois
    readonly property bool picking: pick !== null
    readonly property var pickRe: {
        const g = (pick?.globs ?? []).filter(x => x && x !== "*")
        if (!g.length) return null
        const esc = x => x.toLowerCase().replace(/[.+^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*").replace(/\?/g, ".")
        return new RegExp("^(" + g.map(esc).join("|") + ")$", "i")
    }
    function pickAccepts(e) { return !picking || e.dir || !pickRe || pickRe.test(e.name) }
    readonly property var pickChosen: picking ? selectedList.filter(e => !e.dir && pickAccepts(e)) : []
    function confirmPick() {
        let f = pickChosen
        if (!f.length) {
            const s = selectedList
            if (s.length === 1 && s[0].dir) navigate(s[0].path)
            return
        }
        if (!pick.multiple) f = f.slice(0, 1)
        finishPick(f.map(e => e.path))
    }
    function finishPick(files) {
        if (!pick) return
        const out = pick.out, saved = pickSaved
        pick = null; pickSaved = null
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" > "$2.tmp" && mv "$2.tmp" "$2"', "sh",
                                 JSON.stringify({ files: files ?? [] }), out])
        if (saved) { tabs = saved.tabs; cur = Math.min(saved.cur, Math.max(0, saved.tabs.length - 1)) }
        if (!saved?.wasOpen) open = false
        else load()
    }
    // A janela abre por cima e com foco (o app que pediu continua atrás)
    Timer {
        id: pickFocus; interval: 250
        onTriggered: Quickshell.execDetached(["sh", "-c",
            'a=$(hyprctl clients -j | jq -r --arg t "$1" \'.[] | select(.title | startswith($t)) | .address\' | head -1); ' +
            '[ -n "$a" ] && hyprctl dispatch "hl.dsp.focus({ window = \\"address:$a\\" })"', "sh", I18n.t("Escolher arquivos")])
    }
    function selectPending() {
        const i = entries.findIndex(e => e.path === pendingSelect)
        if (i >= 0) { pendingSelect = ""; selectIndex(i) }
    }

    // ---------- Conversa com o files.py ----------
    property int reqId: 0
    property var callbacks: ({})
    property bool ready: false
    property var queue: []
    Process {
        id: daemon
        command: ["python3", fm.script, "serve"]
        environment: ({ QT_SCALE_FACTOR: null })   // apps abertos pelo Arquivos não herdam a escala do Orbe
        running: fm.open || fm.keepAlive
        stdinEnabled: true
        stdout: SplitParser { onRead: data => fm.onMessage(data) }
        onRunningChanged: if (!running) { fm.ready = false; fm.callbacks = {} }
    }
    property bool keepAlive: false
    Timer { id: keepTimer; interval: 60000; onTriggered: fm.keepAlive = false }
    onOpenChanged: if (!open) { keepAlive = true; keepTimer.restart() }   // reabrir rápido

    function request(cmd, args, cb, errCb) {
        const id = ++reqId
        callbacks[id] = { ok: cb, err: errCb }
        const msg = JSON.stringify({ id: id, cmd: cmd, args: args }) + "\n"
        if (ready) daemon.write(msg)
        else queue.push(msg)                              // antes do "ready": espera
    }
    function onMessage(line) {
        let m
        try { m = JSON.parse(line) } catch (e) { return }
        if (m.id !== undefined) {
            const cb = callbacks[m.id]
            delete callbacks[m.id]
            if (!cb) return
            if (m.error !== undefined) { if (cb.err) cb.err(m.error); else showToast(m.error) }
            else if (cb.ok) cb.ok(m.result)
            return
        }
        switch (m.event) {
        case "ready":
            ready = true
            for (const q of queue) daemon.write(q)
            queue = []
            request("places", {}, r => fm.places = r)
            fm.refreshTags()
            request("volumes", {}, r => fm.volumes = r)
            break
        case "changed": if (watched.includes(m.path)) refreshSoon.restart(); break
        case "thumb": patchEntry(m.path, { thumb: m.thumb }); break
        case "mounts": volumes = m.volumes; break
        case "progress": jobs = Object.assign({}, jobs, { [m.job]: m }); break
        case "jobdone": jobDone(m); break
        case "search": searchBatch(m); break
        }
    }

    // ---------- Preferências ----------
    property string viewMode: "icons"       // icons | list | columns | gallery
    property string sortKey: "name"         // name | size | mtime | type
    property bool sortAsc: true
    property bool showHidden: false
    property bool showPreview: true
    property int iconSize: 72
    property var favorites: []               // pastas fixadas pelo usuário
    property bool prefsLoaded: false
    FileView { id: prefsFile; path: Quickshell.statePath("files.json"); blockLoading: true; printErrors: false }
    Component.onCompleted: {
        try {
            const p = JSON.parse(prefsFile.text() || "{}")
            for (const k of ["viewMode", "sortKey", "sortAsc", "showHidden", "showPreview", "iconSize", "favorites"])
                if (p[k] !== undefined) fm[k] = p[k]
        } catch (e) {}
        prefsLoaded = true
    }
    function savePrefs() {
        if (!prefsLoaded) return
        prefsFile.setText(JSON.stringify({ viewMode, sortKey, sortAsc, showHidden, showPreview, iconSize, favorites }))
    }
    onViewModeChanged: { savePrefs(); if (open) watch() }
    onSortKeyChanged: savePrefs()
    onSortAscChanged: savePrefs()
    onShowHiddenChanged: { savePrefs(); if (open) reload() }
    onShowPreviewChanged: savePrefs()
    onIconSizeChanged: savePrefs()

    // ---------- Lugares ----------
    property var places: ({ home: "", places: [] })
    property var volumes: []
    // Etiquetas coloridas: quantos arquivos em cada cor (barra lateral)
    readonly property var tagNames: ["red", "orange", "yellow", "green", "blue", "purple", "gray"]
    property var tagCounts: ({})
    function refreshTags() { request("tag_counts", {}, r => fm.tagCounts = r) }
    // Marca/desmarca os selecionados (se todos já têm a cor, tira)
    function toggleTag(entries, tag) {
        const all = entries.length && entries.every(e => (e.tags ?? []).includes(tag))
        request("tag", { paths: entries.map(e => e.path), tag: tag, on: !all }, () => { fm.reload(); fm.refreshTags() })
    }
    function toggleFavorite(p) {
        favorites = favorites.includes(p) ? favorites.filter(x => x !== p) : favorites.concat([p])
        savePrefs()
    }

    // ---------- Abas e histórico ----------
    property var tabs: []                    // { path, back: [], fwd: [] }
    property int cur: 0
    readonly property string path: tabs[cur]?.path ?? ""
    function newTab(p) {
        tabs = tabs.concat([{ path: p || home, back: [], fwd: [] }])
        cur = tabs.length - 1
        load()
    }
    function closeTab(i) {
        if (tabs.length <= 1) { fm.open = false; return }
        const t = tabs.slice(); t.splice(i, 1); tabs = t
        cur = Math.min(cur, tabs.length - 1)
        load()
    }
    function setTab(i) { cur = i; load() }
    function patchTab(obj) { const t = tabs.slice(); t[cur] = Object.assign({}, t[cur], obj); tabs = t }
    function navigate(p) {
        if (!p) return
        if (p === path) { load(); return }
        patchTab({ back: tabs[cur].back.concat([path]), fwd: [], path: p })
        load()
    }
    function goBack() { const t = tabs[cur]; if (!t?.back.length) return; patchTab({ fwd: [t.path].concat(t.fwd), back: t.back.slice(0, -1), path: t.back[t.back.length - 1] }); load() }
    function goFwd() { const t = tabs[cur]; if (!t?.fwd.length) return; patchTab({ back: t.back.concat([t.path]), fwd: t.fwd.slice(1), path: t.fwd[0] }); load() }
    function goUp() { if (listing.parent) navigate(listing.parent) }

    // ---------- Listagem ----------
    property var listing: ({ path: "", entries: [], parent: null, writable: false, trash: false, name: "" })
    property var watched: []
    property bool loading: false
    Timer { id: refreshSoon; interval: 300; onTriggered: fm.reload() }
    function load() {
        clearSearch()
        selected = ({}); anchor = -1
        reload(true)
    }
    function reload(fresh) {
        if (!path) return
        loading = fresh === true
        const want = path
        request("list", { path: want, hidden: showHidden }, r => {
            if (want !== fm.path) return
            fm.listing = r
            fm.loading = false
            // Mantém só a seleção que ainda existe
            const keep = {}
            for (const e of r.entries) if (fm.selected[e.path]) keep[e.path] = true
            fm.selected = keep
            fm.watch()
        }, err => {
            fm.loading = false
            fm.showToast(err)
            if (fresh === true && fm.tabs[fm.cur].back.length) fm.goBack()
        })
    }
    function watch() {
        const w = [path].concat(viewMode === "columns" ? columnPaths : [])
        watched = w
        request("watch", { paths: w.filter(p => p.startsWith("/")) })
    }
    function patchEntry(p, obj) {
        const i = listing.entries.findIndex(e => e.path === p)
        if (i < 0) return
        const es = listing.entries.slice(); es[i] = Object.assign({}, es[i], obj)
        listing = Object.assign({}, listing, { entries: es })
    }

    // Ordenação: pastas primeiro
    function sortList(list) {
        const k = sortKey, dir = sortAsc ? 1 : -1
        return list.slice().sort((a, b) => {
            if (a.dir !== b.dir) return a.dir ? -1 : 1
            let c = 0
            if (k === "size") c = a.size - b.size
            else if (k === "mtime") c = a.mtime - b.mtime
            else if (k === "type") c = (a.desc || "").localeCompare(b.desc || "")
            if (c === 0) c = a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: "base" })
            return c * dir
        })
    }
    readonly property var entries: sortList((searching ? searchResults : listing.entries).filter(e => pickAccepts(e)))

    // ---------- Busca (na pasta atual e subpastas) ----------
    property string query: ""
    readonly property bool searching: query.trim().length > 0
    property var searchResults: []
    property int searchGen: 0
    property bool searchDone: true
    onQueryChanged: searchTimer.restart()
    Timer {
        id: searchTimer; interval: 250
        onTriggered: {
            fm.searchResults = []
            if (!fm.searching) return
            fm.searchDone = false
            fm.request("search", { path: fm.listing.path, query: fm.query.trim(), hidden: fm.showHidden }, g => fm.searchGen = g)
        }
    }
    function searchBatch(m) {
        if (m.gen !== searchGen) return
        if (m.done) searchDone = true
        if (!m.paths.length) return
        request("stat_many", { paths: m.paths }, r => { if (m.gen === fm.searchGen) fm.searchResults = fm.searchResults.concat(r) })
    }
    function clearSearch() { if (query) query = "" }

    // ---------- Seleção ----------
    property var selected: ({})
    property int anchor: -1
    readonly property var selectedList: entries.filter(e => selected[e.path])
    readonly property var focusEntry: anchor >= 0 && anchor < entries.length && selected[entries[anchor].path] ? entries[anchor]
                                     : (selectedList.length ? selectedList[selectedList.length - 1] : null)
    function isSel(e) { return selected[e.path] === true }
    // Clique: sozinho troca a seleção; Ctrl alterna; Shift estende
    function clickItem(e, mods) {
        const i = entries.indexOf(e)
        if ((mods & Qt.ShiftModifier) && anchor >= 0) {
            const s = (mods & Qt.ControlModifier) ? Object.assign({}, selected) : {}
            for (let k = Math.min(anchor, i); k <= Math.max(anchor, i); k++) s[entries[k].path] = true
            selected = s
        } else if (mods & Qt.ControlModifier) {
            const s = Object.assign({}, selected)
            if (s[e.path]) delete s[e.path]; else s[e.path] = true
            selected = s; anchor = i
        } else {
            selected = ({ [e.path]: true }); anchor = i
        }
    }
    // Clique direito num item fora da seleção: seleciona só ele
    function contextSelect(e) { if (!isSel(e)) clickItem(e, 0) }
    function selectAll() { const s = {}; for (const e of entries) s[e.path] = true; selected = s }
    function selectIndex(i) { if (i < 0 || i >= entries.length) return; selected = ({ [entries[i].path]: true }); anchor = i; ensureVisible(i) }
    signal ensureVisible(int index)
    function clearSel() { selected = ({}); anchor = -1 }

    // ---------- Abrir ----------
    // ---------- Compactados (.zip, .rar, .7z, .tar.gz…): ver por dentro, extrair ----------
    readonly property var archiveRe: /\.(zip|tar|tar\.gz|tgz|tar\.xz|txz|tar\.bz2|tbz2|tar\.zst|7z|rar)$/i
    property string archivePath: ""          // compactado aberto na visualização (ArchiveView)
    property bool archiveAskPassword: false
    property string lastArchive: ""
    function openArchive(path, askPassword) { archivePath = path; archiveAskPassword = !!askPassword }
    function closeArchive() { archivePath = ""; archiveAskPassword = false; focusMain() }
    function extract(path, args) { lastArchive = path; request("extract", Object.assign({ path: path }, args ?? {})) }
    // "Extrair para…": escolhe a pasta (zenity) e extrai lá
    property var extractToArgs: null
    Process {
        id: folderPicker
        command: ["zenity", "--file-selection", "--directory", "--title=" + I18n.t("Extrair para…")]
        stdout: StdioCollector { onStreamFinished: { const d = text.trim(); if (d && fm.extractToArgs) fm.extract(fm.extractToArgs.path, Object.assign({}, fm.extractToArgs.args, { dest: d })); fm.extractToArgs = null } }
    }
    function extractTo(path, args) { if (folderPicker.running) return; extractToArgs = { path: path, args: args ?? {} }; folderPicker.running = true }

    function openItem(e) {
        if (!e) return
        // Escolhendo: duplo clique num arquivo já escolhe (ele, ou a seleção se ele faz parte)
        if (picking && !e.dir) { if (isSel(e) && pick.multiple) confirmPick(); else finishPick([e.path]); return }
        if (e.dir) { navigate(e.path); return }
        if (listing.trash) { showToast(I18n.t("Restaure o arquivo para abrir")); return }
        if (archiveRe.test(e.path)) { openArchive(e.path); return }
        // Imagens: Orbe Visualizador (passa pelas outras imagens da pasta, na mesma ordem)
        if (/\.(jpe?g|jfif|png|webp|gif|bmp|svg|tiff?|heic|heif|avif|jxl|ico|tga|psd|xcf|qoi)$/i.test(e.path)) {
            Quickshell.execDetached(["qs", "ipc", "call", "viewer", "open", e.path])
            return
        }
        request("open", { paths: [e.path] })
    }
    function openSelected() {
        if (picking) { confirmPick(); return }
        const s = selectedList
        if (s.length === 1) openItem(s[0])
        else if (s.length) request("open", { paths: s.filter(e => !e.dir).map(e => e.path) })
    }
    function openTerminal(p) { ShellState.launch(["kitty", "--directory", p || path]) }

    // ---------- Operações ----------
    property var clip: ({ paths: [], cut: false })
    function copySel(cut) {
        const s = selectedList
        const p = s.map(e => e.path)
        if (!p.length || listing.trash) return
        clip = { paths: p, cut: cut }
        request("clip_set", { paths: p, cut: cut })
        showToast((cut ? I18n.t("Recortado: ") : I18n.t("Copiado: ")) + (p.length === 1 ? s[0].name : p.length + I18n.t(" itens")))
    }
    function paste(dest) {
        if (listing.trash) return
        // Usa a área de transferência do sistema (funciona com o Nautilus e navegadores)
        request("clip_get", {}, r => {
            const c = r.paths.length ? r : fm.clip
            if (!c.paths.length) { fm.showToast(I18n.t("Nada para colar")); return }
            fm.request(c.cut ? "move" : "copy", { sources: c.paths, dest: dest || fm.path })
            if (c.cut) fm.clip = { paths: [], cut: false }
        })
    }
    function trashSel() {
        const s = selectedList
        if (!s.length) return
        if (listing.trash) { askDelete(s); return }
        request("trash", { paths: s.map(e => e.path) }, done => {
            fm.pushUndo({ type: "trash", paths: done, label: done.length === 1 ? s[0].name : done.length + I18n.t(" itens") })
            fm.showToast((done.length === 1 ? "“" + s[0].name + "”" : done.length + I18n.t(" itens")) + I18n.t(" na lixeira"), true)
        }, err => {
            // Sem lixeira (ex.: alguns pendrives): oferece apagar de vez
            if (/not supported|não suportad/i.test(err)) fm.askDelete(s)
            else fm.showToast(err)
        })
    }
    function restoreSel() {
        const s = selectedList
        if (!s.length) return
        request("restore", { uris: s.map(e => e.uri) }, r => fm.showToast(r.length + (r.length === 1 ? I18n.t(" item restaurado") : I18n.t(" itens restaurados"))))
    }
    function newFolder() {
        if (listing.trash) return
        request("mkdir", { dir: path, name: I18n.t("Nova pasta") }, p => {
            fm.pushUndo({ type: "create", path: p, label: I18n.t("Nova pasta") })
            fm.pendingRename = p
            fm.reload()
        })
    }
    property string pendingRename: ""
    property string pendingSelect: ""
    onEntriesChanged: {
        if (pendingRename) {
            const e = entries.find(x => x.path === pendingRename)
            if (e) { pendingRename = ""; selectIndex(entries.indexOf(e)); askRename(e) }
        }
        if (pendingSelect) {
            const i = entries.findIndex(x => x.path === pendingSelect)
            if (i >= 0) { pendingSelect = ""; selectIndex(i) }
        }
    }
    function doRename(e, name) {
        if (!name || name === e.name) return
        request("rename", { path: e.path, name: name }, np => {
            fm.pushUndo({ type: "rename", from: np, name: e.name, label: I18n.t("Renomear") })
            fm.pendingSelect = np
        })
    }

    // Trabalhos em segundo plano (copiar, mover, compactar...)
    property var jobs: ({})
    function jobDone(m) {
        const j = Object.assign({}, jobs); delete j[m.job]; jobs = j
        // Compactado com senha: abre o conteúdo pedindo a senha
        if (m.error === "PASSWORD") { openArchive(lastArchive, true); return }
        if (m.error) { showToast(m.label + ": " + m.error); return }
        if (m.result?.pairs?.length) {
            pushUndo({ type: m.result.move ? "move" : "copy", pairs: m.result.pairs, label: m.label })
            showToast((m.result.move ? I18n.t("Movido: ") : I18n.t("Copiado: ")) + (m.result.pairs.length === 1 ? m.result.pairs[0][1].split("/").pop() : m.result.pairs.length + I18n.t(" itens")), true)
            pendingSelect = m.result.pairs[0][1]
        }
        if (m.result?.path) pendingSelect = m.result.path
        reload()
    }

    // ---------- Desfazer ----------
    property var undoStack: []
    function pushUndo(u) { undoStack = undoStack.concat([u]).slice(-50) }
    function undo() {
        if (!undoStack.length) { showToast(I18n.t("Nada para desfazer")); return }
        const u = undoStack[undoStack.length - 1]
        undoStack = undoStack.slice(0, -1)
        switch (u.type) {
        case "rename": request("rename", { path: u.from, name: u.name }); break
        case "create": request("trash", { paths: [u.path] }); break
        case "copy": request("trash", { paths: u.pairs.map(p => p[1]) }); break
        case "move":
            // Volta cada item para a pasta de origem (com o nome original)
            for (const p of u.pairs) request("move", { sources: [p[1]], dest: p[0].substring(0, p[0].lastIndexOf("/")) || "/" })
            break
        case "trash":
            request("list", { path: "trash:///" }, r => {
                const uris = r.entries.filter(e => u.paths.includes(e.origPath)).map(e => e.uri)
                fm.request("restore", { uris: uris })
            })
            break
        }
        toast = I18n.t("Desfeito: ") + u.label; toastTimer.restart()
    }

    // ---------- Pendrives e discos ----------
    function openVolume(v) {
        if (v.mounted && v.path) { navigate(v.path); return }
        showToast(I18n.t("Montando ") + v.name + "...")
        request("mount", { id: v.id }, p => { if (p) fm.navigate(p) })
    }
    function ejectVolume(v) {
        if (v.path && path.startsWith(v.path)) navigate(home)
        request("eject", { id: v.id }, () => fm.showToast(v.name + I18n.t(" pode ser removido")))
    }

    // ---------- Diálogos (abertos por cima do conteúdo) ----------
    property string dialog: ""               // rename | compress | openwith | info | delete
    property var dialogData: null
    function askRename(e) { dialogData = e; dialog = "rename" }
    function askCompress() { if (selectedList.length) { dialogData = selectedList.map(e => e.path); dialog = "compress" } }
    function askOpenWith(e) { request("openwith", { path: e.path }, r => { fm.dialogData = Object.assign({ entry: e }, r); fm.dialog = "openwith" }) }
    function askInfo() {
        const s = selectedList.length ? selectedList.map(e => e.path) : [path]
        request("info", { paths: s }, r => { fm.dialogData = r; fm.dialog = "info" })
    }
    function askDelete(list) { dialogData = list; dialog = "delete" }
    signal focusMain()
    function closeDialog() { dialog = ""; dialogData = null; focusMain() }

    // Aviso (com "Desfazer" quando dá)
    property string toast: ""
    property bool toastUndo: false
    // undoable: mostra o "Desfazer" (lixeira, cópia, movimento)
    function showToast(t, undoable) { toast = t; toastUndo = undoable === true && undoStack.length > 0; toastTimer.restart() }
    Timer { id: toastTimer; interval: 4000; onTriggered: { fm.toast = ""; fm.toastUndo = false } }

    // Olhar rápido (barra de espaço)
    property bool quickLook: false

    // Colunas: da pasta da barra lateral que contém a atual (como no Finder)
    // até a atual. Começar sempre na pasta pessoal repetia a barra lateral
    // (Desktop, Documents...) na primeira coluna.
    readonly property var sidebarRoots: [home].concat(places.places.map(p => p.path), favorites,
                                                      volumes.filter(v => v.path).map(v => v.path))
    readonly property var columnPaths: {
        if (!path.startsWith("/")) return [path]
        let root = "/"
        for (const r of sidebarRoots)
            if ((path === r || path.startsWith(r + "/")) && r.length > root.length) root = r
        // Na própria pasta de um lugar, mostra só ela (sem coluna "pai")
        const out = [root]
        let acc = root === "/" ? "" : root
        for (const part of path.slice(root.length).split("/").filter(x => x)) { acc += "/" + part; out.push(acc) }
        return out
    }

    // Formatação
    function human(n) {
        if (n < 1024) return n + " B"
        const u = ["KB", "MB", "GB", "TB"]; let i = -1
        do { n /= 1024; i++ } while (n >= 1024 && i < u.length - 1)
        return n.toFixed(n < 10 ? 1 : 0).replace(".", ",") + " " + u[i]
    }
    function when(t) {
        if (!t) return ""
        const d = new Date(t * 1000), now = new Date()
        const loc = I18n.locale
        if (d.toDateString() === now.toDateString()) return I18n.t("Hoje, ") + d.toLocaleTimeString(loc, "HH:mm")
        const y = new Date(now); y.setDate(now.getDate() - 1)
        if (d.toDateString() === y.toDateString()) return I18n.t("Ontem, ") + d.toLocaleTimeString(loc, "HH:mm")
        return d.toLocaleDateString(loc, d.getFullYear() === now.getFullYear() ? I18n.t("d 'de' MMM") : I18n.t("d 'de' MMM 'de' yyyy"))
    }
    function tagLabel(t) {
        return I18n.t(({ red: "Vermelho", orange: "Laranja", yellow: "Amarelo", green: "Verde",
                         blue: "Azul", purple: "Roxo", gray: "Cinza" })[t] ?? t)
    }
    function kind(e) { return e.dir ? I18n.t("Pasta") : (e.desc || I18n.t("Arquivo")) }
    readonly property var crumbs: {
        if (listing.trash || path.startsWith("trash:")) return [{ name: I18n.t("Lixeira"), path: "trash:///" }]
        // Etiqueta: "Etiquetas › Vermelho"
        if (path.startsWith("tag:")) return [{ name: I18n.t("Etiquetas"), path: path }, { name: tagLabel(path.slice(4)), path: path }]
        const out = []
        const base = path === home || path.startsWith(home + "/") ? home : "/"
        out.push({ name: base === home ? I18n.t("Início") : I18n.t("Computador"), path: base })
        let acc = base === "/" ? "" : base
        for (const part of path.slice(base.length).split("/").filter(x => x)) { acc += "/" + part; out.push({ name: part, path: acc }) }
        return out
    }

    // ---------- Janela ----------
    FloatingWindow {
        id: win
        visible: fm.open
        onVisibleChanged: if (!visible) { if (fm.picking) fm.finishPick(null); fm.open = false }
        title: fm.picking ? I18n.t("Escolher arquivos") + (fm.pick.title ? " — " + fm.pick.title : "") : I18n.t("Orbe Arquivos")
        implicitWidth: 1180
        implicitHeight: 740
        color: ShellState.bg

        FilesWindow { anchors.fill: parent; fm: fm.fmRef }
    }
}
