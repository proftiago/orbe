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
    readonly property string font: Finder.font
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string script: Paths.lib + "/files.py"
    readonly property string home: Quickshell.env("HOME")

    IpcHandler {
        target: "files"
        // Aceita caminho, file:// ou vazio (pasta pessoal)
        function open(target: string): void {
            let p = (target || "").trim()
            if (p.startsWith("file://")) p = decodeURIComponent(p.slice(7))
            if (!p) p = fm.newWindowPath || fm.home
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
            fm.splitTab = -1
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
            request("root_name", {}, r => fm.rootName = r, () => {})
            break
        case "changed": if (watched.includes(m.path)) refreshSoon.restart(); break
        case "thumb": patchEntry(m.path, { thumb: m.thumb }); break
        case "mounts": volumes = m.volumes; break
        case "progress": jobs = Object.assign({}, jobs, { [m.job]: m }); break
        case "jobdone": jobDone(m); break
        case "search": searchBatch(m); break
        case "aiq":
            if (m.token !== aiqToken) break
            aiThinking = false
            if (m.error) { showToast(m.error); break }
            searchTerms = m.terms ?? []
            if (m.kind) searchKind = m.kind
            if (m.days !== null && m.days !== undefined) searchDays = m.days
            searchContent = true
            searchTimer.restart()
            break
        case "ai":
            if (m.token === aiToken && dialog === "ai")
                dialogData = Object.assign({}, dialogData, { loading: false, text: m.text ?? "", error: m.error ?? "" })
            break
        case "dirsize": dirSizes = Object.assign({}, dirSizes, { [m.path]: m.size }); break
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
    // Estilo Finder (2026-11-26)
    property string groupBy: "none"          // none | kind | mtime | atime | ctime | size | tags | name
    property bool showSidebar: true
    property bool showPathBar: false
    property bool showStatusBar: true
    property bool showTabBar: false          // sempre mostrar a barra de abas (Ctrl+Shift+T)
    property int textSize: 12                // Opções de Visualização › Tamanho do texto
    property bool labelRight: false          // nome à direita do ícone
    property bool showItemInfo: false        // "3 itens", "1920 × 1080" embaixo do nome
    property bool showIconPreview: true      // miniatura no lugar do ícone
    property int gridSpacing: 0              // espaço extra na grade
    property var listCols: ["mtime", "size", "type"]   // colunas visíveis na Lista
    property bool calcAllSizes: false        // Lista: tamanho das pastas
    property var folderViews: ({})           // visualização lembrada por pasta (como o Finder)
    property bool showExtensions: true
    property bool warnExtension: true
    property bool warnEmptyTrash: true
    property bool purgeTrash: false          // apagar da lixeira depois de 30 dias
    property bool foldersFirst: true
    property string searchScope: "computer"  // computer | folder
    property bool enterRenames: true         // Enter renomeia (como no Mac); Ctrl+↓ abre
    property string newWindowPath: ""        // vazio = pasta pessoal
    property var smartFolders: []            // buscas salvas { name, query, kind, scope, path }
    property var recentServers: []
    property var sidebarHide: ({})           // itens escondidos da barra lateral (Ajustes)
    property var collapsed: ({})             // seções recolhidas da barra lateral
    property int sidebarWidth: 220
    property var folderLooks: ({})           // cor e símbolo das pastas { caminho: { color, symbol } }
    property var colWidths: ({})             // Lista: largura das colunas (arrastar o cabeçalho)
    property var customTags: []              // etiquetas criadas: [{ id: "c:Nome", name, color }]
    property var tagRenames: ({})            // nomes novos para as 7 cores ({ red: "Urgente" })
    property bool prefsLoaded: false
    FileView { id: prefsFile; path: Quickshell.statePath("files.json"); blockLoading: true; printErrors: false }
    Component.onCompleted: {
        Finder.folderLooks = Qt.binding(() => fm.folderLooks)
        try {
            const p = JSON.parse(prefsFile.text() || "{}")
            for (const k of prefKeys)
                if (p[k] !== undefined) fm[k] = p[k]
            defaultView = p.defaultView ?? { viewMode, sortKey, sortAsc, groupBy, iconSize }
        } catch (e) {}
        prefsLoaded = true
        customTagsChanged()
        if (purgeTrash) Qt.callLater(() => fm.request("trash_purge", { days: 30 }, () => {}, () => {}))
    }
    readonly property var prefKeys: ["viewMode", "sortKey", "sortAsc", "showHidden", "showPreview", "iconSize", "favorites",
        "groupBy", "showSidebar", "showPathBar", "showStatusBar", "showTabBar", "textSize", "labelRight", "showItemInfo",
        "showIconPreview", "gridSpacing", "listCols", "calcAllSizes", "folderViews", "showExtensions", "warnExtension",
        "warnEmptyTrash", "purgeTrash", "foldersFirst", "searchScope", "enterRenames", "newWindowPath", "smartFolders",
        "recentServers", "sidebarHide", "collapsed", "sidebarWidth", "folderLooks", "colWidths", "customTags", "tagRenames"]
    function savePrefs() {
        if (!prefsLoaded) return
        const o = { defaultView: defaultView }
        for (const k of prefKeys) o[k] = fm[k]
        prefsFile.setText(JSON.stringify(o))
    }
    Timer { id: saveSoon; interval: 400; onTriggered: fm.savePrefs() }
    // Visualização por pasta: cada pasta lembra Ícones/Lista/..., ordem e grupos
    property var defaultView: ({ viewMode: "icons", sortKey: "name", sortAsc: true, groupBy: "none", iconSize: 72 })
    property bool applyingView: false
    function applyFolderView() {
        const v = folderViews[path] ?? defaultView
        applyingView = true
        // Em Colunas, navegar não troca a visualização (como no Finder): antes,
        // clicar numa pasta carregava a visualização dela (Ícones/Lista) e saía das colunas
        const keep = viewMode === "columns" ? ["viewMode", "groupBy", "iconSize"] : []
        for (const k of ["viewMode", "sortKey", "sortAsc", "groupBy", "iconSize"]) if (v[k] !== undefined && !keep.includes(k)) fm[k] = v[k]
        applyingView = false
    }
    function rememberView() {
        if (applyingView || !path || picking) return
        const f = Object.assign({}, folderViews)
        f[path] = { viewMode, sortKey, sortAsc, groupBy, iconSize }
        folderViews = f
    }
    function useAsDefaults() {
        defaultView = { viewMode, sortKey, sortAsc, groupBy, iconSize }
        folderViews = ({})
        saveSoon.restart()
        showToast(I18n.t("Estas opções agora valem para todas as pastas"))
    }
    onViewModeChanged: { rememberView(); saveSoon.restart(); if (open) watch() }
    onSortKeyChanged: { rememberView(); saveSoon.restart() }
    onSortAscChanged: { rememberView(); saveSoon.restart() }
    onGroupByChanged: { rememberView(); saveSoon.restart() }
    onShowHiddenChanged: { saveSoon.restart(); if (open) reload() }
    onShowPreviewChanged: saveSoon.restart()
    onIconSizeChanged: { rememberView(); saveSoon.restart() }
    onShowSidebarChanged: saveSoon.restart()
    onShowPathBarChanged: saveSoon.restart()
    onShowStatusBarChanged: saveSoon.restart()
    onShowTabBarChanged: saveSoon.restart()
    onTextSizeChanged: saveSoon.restart()
    onLabelRightChanged: saveSoon.restart()
    onShowItemInfoChanged: { saveSoon.restart(); if (open && showItemInfo) reload() }
    onShowIconPreviewChanged: saveSoon.restart()
    onGridSpacingChanged: saveSoon.restart()
    onListColsChanged: saveSoon.restart()
    onCalcAllSizesChanged: { saveSoon.restart(); if (calcAllSizes) requestDirSizes() }
    onShowExtensionsChanged: saveSoon.restart()
    onFoldersFirstChanged: saveSoon.restart()
    onSidebarWidthChanged: saveSoon.restart()
    onFolderLooksChanged: { Finder.folderLooks = folderLooks; saveSoon.restart() }
    onColWidthsChanged: saveSoon.restart()
    onCustomTagsChanged: { const m = {}; for (const t of customTags) m[t.id] = t.color; Finder.customTagColors = m; saveSoon.restart() }
    onTagRenamesChanged: saveSoon.restart()
    // ---- Etiquetas personalizadas (Ajustes › Etiquetas, ou clique direito numa etiqueta) ----
    readonly property var tagColorChoices: ["#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#64d2ff", "#0a84ff", "#5e5ce6", "#bf5af2", "#ff375f", "#a2845e", "#8e8e93"]
    function createTag(name, color, applyTo) {
        name = (name || "").trim().replace(/,/g, " ")
        if (!name) return ""
        const id = "c:" + name
        if (!customTags.some(t => t.id === id)) customTags = customTags.concat([{ id: id, name: name, color: color || tagColorChoices[customTags.length % tagColorChoices.length] }])
        if (applyTo?.length) request("tag", { paths: applyTo.map(e => e.path), tag: id, on: true }, () => { fm.reload(); fm.refreshTags() })
        return id
    }
    function renameTag(id, name) {
        name = (name || "").trim()
        if (id.startsWith("c:")) customTags = customTags.map(t => t.id === id ? Object.assign({}, t, { name: name || t.name }) : t)
        else { const r = Object.assign({}, tagRenames); if (name) r[id] = name; else delete r[id]; tagRenames = r }
    }
    function setTagColor(id, color) { customTags = customTags.map(t => t.id === id ? Object.assign({}, t, { color: color }) : t) }
    function deleteTag(id) {
        if (!id.startsWith("c:")) return
        request("tag_delete", { tag: id }, () => { fm.refreshTags(); fm.reload() })
        customTags = customTags.filter(t => t.id !== id)
        if (path === "tag:" + id) navigate(home)
    }
    function setFolderLook(paths, look) {
        const f = Object.assign({}, folderLooks)
        for (const p of paths) {
            const v = Object.assign({}, f[p] ?? {}, look)
            if (!v.color) delete v.color
            if (!v.symbol) delete v.symbol
            if (Object.keys(v).length) f[p] = v; else delete f[p]
        }
        folderLooks = f
    }
    // Nome do disco do sistema (como o "Macintosh HD")
    property string rootName: I18n.t("Computador")
    // IA: Resumir / Perguntar sobre o arquivo
    property int aiToken: 0
    function askAI(list, question) {
        const paths = (list ?? selectedList).filter(e => e.path.startsWith("/")).map(e => e.path)
        if (!paths.length) return
        dialogData = { paths: paths, question: question ?? "", text: "", loading: question !== "" }
        dialog = "ai"
        if (question !== "") runAI(question)
    }
    function runAI(question) {
        dialogData = Object.assign({}, dialogData, { question: question ?? "", text: "", error: "", loading: true })
        request("ai", { paths: dialogData.paths, question: question || null }, t => fm.aiToken = t)
    }
    function setPref(k, v) { fm[k] = v; saveSoon.restart() }

    // ---------- Lugares ----------
    property var places: ({ home: "", places: [] })
    property var volumes: []
    // Etiquetas coloridas: quantos arquivos em cada cor (barra lateral)
    readonly property var tagNames: ["red", "orange", "yellow", "green", "blue", "purple", "gray"].concat(customTags.map(t => t.id))
    property var tagCounts: ({})
    function refreshTags() { request("tag_counts", {}, r => fm.tagCounts = r) }
    // Marca/desmarca os selecionados (se todos já têm a cor, tira)
    function toggleTag(entries, tag) {
        const all = entries.length && entries.every(e => (e.tags ?? []).includes(tag))
        request("tag", { paths: entries.map(e => e.path), tag: tag, on: !all }, () => { fm.reload(); fm.refreshTags() })
    }
    function toggleFavorite(p) {
        favorites = favorites.includes(p) ? favorites.filter(x => x !== p) : favorites.concat([p])
        saveSoon.restart()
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
        // Fechar a aba ativa de uma tela dividida: o outro lado assume a janela inteira
        if (split && i === cur) { const o = splitTab; splitTab = -1; cur = o }
        else if (i === splitTab) splitTab = -1
        const t = tabs.slice(); t.splice(i, 1); tabs = t
        if (splitTab > i) splitTab--
        if (cur > i) cur--
        cur = Math.min(cur, tabs.length - 1)
        load()
    }
    function setTab(i) { if (split && i === splitTab) { focusSplit(); return } cur = i; load() }

    // ---------- Tela dividida (Ctrl+\\): duas abas lado a lado ----------
    // O lado ativo tem todas as visualizações; o outro mostra uma lista simples da outra aba.
    // Clicar no outro lado troca qual está ativo (cada um continua no seu lugar).
    property int splitTab: -1                // aba do outro lado (-1 = sem divisão)
    property bool splitActiveLeft: true      // o lado ativo está à esquerda?
    property int splitTick: 0                // muda quando algo terminou (o outro lado recarrega)
    readonly property bool split: splitTab >= 0 && splitTab < tabs.length && splitTab !== cur && !picking
    readonly property string splitPath: split ? tabs[splitTab].path : ""
    function toggleSplit() {
        if (split) { splitTab = -1; return }
        // Usa outra aba já aberta, se houver; senão abre a mesma pasta do outro lado
        if (tabs.length > 1) splitTab = cur === tabs.length - 1 ? cur - 1 : tabs.length - 1
        else { tabs = tabs.concat([{ path: path, back: [], fwd: [] }]); splitTab = tabs.length - 1 }
        splitActiveLeft = true
    }
    function openInSplit(p) {
        if (!split) { tabs = tabs.concat([{ path: p, back: [], fwd: [] }]); splitTab = tabs.length - 1; splitActiveLeft = true }
        else navigateSplit(p)
    }
    function focusSplit(selectPath) {
        if (!split) return
        const old = cur
        splitActiveLeft = !splitActiveLeft
        cur = splitTab
        splitTab = old
        load()
        if (selectPath) pendingSelect = selectPath
    }
    function navigateSplit(p) {
        if (!split || !p || p === splitPath) return
        const t = tabs.slice(), o = t[splitTab]
        t[splitTab] = Object.assign({}, o, { path: p, back: o.back.concat([o.path]), fwd: [] })
        tabs = t
    }
    function splitBack() {
        if (!split) return
        const t = tabs.slice(), o = t[splitTab]
        if (!o.back.length) return
        t[splitTab] = Object.assign({}, o, { path: o.back[o.back.length - 1], back: o.back.slice(0, -1), fwd: [o.path].concat(o.fwd) })
        tabs = t
    }
    // F5 copia / F6 move a seleção para a pasta do outro lado
    function sendToSplit(move) {
        if (!split || !splitPath.startsWith("/")) return
        const s = selectedList.map(e => e.path)
        if (s.length) transfer(move, s, splitPath)
    }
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
        searchKind = ""; searchDays = -1
        selected = ({}); anchor = -1
        expanded = ({}); childLists = ({}); dirSizes = ({})
        renaming = ""
        applyFolderView()
        reload(true)
    }
    function reload(fresh) {
        if (!path) return
        loading = fresh === true
        const want = path
        request("list", { path: want, hidden: showHidden, counts: showItemInfo }, r => {
            if (want !== fm.path) return
            fm.listing = r
            fm.loading = false
            if (fm.calcAllSizes && fm.viewMode === "list") fm.requestDirSizes()
            for (const d of Object.keys(fm.expanded)) fm.fetchChildren(d)
            // Mantém só a seleção que ainda existe
            const keep = {}
            for (const e of r.entries) if (fm.selected[e.path]) keep[e.path] = true
            fm.selected = keep
            fm.watch()
        }, err => {
            fm.loading = false
            // Pasta de rede ainda não montada (smb://, sftp://…): monta e tenta de novo
            if (/not mounted|não montad|não está montad/i.test(err) && !want.startsWith("/")) {
                fm.showToast(I18n.t("Conectando…"))
                fm.request("connect", { uri: want }, () => fm.reload(true), e2 => fm.showToast(e2 === "PASSWORD" ? I18n.t("Este servidor pede usuário e senha: use Conectar ao servidor (Ctrl+K)") : e2))
                return
            }
            fm.showToast(err)
            if (fresh === true && fm.tabs[fm.cur].back.length) fm.goBack()
        })
    }
    function watch() {
        const w = [path].concat(viewMode === "columns" ? columnPaths : [], Object.keys(expanded))
        watched = w
        request("watch", { paths: w.filter(p => p.startsWith("/")) })
    }
    function patchEntry(p, obj) {
        const i = listing.entries.findIndex(e => e.path === p)
        if (i < 0) {
            // Pode estar numa pasta aberta na Lista (triângulo)
            for (const d of Object.keys(childLists)) {
                const j = childLists[d].findIndex(e => e.path === p)
                if (j >= 0) { const c = Object.assign({}, childLists); const l = c[d].slice(); l[j] = Object.assign({}, l[j], obj); c[d] = l; childLists = c; return }
            }
            return
        }
        const es = listing.entries.slice(); es[i] = Object.assign({}, es[i], obj)
        listing = Object.assign({}, listing, { entries: es })
    }

    // Ordenação (pastas primeiro, se "Manter pastas no topo")
    function sizeOf(e) { return e.dir ? (dirSizes[e.path] ?? -1) : e.size }
    function sortList(list) {
        const k = sortKey, dir = sortAsc ? 1 : -1
        return list.slice().sort((a, b) => {
            if (foldersFirst && a.dir !== b.dir) return a.dir ? -1 : 1
            let c = 0
            if (k === "size") c = sizeOf(a) - sizeOf(b)
            else if (k === "mtime") c = a.mtime - b.mtime
            else if (k === "ctime") c = (a.ctime ?? 0) - (b.ctime ?? 0)
            else if (k === "atime") c = (a.atime ?? 0) - (b.atime ?? 0)
            else if (k === "type") c = kind(a).localeCompare(kind(b))
            else if (k === "tags") c = ((a.tags ?? [])[0] ?? "~").localeCompare((b.tags ?? [])[0] ?? "~")
            if (c === 0) c = a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: "base" })
            return c * dir
        })
    }
    // Agrupar (como o "Usar Grupos" do Finder): nome do grupo e ordem dele
    function dayGroup(t) {
        if (!t) return [9, I18n.t("Mais antigos")]
        const d = new Date(t * 1000), now = new Date()
        const days = Math.floor((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000)
        if (days <= 0) return [0, I18n.t("Hoje")]
        if (days === 1) return [1, I18n.t("Ontem")]
        if (days < 7) return [2, I18n.t("Últimos 7 dias")]
        if (days < 30) return [3, I18n.t("Últimos 30 dias")]
        if (d.getFullYear() === now.getFullYear()) return [4, I18n.t("Este ano")]
        return [5 + (now.getFullYear() - d.getFullYear()), String(d.getFullYear())]
    }
    function groupOf(e) {
        switch (groupBy) {
        case "kind": {
            if (e.dir) return [0, I18n.t("Pastas")]
            if (e.app) return [1, I18n.t("Aplicativos")]
            const t = e.type || ""
            if (t.startsWith("image/")) return [2, I18n.t("Imagens")]
            if (t === "application/pdf") return [3, I18n.t("Documentos PDF")]
            if (t.startsWith("video/")) return [4, I18n.t("Vídeos")]
            if (t.startsWith("audio/")) return [5, I18n.t("Músicas")]
            if (archiveRe.test(e.name)) return [6, I18n.t("Arquivos compactados")]
            if (/word|document|spreadsheet|presentation|opendocument|text\//.test(t)) return [7, I18n.t("Documentos")]
            return [8, I18n.t("Outros")]
        }
        case "mtime": return dayGroup(e.mtime)
        case "atime": return dayGroup(e.atime)
        case "ctime": return dayGroup(e.ctime)
        case "size": {
            if (e.dir) return [0, I18n.t("Pastas")]
            const s = e.size
            if (s < 1e6) return [5, I18n.t("Menos de 1 MB")]
            if (s < 1e8) return [4, "1 MB – 100 MB"]
            if (s < 1e9) return [3, "100 MB – 1 GB"]
            return [2, I18n.t("Mais de 1 GB")]
        }
        case "tags": {
            const t = (e.tags ?? [])[0]
            return t ? [tagNames.indexOf(t), tagLabel(t)] : [99, I18n.t("Sem etiqueta")]
        }
        case "name": {
            const c = (e.name[0] || "#").toUpperCase()
            return /[A-ZÀ-Ý]/.test(c) ? [c.normalize("NFD")[0].charCodeAt(0), c.normalize("NFD")[0]] : [0, "#"]
        }
        }
        return [0, ""]
    }
    readonly property bool grouped: groupBy !== "none" && viewMode !== "columns"
    function groupSort(list) {
        if (!grouped) return list
        const g = list.map((e, i) => [groupOf(e), i, e])
        g.sort((a, b) => a[0][0] - b[0][0] || a[1] - b[1])
        return g.map(x => Object.assign({}, x[2], { group: x[0][1] }))
    }
    // Lista: pastas abertas pelo triângulo (os filhos entram logo abaixo)
    property var expanded: ({})
    property var childLists: ({})
    function fetchChildren(d) {
        request("list", { path: d, hidden: showHidden }, r => {
            const c = Object.assign({}, fm.childLists); c[d] = r.entries; fm.childLists = c
        }, () => {})
    }
    function toggleExpand(e, on) {
        if (!e?.dir) return
        const x = Object.assign({}, expanded)
        const want = on === undefined ? !x[e.path] : on
        if (want === !!x[e.path]) return
        if (want) { x[e.path] = true; fetchChildren(e.path) }
        else for (const k of Object.keys(x)) if (k === e.path || k.startsWith(e.path + "/")) delete x[k]
        expanded = x
        watch()
    }
    function withChildren(list, depth) {
        if (viewMode !== "list" || grouped || searching || !Object.keys(expanded).length) return list
        const out = []
        for (const e of list) {
            out.push(depth ? Object.assign({}, e, { depth: depth }) : e)
            if (e.dir && expanded[e.path] && childLists[e.path])
                for (const c of withChildren(sortList(childLists[e.path].filter(x => pickAccepts(x))), depth + 1)) out.push(c)
        }
        return out
    }
    // Tamanho das pastas (Lista › Calcular todos os tamanhos)
    property var dirSizes: ({})
    function requestDirSizes() {
        const d = listing.entries.filter(e => e.dir && e.path.startsWith("/")).map(e => e.path)
        if (d.length) request("dir_sizes", { paths: d }, () => {}, () => {})
    }
    readonly property var entries: groupSort(withChildren(sortList((searching ? searchResults : listing.entries).filter(e => pickAccepts(e))), 0))
    // Linha de informação embaixo do nome (Opções de Visualização)
    function itemInfo(e) {
        if (!e) return ""
        if (e.dir) return e.count !== undefined ? e.count + (e.count === 1 ? " item" : I18n.t(" itens")) : ""
        if (e.app) return ""
        return human(e.size)
    }
    // Nome mostrado (sem extensão, se "Mostrar todas as extensões" estiver desligado)
    function label(e) {
        if (!e) return ""
        if (showExtensions || e.dir || e.app) return e.name
        const i = e.name.lastIndexOf(".")
        return i > 0 ? e.name.slice(0, i) : e.name
    }

    // ---------- Busca (na pasta atual e subpastas) ----------
    property string query: ""
    property string searchKind: ""           // image | video | audio | pdf | doc | archive | folder
    property int searchDays: -1              // modificado: -1 qualquer data, 0 hoje, 7, 30
    property bool searchContent: false       // também dentro dos arquivos (texto, PDF, OCR de imagens)
    property bool searchAI: false            // busca inteligente: a IA entende o pedido (Enter)
    property var searchTerms: []             // palavras que a IA sugeriu
    property int aiqToken: 0
    property bool aiThinking: false
    function runAISearch() {
        const q = query.trim()
        if (!q) return
        aiThinking = true; searchTerms = []
        request("ai_search", { query: q }, t => fm.aiqToken = t, () => fm.aiThinking = false)
    }
    readonly property bool searching: query.trim().length > 0 || searchKind !== "" || searchDays >= 0
    onSearchKindChanged: searchTimer.restart()
    onSearchDaysChanged: searchTimer.restart()
    onSearchContentChanged: if (query.trim()) searchTimer.restart()
    onSearchScopeChanged: { saveSoon.restart(); if (searching) searchTimer.restart() }
    readonly property string searchRoot: searchScope === "computer" || !listing.path.startsWith("/") ? home : listing.path
    property var searchResults: []
    property int searchGen: 0
    property bool searchDone: true
    onQueryChanged: { if (searchAI) searchTerms = []; searchTimer.restart() }
    Timer {
        id: searchTimer; interval: 250
        onTriggered: {
            fm.searchResults = []
            if (!fm.searching) return
            fm.searchDone = false
            if (fm.searchAI && !fm.searchTerms.length) { fm.searchDone = true; return }   // espera a IA (Enter)
            fm.request("search", { path: fm.searchRoot, query: fm.query.trim(), hidden: fm.showHidden, kind: fm.searchKind || null,
                                   days: fm.searchDays >= 0 ? fm.searchDays : null, content: fm.searchContent,
                                   terms: fm.searchAI ? fm.searchTerms : null }, g => fm.searchGen = g)
        }
    }
    function searchBatch(m) {
        if (m.gen !== searchGen) return
        if (m.done) searchDone = true
        if (!m.paths.length) return
        request("stat_many", { paths: m.paths }, r => { if (m.gen === fm.searchGen) fm.searchResults = fm.searchResults.concat(r) })
    }
    function searchTimer_restart() { searchTimer.restart() }
    function clearSearch() { if (query) query = ""; searchKind = ""; searchDays = -1; searchTerms = [] }
    // Pasta inteligente: guarda a busca atual na barra lateral
    function saveSearch(name) {
        const n = (name || query.trim() || I18n.t("Busca")).trim()
        smartFolders = smartFolders.concat([{ name: n, query: query.trim(), kind: searchKind, days: searchDays, content: searchContent, scope: searchScope, path: searchRoot }])
        saveSoon.restart()
        showToast(I18n.t("Busca salva na barra lateral"))
    }
    function openSmart(sf) {
        navigate(sf.scope === "computer" ? home : sf.path)
        searchScope = sf.scope
        Qt.callLater(() => { fm.searchKind = sf.kind || ""; fm.searchDays = sf.days ?? -1; fm.searchContent = !!sf.content; fm.query = sf.query || "" })
    }
    function removeSmart(i) { const l = smartFolders.slice(); l.splice(i, 1); smartFolders = l; saveSoon.restart() }

    // ---------- Seleção ----------
    property var selected: ({})
    property int anchor: -1
    readonly property var selectedList: entries.filter(e => selected[e.path])
    readonly property var focusEntry: anchor >= 0 && anchor < entries.length && selected[entries[anchor].path] ? entries[anchor]
                                     : (selectedList.length ? selectedList[selectedList.length - 1] : null)
    function isSel(e) { return selected[e.path] === true }
    // Clique: sozinho troca a seleção; Ctrl alterna; Shift estende
    function clickItem(e, mods) {
        // Pelo caminho: o item clicado pode ser outra cópia do objeto (a lista é
        // recalculada), e indexOf dava -1 — o Shift+clique nunca tinha ponto de partida
        const i = entries.findIndex(x => x.path === e.path)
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
        if (e.app) { request("launch", { app: e.app }); return }
        if (!e.dir && e.path.startsWith("/")) request("note_open", { paths: [e.path] }, () => {}, () => {})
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
    // Mostrar na pasta (resultado de busca, Recentes, etiqueta…)
    function revealPath(p) {
        const dir = p.replace(/\/[^\/]*$/, "") || "/"
        pendingSelect = p
        if (dir === path && !searching) selectPending()
        else navigate(dir)
    }
    function copyPaths(list) {
        const t = (list ?? selectedList).map(e => e.path).join("\n") || path
        Quickshell.execDetached(["wl-copy", t])
        showToast(I18n.t("Caminho copiado"))
    }
    function duplicateSel() { const s = selectedList.filter(e => e.path.startsWith("/")); if (s.length && !listing.virtual) request("duplicate", { paths: s.map(e => e.path) }) }
    function aliasSel() {
        const s = selectedList.filter(e => e.path.startsWith("/"))
        if (!s.length || listing.virtual) return
        request("alias", { paths: s.map(e => e.path) }, r => { fm.pushUndo({ type: "copy", pairs: r.map(x => ["", x]), label: I18n.t("Criar atalho") }); fm.pendingSelect = r[0]; fm.reload() })
    }
    function showOriginal(e) { request("link_target", { path: (e ?? focusEntry).path }, t => fm.revealPath(t)) }
    function folderWithSel() {
        const s = selectedList.filter(e => e.path.startsWith("/"))
        if (!s.length || listing.virtual) return
        request("folder_with", { paths: s.map(e => e.path), name: I18n.t("Nova pasta com itens") }, r => {
            fm.pushUndo({ type: "move", pairs: r.pairs, label: I18n.t("Nova pasta com itens") })
            fm.pendingRename = r.path
            fm.reload()
        })
    }
    function rotateSel(deg) {
        const s = selectedList.filter(e => e.image)
        if (s.length) request("rotate", { paths: s.map(e => e.path), deg: deg ?? -90 }, () => { for (const e of s) fm.patchEntry(e.path, { mtime: Date.now() / 1000 }); fm.reload() })
    }
    function removeBg() { const s = selectedList.filter(e => e.image); if (s.length) request("remove_bg", { paths: s.map(e => e.path) }) }
    property var markupEntry: null           // imagem aberta na Marcação
    function markup(e) { e = e ?? selectedList.find(x => x.image); if (e?.image) { quickLook = false; markupEntry = e } }
    function makePdf() { const s = selectedList.filter(e => e.image); if (s.length) request("make_pdf", { paths: s.map(e => e.path) }) }
    function convertSel(f) { const s = selectedList.filter(e => e.image); if (s.length) request("convert_image", { paths: s.map(e => e.path), fmt: f }) }
    function sharePhone(list) {
        const s = (list ?? selectedList).filter(e => !e.dir && e.path.startsWith("/"))
        if (!s.length) { showToast(I18n.t("Escolha um ou mais arquivos")); return }
        showToast(I18n.t("Enviando ao celular…"))
        request("share_phone", { paths: s.map(e => e.path) }, () => fm.showToast(I18n.t("Enviado ao celular")))
    }
    function newDocument(kind) { request("new_from", { dir: path, kind: kind }, p => { fm.pendingRename = p; fm.reload() }) }
    function goToPath(p) {
        p = (p || "").trim()
        if (!p) return
        if (p.startsWith("file://")) p = decodeURIComponent(p.slice(7))
        p = p.replace(/^~/, home)
        if (/^[a-z]+:\/\//i.test(p) && !p.startsWith("trash:")) { connectTo(p); return }
        navigate(p.length > 1 ? p.replace(/\/+$/, "") : p)
    }
    function connectTo(uri, user, pass) {
        showToast(I18n.t("Conectando a ") + uri + "…")
        request("connect", Object.assign({ uri: uri }, user ? { user: user } : {}, pass ? { password: pass } : {}), p => {
            fm.recentServers = [uri].concat(fm.recentServers.filter(x => x !== uri)).slice(0, 10)
            saveSoon.restart()
            if (fm.dialog === "connect") fm.closeDialog()
            fm.navigate(p)
        }, err => {
            if (err === "PASSWORD") { fm.dialogData = { uri: uri, needAuth: true }; fm.dialog = "connect" }
            else fm.showToast(err)
        })
    }
    // Digitar o começo do nome seleciona o item (como no Finder)
    property string typeBuf: ""
    Timer { id: typeTimer; interval: 900; onTriggered: fm.typeBuf = "" }
    function typeSelect(ch) {
        typeBuf += ch.toLowerCase(); typeTimer.restart()
        const norm = x => x.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
        const b = norm(typeBuf)
        let i = entries.findIndex(e => norm(e.name).startsWith(b))
        if (i < 0) i = entries.findIndex(e => norm(e.name) > b)
        if (i >= 0) selectIndex(i)
    }
    // Renomear no lugar (Ícones, Lista, Colunas); Galeria usa a janelinha
    property string renaming: ""
    function startRename(e) {
        if (!e || listing.trash || listing.virtual || !e.path.startsWith("/")) return
        if (viewMode === "gallery") { askRename(e); return }
        renaming = e.path
    }
    function finishRename(e, name) {
        renaming = ""
        focusMain()
        if (!name || name === e.name) return
        const ext = x => { const i = x.lastIndexOf("."); return i > 0 && !e.dir ? x.slice(i + 1).toLowerCase() : "" }
        if (!showExtensions && !e.dir && e.name.lastIndexOf(".") > 0 && name.lastIndexOf(".") <= 0)
            name += e.name.slice(e.name.lastIndexOf("."))
        if (warnExtension && ext(e.name) && ext(name) !== ext(e.name)) {
            dialogData = { entry: e, name: name }; dialog = "extension"; return
        }
        doRename(e, name)
    }
    // Copiar/mover com pergunta quando o nome já existe (Substituir / Manter os dois / Pular)
    function transfer(move, sources, dest) {
        sources = sources.filter(x => x && x.startsWith("/"))
        if (!sources.length || !dest || !dest.startsWith("/")) return
        request("conflicts", { sources: sources, dest: dest }, c => {
            if (!c.length) { fm.request(move ? "move" : "copy", { sources: sources, dest: dest }); return }
            fm.dialogData = { move: move, sources: sources, dest: dest, conflicts: c }
            fm.dialog = "conflict"
        })
    }
    function cancelJob(id) { request("cancel", { job: id }, () => {}, () => {}) }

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
        if (listing.trash || listing.virtual) return
        // Usa a área de transferência do sistema (funciona com o Nautilus e navegadores)
        request("clip_get", {}, r => {
            const c = r.paths.length ? r : fm.clip
            if (!c.paths.length) { fm.showToast(I18n.t("Nada para colar")); return }
            fm.transfer(c.cut, c.paths, dest || fm.path)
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
        if (listing.trash || listing.virtual) return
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
            if (e) { pendingRename = ""; selectIndex(entries.indexOf(e)); startRename(e) }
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
        if (m.result?.cancelled) showToast(I18n.t("Cancelado"))
        if (m.result?.pairs?.length) {
            pushUndo({ type: m.result.move ? "move" : "copy", pairs: m.result.pairs, label: m.label })
            showToast((m.result.move ? I18n.t("Movido: ") : I18n.t("Copiado: ")) + (m.result.pairs.length === 1 ? m.result.pairs[0][1].split("/").pop() : m.result.pairs.length + I18n.t(" itens")), true)
            pendingSelect = m.result.pairs[0][1]
        }
        if (m.result?.path) pendingSelect = m.result.path
        splitTick++
        reload()
    }

    // ---------- Desfazer ----------
    property var undoStack: []
    function pushUndo(u, keepRedo) { undoStack = undoStack.concat([u]).slice(-50); if (!keepRedo) redoStack = [] }
    // Refazer (Ctrl+Shift+Z): repete o que o último Desfazer desfez
    property var redoStack: []
    function redo() {
        if (!redoStack.length) { showToast(I18n.t("Nada para refazer")); return }
        const u = redoStack[redoStack.length - 1]
        redoStack = redoStack.slice(0, -1)
        switch (u.type) {
        case "rename": request("rename", { path: u.at, name: u.name }, np => fm.pushUndo({ type: "rename", from: np, name: u.oldName, label: u.label }, true)); break
        case "renameMany": request("rename_many", { pairs: u.pairs.map(p => [p[0], p[1].split("/").pop()]) }, done => { fm.pushUndo({ type: "renameMany", pairs: done, label: u.label }, true); fm.reload() }); break
        case "trash": request("trash", { paths: u.paths }, done => fm.pushUndo({ type: "trash", paths: done, label: u.label }, true)); break
        case "move": for (const p of u.pairs) request("move", { sources: [p[0]], dest: p[1].substring(0, p[1].lastIndexOf("/")) || "/" }); pushUndo(u, true); break
        case "copy": case "create":
            // o que o Desfazer mandou para a lixeira volta
            request("list", { path: "trash:///" }, r => {
                const want = u.type === "copy" ? u.pairs.map(p => p[1]) : [u.path]
                fm.request("restore", { uris: r.entries.filter(e => want.includes(e.origPath)).map(e => e.uri) }, () => fm.pushUndo(u, true))
            })
            break
        }
        toast = I18n.t("Refeito: ") + u.label; toastTimer.restart()
    }
    function undo() {
        if (!undoStack.length) { showToast(I18n.t("Nada para desfazer")); return }
        const u = undoStack[undoStack.length - 1]
        undoStack = undoStack.slice(0, -1)
        // O que precisa para refazer depois
        let r = u
        if (u.type === "rename") r = { type: "rename", at: u.from.replace(/[^\/]*$/, "") + u.name, name: u.from.split("/").pop(), oldName: u.name, label: u.label }
        else if (u.type === "renameMany") r = { type: "renameMany", pairs: u.pairs.map(p => [p[0], p[1]]), label: u.label }
        else if (u.type === "move") r = { type: "move", pairs: u.pairs, label: u.label }
        redoStack = redoStack.concat([r]).slice(-50)
        switch (u.type) {
        case "rename": request("rename", { path: u.from, name: u.name }); break
        case "renameMany": request("rename_many", { pairs: u.pairs.map(p => [p[1], p[0].split("/").pop()]) }, () => fm.reload()); break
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
        // Disco criptografado (LUKS): pede a senha antes (o files.py também devolve PASSWORD se o gvfs pedir)
        if (v.encrypted) { dialogData = { vol: v, wrong: false, busy: false }; dialog = "luks"; return }
        showToast(I18n.t("Montando ") + v.name + "...")
        request("mount", { id: v.id }, p => { if (p) fm.navigate(p) }, err => {
            if (err === "PASSWORD") { fm.dialogData = { vol: v, wrong: false, busy: false }; fm.dialog = "luks" }
            else fm.showToast(err)
        })
    }
    function unlockVolume(v, password, remember) {
        dialogData = { vol: v, wrong: false, busy: true }
        request("mount", { id: v.id, password: password, remember: remember }, p => {
            fm.closeDialog()
            fm.showToast(v.name + I18n.t(" destravado"))
            if (p) fm.navigate(p)
        }, err => {
            if (fm.dialog !== "luks") return
            if (err === "WRONG_PASSWORD" || err === "PASSWORD") fm.dialogData = { vol: v, wrong: true, busy: false }
            else { fm.closeDialog(); fm.showToast(err) }
        })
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
        if (!s[0].startsWith("/") && !s[0].startsWith("trash")) return
        request("info", { paths: s }, r => {
            fm.dialogData = r; fm.dialog = "info"
            if (r.items.length === 1 && r.items[0].path.startsWith("/"))
                fm.request("meta", { path: r.items[0].path }, m => { if (fm.dialog === "info") fm.dialogData = Object.assign({}, fm.dialogData, { meta: m }) }, () => {})
        })
    }
    function askDelete(list) {
        if (list === "all" && !warnEmptyTrash) { request("empty_trash", {}, () => fm.showToast(I18n.t("Lixeira esvaziada"))); return }
        dialogData = list; dialog = "delete"
    }
    function askBatchRename() { if (selectedList.length > 1) { dialogData = selectedList; dialog = "batch" } }
    function askGoTo() { dialogData = { text: path.startsWith("/") ? path.replace(home, "~") + "/" : "~/" }; dialog = "goto" }
    function askConnect() { dialogData = { uri: recentServers[0] ?? "smb://", needAuth: false }; dialog = "connect" }
    function askSaveSearch() { dialogData = { name: query.trim() }; dialog = "savesearch" }
    property bool viewOptions: false
    property bool settingsOpen: false
    property string popup: ""                 // share | tags | action | group | title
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
    // A raiz das colunas fica fixa enquanto se navega dentro dela: antes, entrar
    // em Documents (que também está na barra lateral) a partir de "tiago"
    // trocava a raiz e a coluna "tiago" sumia. Clicar na barra lateral
    // (navigateRoot) recomeça as colunas naquela pasta, como no Finder.
    property string columnRoot: ""
    function under(p, r) { return p === r || p.startsWith(r === "/" ? "/" : r + "/") }
    function rootFor(p) {
        let root = "/"
        for (const r of sidebarRoots)
            if (under(p, r) && r.length > root.length) root = r
        return root
    }
    function navigateRoot(p) { if (p && p.startsWith("/")) columnRoot = p; navigate(p) }
    onPathChanged: if (path.startsWith("/") && !(columnRoot && under(path, columnRoot))) columnRoot = rootFor(path)
    readonly property var columnPaths: {
        if (!path.startsWith("/")) return [path]
        const root = columnRoot && under(path, columnRoot) ? columnRoot : rootFor(path)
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
        if (tagRenames[t]) return tagRenames[t]
        if (t.startsWith("c:")) return (customTags.find(x => x.id === t)?.name) ?? t.slice(2)
        return I18n.t(({ red: "Vermelho", orange: "Laranja", yellow: "Amarelo", green: "Verde",
                         blue: "Azul", purple: "Roxo", gray: "Cinza" })[t] ?? t)
    }
    function kind(e) { return e.dir ? I18n.t("Pasta") : (e.desc || I18n.t("Arquivo")) }
    // Título da janela/barra (nome da pasta, como no Finder)
    readonly property string title: searching ? I18n.t("Buscando em ") + (searchScope === "computer" ? I18n.t("Este computador") : "“" + (crumbs[crumbs.length - 1]?.name ?? "") + "”")
        : path === home ? (home.split("/").pop()) : (crumbs[crumbs.length - 1]?.name ?? "")
    readonly property var crumbs: {
        if (listing.trash || path.startsWith("trash:")) return [{ name: I18n.t("Lixeira"), path: "trash:///" }]
        if (path === "recent:") return [{ name: I18n.t("Recentes"), path: path }]
        if (path === "apps:") return [{ name: I18n.t("Aplicativos"), path: path }]
        if (!path.startsWith("/")) return [{ name: listing.name || path, path: path }]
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
    readonly property var window: fw           // testes: captura da janela
    FloatingWindow {
        id: win
        visible: fm.open
        onVisibleChanged: if (!visible) { if (fm.picking) fm.finishPick(null); fm.open = false }
        title: fm.picking ? I18n.t("Escolher arquivos") + (fm.pick.title ? " — " + fm.pick.title : "") : (fm.title ? fm.title + " — " : "") + I18n.t("Orbe Arquivos")
        implicitWidth: 1180
        implicitHeight: 740
        color: Finder.glass ? "transparent" : Finder.bg

        FilesWindow { id: fw; anchors.fill: parent; fm: fm.fmRef }
    }
}
