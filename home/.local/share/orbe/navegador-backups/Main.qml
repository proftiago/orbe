// Orbe Navegador: lateral de vidro (largura ajustável), abas fixas que abrem nelas
// mesmas, espaços, barra de comando central (estilo Arc) e a nova aba do Orbe.
// Motor: Blink (Qt WebEngine). Histórico, sessão e nova aba ficam em main.py.
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Controls.Basic
import QtWebEngine
import QtQuick.Effects
import QtQuick.Dialogs

Window {
    id: win
    width: 1400; height: 900
    minimumWidth: 720; minimumHeight: 480
    visible: true
    // vidro igual ao terminal (kitty): preto translúcido, sem desfoque (regra caderno-vidro)
    color: light ? paper : Qt.rgba(0, 0, 0, backend.glassOpacity)
    Behavior on color { ColorAnimation { duration: 300 } }
    // ---------- estilo: Orbe (vidro escuro) ou Dia (papel claro, página em cartão) ----------
    readonly property bool light: backend.look === "dia"
    readonly property bool tabsTop: backend.tabsTop
    property bool focusMode: false
    property bool focusBarPeek: false
    onLightChanged: iconRefresh.restart()
    readonly property real barH: (light || tabsTop) && !focusMode && !fullscreen ? 40 : 0
    readonly property real stripH: tabsTop && !focusMode && !fullscreen ? (light ? 46 : 40) : 0
    function hl(a) { return light ? Qt.rgba(0, 0, 0, a * 0.55) : Qt.rgba(1, 1, 1, a) }
    readonly property color card: light ? "#fdfcfa" : Qt.rgba(0.11, 0.11, 0.13, 1)
    readonly property color pageBg: light ? "#f7f5f1" : Qt.rgba(0.07, 0.07, 0.09, 0.95)
    readonly property color selBg: light ? "#1c1c1e" : "#ffffff"
    readonly property color selFg: light ? "#ffffff" : "#000000"
    readonly property real intensity: space.intensity === undefined ? 1 : space.intensity
    readonly property color paper: spaceTint ? Qt.tint("#efece6", Qt.alpha(spaceTint[1], 0.05 + 0.15 * intensity)) : "#efece6"
    title: (curItem && curItem.title ? curItem.title + " — " : "") + "Orbe Navegador"

    readonly property var t: Object.assign({}, backend.theme, light ? { fg: "#1c1c1e", fgSoft: "#2c2c2e", fgDim: "#5e5e63", fgFaint: "#8a8a8f", blue: "#0a6cff" }
                                                                     : { fgSoft: "#ececec", fgDim: "#c8c8c8", fgFaint: "#a8a8a8" })
    readonly property string ui: Qt.fontFamilies().indexOf("Inter") >= 0 ? "Inter" : "Geist"
    readonly property string newTabUrl: "https://orbe.nova/"

    // ---------- estado ----------
    // Cada espaço tem uma lista só, na ordem em que aparece na lateral. Cada item é:
    //   aba:   { uid, url, title, icon, loading, zone: "pin"|"open", folder: uid da pasta|"",
    //            home (endereço fixado), seen (último uso, ms), audible, muted, media }
    //   pasta: { uid, kind: "folder", name, open, zone, folder }
    // zone "pin" = abas fixas do espaço (acima da linha); "open" = abas soltas (abaixo, arquivam sozinhas)
    property var spaces: []
    property int cur: 0
    property var views: ({})          // uid → WebEngineView
    property var pinTabs: ({})        // url do atalho do topo → aba { uid: "pin:<url>", url, title, icon, loading, pin: true }
    property var activePin: null      // atalho do topo em uso (null = uma aba da lista)
    property var closed: []
    property int uidSeq: 1
    property bool sidebarOpen: true
    property bool peek: false          // lateral escondida aparecendo por cima (mouse na borda esquerda)
    // Só a lateral se mexe (desliza por cima, desenhada como uma camada: barato para a placa
    // de vídeo); o site muda de tamanho UMA vez — no fim ao abrir, no começo ao fechar
    property real reveal: showing ? 1 : 0
    readonly property bool showing: ((sidebarOpen && !focusMode) || peek) && !fullscreen && !tabsTop
    readonly property bool docking: sidebarOpen && !fullscreen && !tabsTop && !focusMode
    property bool pageDocked: true          // a página está ao lado da lateral (e não por baixo)
    readonly property bool animating: reveal > 0.001 && reveal < 0.999
    Behavior on reveal { NumberAnimation { duration: win.showing ? 460 : 300; easing.type: win.showing ? Easing.OutQuint : Easing.InOutCubic } }
    onDockingChanged: pageDocked = docking && reveal >= 0.999
    onRevealChanged: if (docking && reveal >= 0.999) pageDocked = true
    property bool fullscreen: false
    property real sideW: backend.sidebarWidth
    property var profile: null
    readonly property var space: spaces[cur] || ({ name: "", tabs: [], active: 0 })
    readonly property var curTab: { const x = space.tabs[space.active]; return x && !isFolder(x) ? x : null }
    readonly property var curItem: activePin || curTab
    readonly property var curView: curItem ? (views[curItem.uid] || null) : null
    readonly property var rows: buildRows(space)
    // arrastar e soltar
    property var dragUid: null
    property var dropTarget: null     // { kind: "slot"|"into"|"fav"|"space", ... }
    // mídia e mini player
    property var miniUid: null
    property var lastUid: null
    readonly property var curUid: curItem ? curItem.uid : null
    property bool tidying: false
    readonly property var mediaTabs: {
        const out = []
        const add = x => { if (x && x.media && x.uid !== curUid && x.uid !== miniUid && views[x.uid]) out.push(x) }
        for (const s of spaces) for (const x of s.tabs) add(x)
        for (const k in pinTabs) add(pinTabs[k])
        return out.slice(0, 3)
    }

    function commit() { Qt.callLater(commitNow) }
    function commitNow() {
        spaces = spaces.map(s => Object.assign({}, s, { tabs: s.tabs.slice() }))
        pinTabs = Object.assign({}, pinTabs)
        if (activePin) activePin = pinTabs[activePin.url] || null
        saveTimer.restart()
    }
    Timer {
        id: saveTimer; interval: 800
        onTriggered: { win.saveNowSession(); if (backend.syncOn) { const sg = win.syncSpaces(); if (win.lastSyncSig && sg !== win.lastSyncSig) backend.syncTouch(); win.lastSyncSig = sg } }
    }
    function saveNowSession() {
        backend.saveSession(JSON.stringify({
            current: win.cur,
            spaces: win.spaces.map(s => {
                const keep = s.tabs.filter(x => win.isFolder(x) || x.url !== "about:blank")
                const act = s.tabs[s.active]
                return { name: s.name, active: Math.max(0, keep.indexOf(act)),
                    icon: s.icon || "", color: s.color || "", separate: !!s.separate, pid: s.pid || "", intensity: s.intensity === undefined ? 1 : s.intensity, pinCollapsed: !!s.pinCollapsed,
                    tabs: keep.map(x => win.isFolder(x)
                        ? { kind: "folder", id: x.uid, name: x.name, open: !!x.open, zone: x.zone || "open", folder: x.folder || "", color: x.color || "", icon: x.icon || "", iconSet: !!x.iconSet }
                        : { url: x.url, title: x.title, zone: x.zone || "open", folder: x.folder || "", home: x.home || "", seen: x.seen || 0, grp: x.grp || "", w: x.w || 1, label: x.label || "" }) }
            })
        }))
    }
    function tabOf(uid) {
        if (typeof uid === "string") { for (const k in pinTabs) if (pinTabs[k].uid === uid) return pinTabs[k]; return null }
        for (const s of spaces) for (const x of s.tabs) if (x.uid === uid) return x
        return null
    }
    // O Google recusa login em navegadores com Chromium embutido; na página de login
    // o navegador se apresenta como Firefox (mesma solução do qutebrowser) e volta depois
    property var uaLogin: ({})        // storageName do perfil → está na página de login
    function isLogin(u) { return /^https:\/\/accounts\.google\.[a-z.]+\//i.test(u.toString()) }
    function needsUA(u, p) { return p && isLogin(u) !== !!uaLogin[p.storageName] }
    function applyUA(u, p) {
        const login = isLogin(u)
        if (!p || login === !!uaLogin[p.storageName]) return
        uaLogin[p.storageName] = login
        p.httpUserAgent = login ? backend.firefoxUA : backend.userAgent
        try { p.clientHints.isAllClientHintsEnabled = !login } catch (e) {}
    }
    function isNewTab(u) { return !u || u === "orbe:nova" || u.toString().indexOf(newTabUrl) === 0 }
    function hostOf(u) { const m = (u || "").toString().match(/^[a-z]+:\/\/([^/:?#]+)/i); return m ? m[1].replace(/^www\./, "") : "" }
    function esc(s) { return (s || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
    function isFolder(x) { return !!x && x.kind === "folder" }
    // nome que aparece na lateral: o que você deu, ou o título sem o nome do site no fim
    function shortTitle(t, u) {
        if (!t) return t
        let s = t.replace(/^\(\d+\+?\)\s*/, "")
        const host = hostOf(u).split(".")
        const parts = s.split(/\s+[-|–—·:]\s+/)
        if (parts.length > 1) {
            const last = parts[parts.length - 1].toLowerCase()
            // corta só o que parece nome de site: tem o nome do domínio, ou é curto e sem "/"
            if (host.some(w => w.length > 2 && last.indexOf(w) >= 0)
                || (last.length <= 18 && last.indexOf("/") < 0 && last.split(" ").length <= 3 && parts.slice(0, -1).join(" ").length >= 8)) parts.pop()
            s = parts.join(" – ")
        }
        return s.trim() || t
    }
    function displayTitle(x) { return x ? (x.label || shortTitle(x.title, x.url) || "Nova aba") : "" }
    function renameTab(uid, name) { const x = tabOf(uid); if (!x) return; if (name.trim()) x.label = name.trim().slice(0, 40); else delete x.label; commit() }
    property bool renamingAI: false
    function renameAllAI() {
        if (!backend.hasAI) { toast.show("Falta a chave da IA"); return }
        const tabs = space.tabs.filter(x => !isFolder(x) && /^https?:/.test(x.url))
        if (!tabs.length) return
        renamingAI = true
        toast.show("✦ Dando nomes curtos às abas…")
        backend.renameTabs(JSON.stringify(tabs.map(x => ({ id: String(x.uid), title: x.title || "", url: x.url }))))
    }
    function applyRename(text) {
        renamingAI = false
        let m = {}
        try { m = JSON.parse(text) } catch (e) {}
        if (m.__erro) { toast.show("IA: " + m.__erro); return }
        let n = 0
        for (const s of spaces) for (const x of s.tabs) if (m[String(x.uid)]) { x.label = String(m[String(x.uid)]).slice(0, 40); n++ }
        commit()
        toast.show(n + " abas renomeadas · botão direito → Renomear para mudar")
    }

    // ---------- sincronização ----------
    property string lastSyncSig: ""
    function syncSpaces() {
        return JSON.stringify(spaces.map(sp => ({ name: sp.name, icon: sp.icon || "", color: sp.color || "",
            pinned: sp.tabs.filter(x => zoneOf(x) === "pin").map(x => isFolder(x)
                ? { kind: "folder", id: x.uid, name: x.name, open: !!x.open, folder: x.folder || "" }
                : { url: x.home || x.url, title: x.label || x.title || "", folder: x.folder || "" }) })))
    }
    function syncNow() { backend.syncNow(syncSpaces()) }
    Timer { interval: 10 * 60 * 1000; running: backend.syncOn; repeat: true; onTriggered: win.syncNow() }
    Timer { interval: 15000; running: backend.syncOn; onTriggered: win.syncNow() }
    function applySync(text) {
        let remote = []
        try { remote = JSON.parse(text) } catch (e) { return }
        for (const rs of remote) {
            let k = spaces.findIndex(sp => sp.name === rs.name)
            if (k < 0) { spaces.push({ name: rs.name, active: 0, tabs: [], icon: "", color: "", separate: false, pid: "" }); k = spaces.length - 1 }
            const sp = spaces[k]
            sp.icon = rs.icon || ""; sp.color = rs.color || ""
            const act = sp.tabs[sp.active]
            for (const x of sp.tabs) if (zoneOf(x) === "pin") dropView(x.uid)
            const keep = sp.tabs.filter(x => zoneOf(x) !== "pin")
            const ids = {}
            const pins = (rs.pinned || []).map(x => { const uid = uidSeq++; if (x.kind === "folder") ids[x.id] = uid; return Object.assign({}, x, { uid: uid, zone: "pin" }) })
            for (const x of pins) {
                x.folder = x.folder !== "" && ids[x.folder] !== undefined ? ids[x.folder] : ""
                delete x.id
                if (x.kind !== "folder") { x.home = x.url; x.icon = ""; x.loading = false; x.seen = Date.now(); if (!x.title) x.title = hostOf(x.url) }
            }
            sp.tabs = pins.concat(keep)
            sp.active = act && keep.indexOf(act) >= 0 ? sp.tabs.indexOf(act) : Math.max(0, sp.tabs.findIndex(x => !isFolder(x)))
        }
        lastSyncSig = syncSpaces()
        commit()
        if (curTab && !activePin) ensureView(curTab)
        toast.show("Sincronizado com o outro computador")
    }

    // ---------- importar do Chrome ----------
    function importChrome() {
        let r = {}
        try { r = JSON.parse(backend.importChrome()) } catch (e) { return { error: "falhou" } }
        let nb = 0
        const s = spaces[cur]
        const add = (node, parent) => {
            if (nb > 400) return
            if (node.kind === "url") {
                if (!/^https?:/.test(node.url)) return
                s.tabs.push({ uid: uidSeq++, url: node.url, title: node.name || hostOf(node.url), icon: "", loading: false,
                              zone: "pin", folder: parent, home: node.url, seen: Date.now() })
                nb++
            } else {
                const f = { uid: uidSeq++, kind: "folder", name: node.name || "Pasta", open: false, zone: "pin", folder: parent }
                s.tabs.push(f)
                for (const c of node.children || []) add(c, f.uid)
            }
        }
        if ((r.bookmarks || []).length) {
            const top = { uid: uidSeq++, kind: "folder", name: "Favoritos do Chrome", open: true, zone: "pin", folder: "" }
            const keep = s.tabs[s.active]
            s.tabs.push(top)
            for (const root of r.bookmarks) for (const c of root.children || []) add(c, top.uid)
            keepActive(s, keep ? keep.uid : null)
            commit()
        }
        r.nb = nb
        return r
    }
    // páginas do próprio navegador: notas e quadros (sem site por trás)
    function isSpecial(u) { return !!u && (u === "orbe:brief" || u.indexOf("orbe:nota:") === 0 || u.indexOf("orbe:quadro:") === 0 || u.indexOf("orbe:chat:") === 0) }
    function specialTitle(u) {
        if (u === "orbe:brief") return "☀ Brief de hoje"
        if (u.indexOf("orbe:chat:") === 0) { const c = backend.chats.find(x => x.id === u.slice(10)); return c ? c.title : "Chat" }
        if (u.indexOf("orbe:nota:") === 0) { const n = backend.notes.find(x => x.id === u.slice(10)); return n ? (n.title || n.text.split("\n")[0] || "Nota") : "Nota" }
        const e = backend.easels.find(x => x.id === u.slice(12)); return e ? e.name : "Quadro"
    }
    function openSpecial(u) {
        for (let k = 0; k < spaces.length; k++) {
            const i = spaces[k].tabs.findIndex(t => t.url === u)
            if (i >= 0) { if (k !== cur) switchSpace(k); activate(i); return }
        }
        newTab(u)
    }
    function openNote(id) { openSpecial("orbe:nota:" + id) }
    function openEasel(id) { openSpecial("orbe:quadro:" + id) }
    function zoneOf(x) { return (x && x.zone) || "open" }

    // linhas da lateral: fixas do espaço (com pastas), linha, "Nova aba", abas soltas
    function buildRows(s) {
        const out = []
        const tabs = s.tabs || []
        const walk = (zone, parent, depth, gc) => {
            for (let i = 0; i < tabs.length; i++) {
                const x = tabs[i]
                if (zoneOf(x) !== zone || (x.folder || "") !== parent) continue
                if (isFolder(x)) {
                    let n = 0
                    for (const t of tabs) if (t.folder === x.uid) n++
                    out.push({ kind: "folder", i: i, x: x, depth: depth, n: n, gc: x.color || "" })
                    if (x.open) walk(zone, x.uid, depth + 1, x.color || "")
                    else {
                        // grupo fechado continua mostrando a aba ativa de dentro (como no Dia)
                        const act = tabs[s.active]
                        if (act && !isFolder(act)) {
                            let f = act.folder, inside = false
                            while (f !== "" && f !== undefined) { if (f === x.uid) { inside = true; break } const p = tabs.find(t => t.uid === f); f = p ? (p.folder || "") : "" }
                            if (inside) out.push({ kind: "tab", i: s.active, x: act, depth: depth + 1, gc: x.color || "", peek: true })
                        }
                    }
                } else if (x.grp) {
                    // tela dividida: uma linha só com as abas lado a lado (na 1ª que aparecer)
                    if (out.some(r => r.kind === "split" && r.x.grp === x.grp)) continue
                    const members = []
                    for (let j = 0; j < tabs.length; j++)
                        if (tabs[j].grp === x.grp && !isFolder(tabs[j])) members.push({ i: j, x: tabs[j] })
                    if (members.length < 2) out.push({ kind: "tab", i: i, x: x, depth: depth, gc: gc })
                    else out.push({ kind: "split", i: i, x: x, depth: depth, members: members, gc: gc })
                } else out.push({ kind: "tab", i: i, x: x, depth: depth, gc: gc })
            }
        }
        if (!s.pinCollapsed) walk("pin", "", 0, "")
        out.push({ kind: "divider", pinned: out.length, collapsed: !!s.pinCollapsed, hidden: s.pinCollapsed ? tabs.filter(t => zoneOf(t) === "pin" && !isFolder(t)).length : 0 })
        out.push({ kind: "newtab" })
        walk("open", "", 0, "")
        for (let k = 0; k < out.length; k++) {
            const r = out[k]
            if (r.kind !== "folder" || (r.depth || 0) !== 0) continue
            if (!r.x.open && !(out[k + 1] && out[k + 1].peek)) continue
            const bc = r.x.color || ""
            let j = k + 1
            while (j < out.length && (out[j].depth || 0) > 0 && out[j].kind !== "divider" && out[j].kind !== "newtab") j++
            const end = j - 1
            if (end === k) { r.box = "only"; r.bc = bc; continue }
            r.box = "first"; r.bc = bc
            for (let m = k + 1; m < end; m++) { out[m].box = "mid"; out[m].bc = bc }
            out[end].box = "last"; out[end].bc = bc
            k = end
        }
        return out
    }
    // abas na ordem da lateral (as de uma tela dividida, da esquerda para a direita)
    function flatTabs(rs) {
        const out = []
        for (const r of rs) {
            if (r.kind === "tab") out.push({ i: r.i, x: r.x })
            else if (r.kind === "split") for (const m of r.members) out.push(m)
        }
        return out
    }
    function tabOrder() { return flatTabs(rows).map(r => r.i) }
    function cycle(d) {
        const o = tabOrder()
        if (!o.length) return
        const p = activePin ? -1 : o.indexOf(space.active)
        activate(o[(p + d + o.length) % o.length])
    }
    function activateNth(n) {
        const o = tabOrder()
        if (o.length) activate(n < 0 ? o[o.length - 1] : o[Math.min(n, o.length - 1)])
    }
    function keepActive(s, uid) {
        const i = uid === null ? -1 : s.tabs.findIndex(t => t.uid === uid)
        if (i >= 0) { s.active = i; return true }
        return false
    }
    // depois de tirar a aba ativa: a próxima na ordem da lateral (de preferência uma solta)
    function pickNext(s, order, pos) {
        const live = order.filter(k => k >= 0 && k < s.tabs.length && !isFolder(s.tabs[k]))
        const open = live.filter(k => zoneOf(s.tabs[k]) === "open")
        const pool = open.length ? open : live
        if (!pool.length) { s.active = -1; return false }
        s.active = pool[Math.max(0, Math.min(pos, pool.length - 1))]
        return true
    }
    function touch(x) { if (x) x.seen = Date.now() }

    // ---------- abas ----------
    function newTab(url, background, noLoad) {
        const x = { uid: uidSeq++, url: url || "orbe:nova", title: url ? (isSpecial(url) ? specialTitle(url) : hostOf(url)) : "Nova aba", icon: "", loading: false,
                    zone: "open", folder: "", home: "", seen: Date.now() }
        const s = spaces[cur]
        const c = s.tabs[s.active]
        const keep = c ? c.uid : null
        let at
        if (c && !isFolder(c) && zoneOf(c) === "open" && !activePin && !(backend.newTop && !background)) { at = s.active + 1; x.folder = c.folder || "" }
        else {
            at = s.tabs.findIndex(t => zoneOf(t) === "open" && !t.folder)
            if (at < 0) at = s.tabs.length
        }
        s.tabs.splice(at, 0, x)
        if (!background) { s.active = at; activePin = null }
        else keepActive(s, keep)
        commit()
        if (!background || noLoad) ensureView(x, noLoad)
        return x
    }
    function ensureView(x, noLoad) {
        if (!x || !profile || isFolder(x) || isSpecial(x.url)) return null
        if (views[x.uid]) return views[x.uid]
        const sp = spaceOfUid(x.uid)
        const v = viewComp.createObject(pageArea, { tabUid: x.uid, profile: sp ? profileOfSpace(sp) : profile })
        const m = Object.assign({}, views); m[x.uid] = v; views = m
        if (!noLoad) {
            if (isNewTab(x.url)) v.loadHtml(backend.newTabHtml(light), newTabUrl)
            else v.url = x.url
        }
        return v
    }
    function dropView(uid) {
        if (miniUid === uid) miniUid = null
        const v = views[uid]
        if (v) { const m = Object.assign({}, views); delete m[uid]; views = m; v.destroy() }
    }
    function activate(i) {
        const s = spaces[cur]
        const x = s.tabs[i]
        if (!x) return
        if (isFolder(x)) { toggleFolder(x.uid); return }
        s.active = i
        activePin = null
        touch(x)
        if (x.asleep) { x.asleep = false; const v0 = views[x.uid]; if (v0) v0.lifecycleState = WebEngineView.LifecycleState.Active }
        commit()
        ensureView(x)
        ensureGroup(x)
    }
    function closeTab(i, force) {
        const s = spaces[cur]
        const x = s.tabs[i]
        if (!x || isFolder(x)) return
        if (zoneOf(x) === "pin" && !force) { unloadPinned(i); return }
        if (!isNewTab(x.url)) { closed.push({ url: x.url, space: cur }); if (closed.length > 30) closed.shift() }
        const order = tabOrder()
        const pos = order.indexOf(i)
        const wasActive = i === s.active && !activePin
        const keep = curTab ? curTab.uid : null
        dropView(x.uid)
        s.tabs.splice(i, 1)
        fixGroups(s)
        if (wasActive) pickNext(s, order.filter(k => k !== i).map(k => k > i ? k - 1 : k), pos)
        else keepActive(s, keep)
        commit()
        if (s.active < 0 || !s.tabs[s.active] || isFolder(s.tabs[s.active])) { if (!activePin) newTab() }
        else if (!activePin) ensureView(s.tabs[s.active])
    }
    // aba fixa do espaço: "fechar" só descarrega e volta ao endereço fixado
    function unloadPinned(i) {
        const s = spaces[cur]
        const x = s.tabs[i]
        if (!x) return
        const order = tabOrder()
        const wasActive = i === s.active && !activePin
        dropView(x.uid)
        x.url = x.home || x.url
        x.loading = false; x.audible = false; x.media = false
        if (wasActive) {
            const open = order.filter(k => zoneOf(s.tabs[k]) === "open")
            if (open.length) s.active = open[0]
            else { commit(); newTab(); return }
        }
        commit()
        if (wasActive) ensureView(s.tabs[s.active])
    }
    function resetPinned(uid) {
        const x = tabOf(uid)
        if (!x || !x.home) return
        x.url = x.home
        const v = views[uid]
        if (v) v.url = x.home
        commit()
    }
    function closeCurrent() {
        if (activePin) {        // atalho do topo: descarrega (na próxima vez abre no endereço do atalho)
            const p = activePin
            activePin = null
            dropView(p.uid)
            const m = Object.assign({}, pinTabs); delete m[p.url]; pinTabs = m
            if (!curTab) newTab()
            else ensureView(curTab)
            return
        }
        if (curTab) closeTab(space.active)
    }
    function reopenClosed() {
        const c = closed.pop()
        if (!c) return
        if (c.space !== cur && c.space < spaces.length) switchSpace(c.space)
        newTab(c.url)
    }
    function switchSpace(k) {
        if (k < 0 || k >= spaces.length) return
        if (k !== cur) { listShift = (k > cur ? 1 : -1) * 46; slideAnim.restart() }
        cur = k
        activePin = null
        const s = spaces[k]
        if (!s.tabs[s.active] || isFolder(s.tabs[s.active])) {
            const o = flatTabs(buildRows(s))
            s.active = o.length ? o[0].i : -1
        }
        commit()
        if (s.active < 0) newTab()
        else { touch(s.tabs[s.active]); ensureView(s.tabs[s.active]) }
    }
    // ---------- tela dividida: até 4 abas lado a lado (abas com o mesmo "grp") ----------
    readonly property var panes: {
        const x = activePin ? null : curTab
        if (!x || !x.grp) return null
        const order = flatTabs(rows).map(r => r.x)
        let grp = space.tabs.filter(t => !isFolder(t) && t.grp === x.grp)
        if (grp.length < 2) return null
        grp.sort((a, b) => { const ia = order.indexOf(a), ib = order.indexOf(b); return (ia < 0 ? 999 : ia) - (ib < 0 ? 999 : ib) })
        let total = 0
        for (const t of grp) total += (t.w || 1)
        const map = {}, list = []
        let acc = 0
        const vert = grp[0].sd === "v"
        grp.forEach((t, i) => { const w = (t.w || 1) / total; map[t.uid] = { x: acc, w: w, i: i, n: grp.length, v: vert }; list.push(t.uid); acc += w })
        return { map: map, list: list, focus: x.uid, v: vert }
    }
    function groupOf(x) { return x && x.grp ? space.tabs.filter(t => !isFolder(t) && t.grp === x.grp) : [] }
    function ensureGroup(x) { for (const t of groupOf(x)) ensureView(t) }
    function fixGroups(s) {
        const n = {}
        for (const t of s.tabs) if (t.grp) n[t.grp] = (n[t.grp] || 0) + 1
        for (const t of s.tabs) if (t.grp && n[t.grp] < 2) { delete t.grp; delete t.w }
    }
    function splitWith(uid, withUid) {
        const s = spaces[cur]
        const a = s.tabs.find(t => t.uid === withUid), b = s.tabs.find(t => t.uid === uid)
        if (!a || !b || a === b || isFolder(a) || isFolder(b)) return
        const g = a.grp || ("g" + (uidSeq++))
        const members = s.tabs.filter(t => t.grp === g && t !== b)
        if (members.length >= 4) { toast.show("A tela dividida vai até 4 sites"); return }
        if (b.grp) { delete b.grp; fixGroups(s) }
        a.grp = g; b.grp = g
        for (const t of s.tabs) if (t.grp === g) t.w = 1
        // b vai para o lado do último do grupo, no mesmo lugar da lista
        s.tabs.splice(s.tabs.indexOf(b), 1)
        const last = Math.max(...s.tabs.map((t, i) => t.grp === g ? i : -1))
        b.zone = zoneOf(a); b.folder = a.folder || ""; b.home = b.zone === "pin" ? (b.home || b.url) : ""
        s.tabs.splice(last + 1, 0, b)
        s.active = s.tabs.indexOf(b)
        activePin = null
        touch(b)
        commit()
        ensureGroup(b)
    }
    function splitNew() {
        const a = curTab
        if (!a || activePin) { newTab(); return }
        const x = newTab()
        splitWith(x.uid, a.uid)
    }
    function unsplit(uid) {
        const s = spaces[cur]
        const x = s.tabs.find(t => t.uid === uid)
        if (!x || !x.grp) return
        delete x.grp; delete x.w
        fixGroups(s)
        commit()
    }
    function unsplitAll() {
        const s = spaces[cur]
        const g = curTab && curTab.grp
        if (!g) return
        for (const t of s.tabs) if (t.grp === g) { delete t.grp; delete t.w }
        commit()
    }
    function resizePanes(i, fx) {
        if (!panes) return
        const L = panes.list, a = panes.map[L[i]], b = panes.map[L[i + 1]]
        const pair = a.w + b.w
        const wa = Math.max(0.12, Math.min(pair - 0.12, fx - a.x))
        for (const t of space.tabs) if (panes.map[t.uid]) t.w = panes.map[t.uid].w
        const ta = space.tabs.find(t => t.uid === L[i]), tb = space.tabs.find(t => t.uid === L[i + 1])
        ta.w = wa; tb.w = pair - wa
        commit()
    }

    // ---------- Peek: link de um atalho do topo ou aba fixa abre por cima, sem criar aba ----------
    readonly property bool peekOn: !!views["peek"]
    function isMeeting(u) { return /^https:\/\/(meet\.google\.com|([a-z0-9-]+\.)?zoom\.us|teams\.(microsoft|live)\.com)\//i.test(u.toString()) }
    function isPeekSource(uid) {
        if (typeof uid === "string") return uid.indexOf("pin:") === 0
        const x = tabOf(uid)
        return !!x && zoneOf(x) === "pin"
    }
    function peekView(prof) {
        if (views["peek"]) return views["peek"]
        const v = viewComp.createObject(peekContent, { tabUid: "peek", profile: prof || profile })
        const m = Object.assign({}, views); m["peek"] = v; views = m
        return v
    }
    function openPeek(url, prof) { peekView(prof).url = url }
    function closePeek() { dropView("peek") }
    function peekToTab() {
        const v = views["peek"]
        if (!v) return
        const x = newTab(v.url.toString(), true)
        const m = Object.assign({}, views); delete m["peek"]; m[x.uid] = v; views = m
        v.tabUid = x.uid
        v.parent = pageArea
        x.title = v.title || x.title
        activate(spaces[cur].tabs.indexOf(x))
    }

    // ---------- links de outros apps: regra de destino → janela rápida → aba ----------
    property var littles: []
    function raiseMain() { win.show(); win.raise(); win.requestActivate() }
    function openExternal(url) {
        const rule = backend.ruleFor(url)
        const k = rule ? spaces.findIndex(sp => sp.name === rule) : -1
        if (k >= 0) { if (k !== cur) switchSpace(k); newTab(url); raiseMain(); return }
        if (backend.littleWindow) {
            const w = littleComp.createObject(null, { startUrl: url, lprofile: profileOfSpace(space) })
            littles = littles.concat([w])
            return
        }
        newTab(url); raiseMain()
    }
    // abrir algo digitado em nova aba respeitando as regras
    function newTabRouted(url) {
        const rule = backend.ruleFor(url)
        const k = rule ? spaces.findIndex(sp => sp.name === rule) : -1
        if (k >= 0 && k !== cur) { switchSpace(k); toast.show("Aberto em " + spaces[k].name + " (regra)") }
        return newTab(url)
    }

    // ---------- espaços: cor, ícone, contas separadas, gesto de dois dedos ----------
    property real listShift: 0
    NumberAnimation { id: slideAnim; target: win; property: "listShift"; to: 0; duration: 340; easing.type: Easing.OutCubic }
    readonly property var spaceColors: ({
        "coral": ["#ff6b6b", "#ffa36c"], "ambar": ["#fc4a1a", "#f7b733"], "lima": ["#56ab2f", "#a8e063"],
        "mar": ["#43cea2", "#185a9d"], "ceu": ["#56ccf2", "#2f80ed"], "indigo": ["#8e9efc", "#5b5ce6"],
        "uva": ["#c471f5", "#fa71cd"], "rosa": ["#ff758c", "#ff7eb3"], "noite": ["#3a1c71", "#d76d77"],
        "grafite": ["#8e9eab", "#4b5563"] })
    readonly property var spaceTint: spaceColors[space.color] || null
    function setSpace(k, key, val) {
        const sp = spaces[k]
        if (!sp) return
        sp[key] = val
        commit()
    }
    function toggleSeparate(k) {
        const sp = spaces[k]
        if (!sp) return
        if (!sp.pid) sp.pid = Date.now().toString(36)
        sp.separate = !sp.separate
        // as abas abertas passam a usar o outro perfil: recarregam
        for (const t of sp.tabs) dropView(t.uid)
        commit()
        if (k === cur && curTab && !activePin) ensureView(curTab)
        toast.show(sp.separate ? "Espaço " + sp.name + ": contas separadas (entre de novo nos sites)" : "Espaço " + sp.name + ": contas de todos os espaços")
    }
    function addSpace() {
        spaces.push({ name: "Novo espaço", active: 0, tabs: [], icon: "", color: "", separate: false, pid: "" })
        commit()
        switchSpace(spaces.length - 1)
        return spaces.length - 1
    }
    function deleteSpace(k) {
        if (spaces.length <= 1 || !spaces[k]) return
        const sp = spaces[k]
        const out = sp.tabs.filter(t => !isFolder(t) && !isNewTab(t.url)).map(t => ({ url: t.url, title: t.title, space: sp.name }))
        for (const t of sp.tabs) dropView(t.uid)
        if (out.length) backend.archiveTabs(JSON.stringify(out))
        spaces.splice(k, 1)
        const nk = Math.max(0, Math.min(cur > k ? cur - 1 : cur, spaces.length - 1))
        cur = -1
        commit()
        switchSpace(nk)
        toast.show("Espaço apagado" + (out.length ? " · " + out.length + " abas no arquivo" : ""))
    }
    property real swipeAcc: 0
    property bool swipeLocked: false
    Timer { id: swipeEnd; interval: 220; onTriggered: { win.swipeAcc = 0; win.swipeLocked = false } }
    // dois dedos para os lados na lateral troca de espaço (rolagem natural: dedos à esquerda = próximo)
    function swipe(dx) {
        swipeEnd.restart()
        if (swipeLocked) return
        swipeAcc += dx
        if (Math.abs(swipeAcc) < 110) return
        const k = cur + (swipeAcc < 0 ? 1 : -1)
        swipeLocked = true
        swipeAcc = 0
        if (k >= 0 && k < spaces.length) switchSpace(k)
    }
    function goToUid(uid) {
        if (typeof uid === "string") {
            const p = backend.pins.find(q => "pin:" + q.url === uid)
            if (p) openPin(p)
            return
        }
        for (let k = 0; k < spaces.length; k++) {
            const i = spaces[k].tabs.findIndex(t => t.uid === uid)
            if (i >= 0) { if (k !== cur) switchSpace(k); activate(i); return }
        }
    }
    function navigate(text, inNewTab) {
        const u = backend.resolve(text)
        if (!u) { if (inNewTab) newTab(); return }
        if (inNewTab || !curItem) { newTabRouted(u); return }
        const x = curItem
        const v = ensureView(x)
        x.url = u
        if (v) { v.url = u; v.forceActiveFocus() }
        commit()
    }

    // ---------- mover, fixar no espaço, pastas ----------
    function setZone(s, x, zone) {
        x.zone = zone
        if (!isFolder(x)) x.home = zone === "pin" ? (x.home || x.url) : ""
        else for (const t of s.tabs) if (t.folder === x.uid) setZone(s, t, zone)
    }
    function isInside(s, folderUid, ancestorUid) {
        let f = folderUid
        while (f !== "" && f !== undefined && f !== null) {
            if (f === ancestorUid) return true
            const p = s.tabs.find(t => t.uid === f)
            f = p ? (p.folder || "") : ""
        }
        return false
    }
    function moveItem(uid, zone, folder, beforeUid) {
        const s = spaces[cur]
        const i = s.tabs.findIndex(t => t.uid === uid)
        if (i < 0 || beforeUid === uid) return
        const x = s.tabs[i]
        if (isFolder(x) && isInside(s, folder, x.uid)) return
        const keep = s.tabs[s.active] ? s.tabs[s.active].uid : null
        s.tabs.splice(i, 1)
        setZone(s, x, zone)
        x.folder = folder || ""
        let at = beforeUid !== null && beforeUid !== undefined ? s.tabs.findIndex(t => t.uid === beforeUid) : -1
        if (at < 0) at = s.tabs.length
        s.tabs.splice(at, 0, x)
        keepActive(s, keep)
        commit()
    }
    function pinToSpace(uid) {
        const x = tabOf(uid)
        if (!x || isNewTab(x.url)) return
        moveItem(uid, "pin", "", null)
        toast.show("Fixada em " + space.name)
    }
    function unpinFromSpace(uid) {
        const s = spaces[cur]
        const first = s.tabs.find(t => zoneOf(t) === "open" && !t.folder && t.uid !== uid)
        moveItem(uid, "open", "", first ? first.uid : null)
    }
    function moveToSpace(uid, k) {
        const s = spaces[cur], d = spaces[k]
        if (!d || k === cur) return
        const x = s.tabs.find(t => t.uid === uid)
        if (!x) return
        const ids = [uid]
        for (let n = 0; n < ids.length; n++) for (const t of s.tabs) if (t.folder === ids[n]) ids.push(t.uid)
        const items = s.tabs.filter(t => ids.indexOf(t.uid) >= 0)
        const act = s.tabs[s.active]
        const wasActive = act && ids.indexOf(act.uid) >= 0 && !activePin
        const order = tabOrder().filter(k2 => ids.indexOf(s.tabs[k2].uid) < 0).map(k2 => s.tabs[k2].uid)
        s.tabs = s.tabs.filter(t => ids.indexOf(t.uid) < 0)
        x.folder = ""
        if (profileOfSpace(s) !== profileOfSpace(d)) for (const t of items) dropView(t.uid)
        const dAct = d.tabs[d.active]
        d.tabs.splice(0, 0, ...items)
        if (dAct) d.active = d.tabs.indexOf(dAct)
        else d.active = d.tabs.indexOf(items.find(t => !isFolder(t)) || items[0])
        if (wasActive) {
            const firstOpen = order.map(u => s.tabs.findIndex(t => t.uid === u)).filter(k2 => k2 >= 0)
            s.active = firstOpen.length ? firstOpen[0] : -1
        } else keepActive(s, act ? act.uid : null)
        commit()
        toast.show("Movida para " + d.name)
        if (s.active < 0) newTab()
        else if (wasActive) ensureView(s.tabs[s.active])
    }
    function newFolder(zone, parent, withUid) {
        const s = spaces[cur]
        const used = s.tabs.filter(t => isFolder(t)).length
        const f = { uid: uidSeq++, kind: "folder", name: "Novo grupo", open: true, zone: zone || "pin", folder: parent || "",
                    color: groupColorIds[used % 7], icon: "" }
        let at = withUid !== undefined && withUid !== null ? s.tabs.findIndex(t => t.uid === withUid) : -1
        const keep = s.tabs[s.active] ? s.tabs[s.active].uid : null
        if (at < 0) at = s.tabs.length
        s.tabs.splice(at, 0, f)
        keepActive(s, keep)
        if (withUid !== undefined && withUid !== null) {
            const x = s.tabs.find(t => t.uid === withUid)
            if (x) { x.folder = f.uid; setZone(s, x, f.zone) }
        }
        commit()
        return f
    }
    function newFolderPrompt() {
        const f = newFolder("pin", "")
        ctx.items = []
        ctx.place(tabArea, 20, 40)
        ctx.open()
        ctx.startRename(f.name, n => renameFolder(f.uid, n))
    }
    readonly property var groupColors: ({ azul: "#5b8cff", roxo: "#a77bff", rosa: "#ff6fae", vermelho: "#ff5f57",
                                          laranja: "#ff9f43", amarelo: "#f2c230", verde: "#34c77b", cinza: "#8e8e93" })
    readonly property var groupColorIds: ["azul", "roxo", "rosa", "vermelho", "laranja", "amarelo", "verde", "cinza"]
    function groupColor(id) { return groupColors[id] || t.fgDim }
    // emoji automático pelo nome do grupo (dá para trocar no botão direito)
    function autoEmoji(name) {
        const n = (name || "").toLowerCase()
        const map = [
            [/aula|ingl[eê]s|english|curso|estud|li[cç][aã]o|exerc|duolingo|det\b|toefl|ielts|gram/, "📚"],
            [/fast ?fluent|trabalh|gest[aã]o|empresa|neg[oó]cio|cliente|lead|crm|venda/, "💼"],
            [/compra|loja|mercado|pre[cç]o|black friday|oferta|carrinho/, "🛒"],
            [/viag|voo|hotel|passagem|turismo/, "✈️"],
            [/m[uú]sica|spotify|playlist|podcast/, "🎵"],
            [/v[ií]deo|youtube|filme|s[eé]rie|netflix|assistir/, "🎬"],
            [/finan|banco|pix|pagamento|boleto|dinheiro|imposto|nota fiscal/, "💰"],
            [/design|figma|canva|arte|imagem|foto/, "🎨"],
            [/c[oó]digo|github|dev|program|api|bug|deploy|site/, "💻"],
            [/sa[uú]de|academia|treino|m[eé]dico|dieta/, "🏋️"],
            [/not[ií]cia|jornal|artigo|blog|ler depois|leitura|livro/, "📰"],
            [/receita|comida|cozinha|restaurante/, "🍳"],
            [/agenda|calend|reuni[aã]o|meet|evento/, "📅"],
            [/e-?mail|gmail|correio|mensage|whatsapp|conversa/, "✉️"],
            [/jogo|game|steam|xbox/, "🎮"],
            [/casa|fam[ií]lia|pessoal/, "🏠"],
            [/ideia|projeto|plano|roadmap|lan[cç]amento|launch/, "🚀"]
        ]
        for (const m of map) if (m[0].test(n)) return m[1]
        return ""
    }
    function setFolder(uid, key, val) {
        const f = tabOf(uid)
        if (!f) return
        f[key] = val
        if (key === "icon") f.iconSet = true
        commit()
    }
    // × do grupo: fecha as abas soltas de dentro e descarrega as fixas (o grupo continua)
    function closeGroupTabs(uid) {
        const s = spaces[cur]
        const ids = [uid]
        for (let n = 0; n < ids.length; n++) for (const t of s.tabs) if (t.folder === ids[n]) ids.push(t.uid)
        const inside = s.tabs.filter(t => ids.indexOf(t.uid) > 0 && !isFolder(t))
        let n = 0
        for (const t of inside) {
            const i = s.tabs.indexOf(t)
            if (zoneOf(t) === "pin") { if (views[t.uid]) { unloadPinned(i); n++ } }
            else { closeTab(i); n++ }
        }
        toast.show(n ? n + (n === 1 ? " aba fechada" : " abas fechadas") : "Nenhuma aba aberta no grupo")
    }
    // ---- agenda ao vivo (atalho da Agenda mostra "em 4 min" e brilha perto da hora)
    property var calNext: null
    property var nowTick: new Date()
    function refreshCal() {
        nowTick = new Date()
        try { const l = JSON.parse(backend.calendarPreview()); calNext = l.length ? l[0] : null } catch (e) { calNext = null }
    }
    Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: win.refreshCal() }
    readonly property int calMin: calNext ? Math.round((calNext.start - nowTick.getTime()) / 60000) : 99999
    readonly property bool calNow: calNext !== null && calNext.start <= nowTick.getTime() && nowTick.getTime() < calNext.end
    readonly property string calLabel: !calNext ? "" : calNow ? "agora" : calMin <= 0 ? "agora" : calMin < 60 ? "em " + calMin + " min" : ""
    readonly property bool calGlow: calNext !== null && (calNow || calMin <= 10)
    readonly property bool calJoin: calNext !== null && !!calNext.link && (calNow || calMin <= 5)
    function joinMeeting() {
        if (!calJoin) refreshCal()
        if (calJoin) { newTab(calNext.link); toast.show("Entrando: " + calNext.title) }
        else toast.show(calNext && calNext.link ? "A próxima reunião é " + (calMin < 60 ? "em " + calMin + " min" : "mais tarde") : "Nenhuma reunião com link agora")
    }
    // ---- 10. zoom com aviso
    function zoomBy(d) {
        const v = curView
        if (!v) return
        v.zoomFactor = d === 0 ? 1 : Math.max(0.3, Math.min(3, Math.round((v.zoomFactor + d) * 10) / 10))
        toast.show("Zoom " + Math.round(v.zoomFactor * 100) + "%")
    }
    // ---- 3. ferramentas de desenvolvedor
    function openDevTools() {
        const v = curView
        if (!v) { toast.show("Abra uma página para inspecionar"); return }
        devComp.createObject(null, { target: v })
    }
    // ---- 5. copiar link sem rastreadores
    function cleanUrl(u) {
        try {
            const m = u.match(/^([^?#]*)(\?[^#]*)?(#.*)?$/)
            if (!m || !m[2]) return u
            const keep = m[2].slice(1).split("&").filter(kv => {
                const k = decodeURIComponent(kv.split("=")[0] || "").toLowerCase()
                return k && !/^(utm_|fbclid$|gclid$|dclid$|gbraid$|wbraid$|msclkid$|yclid$|igsh|igshid$|mc_(cid|eid)$|_hs(enc|mi)$|mkt_tok$|ref_src$|ref_url$|spm$|si$|share_id$|vero_|oly_|__s$|s_cid$|trk$)/.test(k)
            })
            return m[1] + (keep.length ? "?" + keep.join("&") : "") + (m[3] || "")
        } catch (e) { return u }
    }
    function copyLink(u) {
        const c = cleanUrl(u)
        clip.text = c; clip.selectAll(); clip.copy()
        toast.show(c !== u ? "Link copiado (sem rastreadores)" : "Link copiado")
    }
    // ---- 11. Ctrl+Q pede confirmação
    property bool quitArmed: false
    Timer { id: quitTimer; interval: 2500; onTriggered: win.quitArmed = false }
    function askQuit() {
        if (quitArmed) { saveNowSession(); Qt.quit(); return }
        quitArmed = true; quitTimer.restart()
        toast.show("Aperte Ctrl+Q de novo para fechar o navegador")
    }
    // ---- 9. esconder as abas fixas do espaço (clique no nome do espaço)
    function togglePinned() { const sp = spaces[cur]; sp.pinCollapsed = !sp.pinCollapsed; commit() }
    // ---- 6. aba fixa: volta ao endereço fixado e abre a página atual numa aba nova
    function resetPinnedKeep(uid) {
        const x = tabOf(uid)
        if (!x || !x.home || x.url === x.home) return
        newTab(x.url, true)
        resetPinned(uid)
        toast.show("Voltou ao endereço fixado · a página anterior abriu numa aba nova")
    }
    // ---- 1. botões laterais do mouse: na lateral trocam de espaço, na página voltam/avançam
    function mouseNav(dir, mx, my) {
        if (showing && mx < sidebar.x + sidebar.width) { const k = cur + dir; if (k >= 0 && k < spaces.length) switchSpace(k); return }
        const v = curView
        if (!v) return
        if (dir < 0 && v.canGoBack) v.goBack()
        else if (dir > 0 && v.canGoForward) v.goForward()
    }
    // ---- 2. várias abas selecionadas (Ctrl+clique / Shift+clique)
    property var selected: []
    property var selAnchor: null
    function toggleSelect(uid) {
        const cu = curTab ? curTab.uid : null
        let sel = selected.slice()
        if (!sel.length && cu !== null && cu !== uid) sel.push(cu)
        const i = sel.indexOf(uid)
        if (i >= 0) sel.splice(i, 1); else sel.push(uid)
        selected = sel; selAnchor = uid
    }
    function rangeSelect(uid) {
        const order = flatTabs(rows).map(r => r.x.uid)
        const a = order.indexOf(selAnchor !== null ? selAnchor : (curTab ? curTab.uid : uid)), b = order.indexOf(uid)
        if (a < 0 || b < 0) { toggleSelect(uid); return }
        selected = order.slice(Math.min(a, b), Math.max(a, b) + 1)
    }
    function clearSelection() { selected = []; selAnchor = null }
    function selTabs() { return selected.map(u => tabOf(u)).filter(x => x && !isFolder(x)) }
    function closeSelected() {
        const list = selTabs(); clearSelection()
        for (const x of list) { const i = spaces[cur].tabs.indexOf(x); if (i >= 0) closeTab(i, true) }
        toast.show(list.length + " abas fechadas")
    }
    function groupSelected() {
        const list = selTabs(); if (!list.length) return
        const f = newFolder(zoneOf(list[0]), list[0].folder || "", list[0].uid)
        for (const x of list.slice(1)) moveItem(x.uid, f.zone, f.uid, null)
        clearSelection()
        ctx.items = []; ctx.place(tabArea, 30, 40); ctx.open(); ctx.startRename(f.name, n => renameFolder(f.uid, n))
    }
    function moveSelected(k) { const list = selTabs(); clearSelection(); for (const x of list) moveToSpace(x.uid, k) }
    function copySelected() {
        const list = selTabs().filter(x => /^https?:/.test(x.url))
        clip.text = list.map(x => cleanUrl(x.url)).join("\n"); clip.selectAll(); clip.copy()
        toast.show(list.length + " links copiados"); clearSelection()
    }
    function archiveSelected() {
        const list = selTabs(); clearSelection()
        backend.archiveTabs(JSON.stringify(list.filter(x => /^https?:/.test(x.url)).map(x => ({ url: x.url, title: x.title, space: space.name }))))
        for (const x of list) { const i = spaces[cur].tabs.indexOf(x); if (i >= 0) closeTab(i, true) }
        toast.show(list.length + " abas guardadas no arquivo")
    }
    onCurChanged: clearSelection()
    // ---- 3. não lidos do Gmail no atalho
    property int gmailUnread: 0
    Timer { interval: 5 * 60 * 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: backend.requestMailPreview() }
    Connections {
        target: backend
        function onMailPreviewReady(text) { try { const m = JSON.parse(text); if (m.ok) win.gmailUnread = m.unread || 0 } catch (e) {} }
        function onMouseNav(dir, mx, my) { win.mouseNav(dir, mx, my) }
    }
    // ---- 6. traduzir a página
    function translatePage() {
        const it = curItem
        if (!it || !/^https?:/.test(it.url)) { toast.show("Abra uma página para traduzir"); return }
        navigate("https://translate.google.com/translate?sl=auto&tl=pt&u=" + encodeURIComponent(it.url), false)
    }
    // ---- 8. histórico do ‹ › (botão direito)
    function historyMenu(item, back) {
        const v = curView
        if (!v) return
        const list = back ? backHist : fwdHist
        if (!list.length) return
        ctx.renaming = false
        ctx.items = list.slice(0, 12).map(h => ({ label: (h.title || hostOf(h.url)).slice(0, 48), act: () => v.goBackOrForward(h.offset) }))
        ctx.place(item, 0, item.height + 4); ctx.open()
    }
    property var backHist: []
    property var fwdHist: []
    Instantiator {
        model: win.curView ? win.curView.history.backItems : null
        delegate: QtObject { required property url url; required property string title; required property int offset }
        onObjectAdded: (i, o) => win.backHist = [o].concat(win.backHist)
        onObjectRemoved: (i, o) => win.backHist = win.backHist.filter(x => x !== o)
    }
    Instantiator {
        model: win.curView ? win.curView.history.forwardItems : null
        delegate: QtObject { required property url url; required property string title; required property int offset }
        onObjectAdded: (i, o) => win.fwdHist = win.fwdHist.concat([o])
        onObjectRemoved: (i, o) => win.fwdHist = win.fwdHist.filter(x => x !== o)
    }
    onCurViewChanged: { backHist = []; fwdHist = [] }
    // ---- 11. tela dividida em cima/embaixo e virar a orientação
    function splitDir(dir, before) {
        const a = curTab
        if (!a || activePin) return
        const x = newTab()
        splitWith(x.uid, a.uid)
        for (const t of spaces[cur].tabs) if (t.grp === a.grp) t.sd = dir
        if (before) moveItem(x.uid, zoneOf(a), a.folder || "", a.uid)
        commit()
    }
    function flipSplit() {
        const a = curTab
        if (!a || !a.grp) return
        const nd = a.sd === "v" ? "h" : "v"
        for (const t of spaces[cur].tabs) if (t.grp === a.grp) t.sd = nd
        commit()
    }
    // ---- 12. Alt+clique: separa a aba da divisão / duplica a atual numa divisão
    function altClick(r, uid) {
        const x = tabOf(uid)
        if (!x) return
        if (x.grp) { unsplit(uid); toast.show("Separada da tela dividida"); return }
        if (curTab && curTab.uid === uid) { const n = newTab(x.url, true); splitWith(n.uid, uid) }
    }
    // ---- 13. página que travou
    function reviveTab(x) { if (!x) return; x.crashed = false; const v = views[x.uid]; if (v) v.reload(); commit() }
    // ---- 20. link copiado: "Colar e ir" no topo
    function clipboardUrl() {
        clipRead.text = ""; clipRead.paste()
        const t0 = clipRead.text.trim()
        return /^https?:\/\/\S+$/.test(t0) ? t0 : ""
    }
    // ---- 22. grupos: copiar links, colar link aqui, duplicar
    function folderTabs(uid) {
        const s0 = spaces[cur], ids = [uid], out = []
        for (let n = 0; n < ids.length; n++) for (const t of s0.tabs) if (t.folder === ids[n]) { if (isFolder(t)) ids.push(t.uid); else out.push(t) }
        return out
    }
    function copyFolderLinks(uid) {
        const list = folderTabs(uid).filter(x => /^https?:/.test(x.url))
        clip.text = list.map(x => cleanUrl(x.url)).join("\n"); clip.selectAll(); clip.copy()
        toast.show(list.length + " links copiados")
    }
    function pasteIntoFolder(uid) {
        const u = clipboardUrl()
        if (!u) { toast.show("Copie um link primeiro"); return }
        const f = tabOf(uid)
        const x = newTab(u, true)
        moveItem(x.uid, zoneOf(f), uid, null)
    }
    function duplicateFolder(uid) {
        const s0 = spaces[cur]
        const map = {}
        const copy = []
        const walkF = (fid, parent) => {
            const f = s0.tabs.find(t => t.uid === fid)
            const nf = Object.assign({}, f, { uid: uidSeq++, folder: parent, name: parent === f.folder ? f.name + " (cópia)" : f.name })
            copy.push(nf)
            for (const t of s0.tabs.filter(t => t.folder === fid)) {
                if (isFolder(t)) walkF(t.uid, nf.uid)
                else copy.push({ uid: uidSeq++, url: t.home || t.url, title: t.title, icon: "", loading: false, zone: t.zone, folder: nf.uid, home: t.home || "", seen: Date.now() })
            }
        }
        const f0 = s0.tabs.find(t => t.uid === uid)
        walkF(uid, f0.folder || "")
        const keep = s0.tabs[s0.active]
        const at = s0.tabs.indexOf(f0)
        s0.tabs.splice(at + 1, 0, ...copy)
        keepActive(s0, keep ? keep.uid : null)
        commit()
        toast.show("Grupo duplicado")
    }
    // ---- 23. arquivar as abas abaixo; endereço fixado
    function archiveBelow(uid) {
        const order = flatTabs(rows).map(r => r.x)
        const i = order.findIndex(x => x.uid === uid)
        const list = order.slice(i + 1).filter(x => zoneOf(x) === "open")
        if (!list.length) { toast.show("Nenhuma aba solta abaixo"); return }
        backend.archiveTabs(JSON.stringify(list.filter(x => /^https?:/.test(x.url)).map(x => ({ url: x.url, title: x.title, space: space.name }))))
        for (const x of list) { const k = spaces[cur].tabs.indexOf(x); if (k >= 0) closeTab(k, true) }
        toast.show(list.length + " abas guardadas no arquivo")
    }
    function setPinnedHome(uid, u) {
        const x = tabOf(uid)
        if (!x) return
        x.home = backend.resolve(u) || x.home
        commit()
        toast.show("Endereço fixado: " + hostOf(x.home))
    }
    // ---- 26. quadros: Ctrl+R atualiza os recortes ao vivo
    property int easelTick: 0
    function restoreArchived(a) {
        const k = a.space ? spaces.findIndex(sp => sp.name === a.space) : -1
        if (k >= 0 && k !== cur) switchSpace(k)
        newTab(a.url)
        backend.forgetArchived(a.i)
    }
    function toggleFolder(uid) { const f = tabOf(uid); if (f) { f.open = !f.open; commit() } }
    function renameFolder(uid, name) {
        const f = tabOf(uid)
        if (!f || !name.trim()) return
        f.name = name.trim().slice(0, 40)
        if (!f.iconSet) f.icon = autoEmoji(f.name)
        commit()
    }
    function deleteFolder(uid) {
        const s = spaces[cur]
        const i = s.tabs.findIndex(t => t.uid === uid)
        if (i < 0) return
        const f = s.tabs[i]
        for (const t of s.tabs) if (t.folder === uid) t.folder = f.folder || ""
        const keep = s.tabs[s.active] ? s.tabs[s.active].uid : null
        s.tabs.splice(i, 1)
        keepActive(s, keep)
        commit()
    }

    // ---------- atalhos do topo ----------
    function pinTab(x) {
        if (!x || win.isNewTab(x.url)) { toast.show("Abra um site primeiro e depois fixe"); return }
        if (x.pin) { toast.show("Já está nos atalhos"); return }
        const v = views[x.uid]
        const u = (v && v.url ? v.url.toString() : x.url)
        backend.addPin(u, x.title)
    }
    function pinCurrent() { pinTab(curItem) }
    // arrastar uma aba para os atalhos: vira atalho e a página continua aberta (sem recarregar)
    function favFromTab(uid) {
        const s = spaces[cur]
        const i = s.tabs.findIndex(t => t.uid === uid)
        const x = s.tabs[i]
        if (!x || isFolder(x) || isNewTab(x.url)) return
        const v = views[uid]
        const u = v && v.url ? v.url.toString() : x.url
        if (backend.isPinned(u)) { toast.show("Já está nos atalhos"); return }
        backend.addPin(u, x.title)
        const pin = backend.pins[backend.pins.length - 1]
        const wasActive = i === s.active && !activePin
        const order = tabOrder(), pos = order.indexOf(i)
        if (v) { const m = Object.assign({}, views); delete m[uid]; views = m }
        if (miniUid === uid) miniUid = null
        const keep = curTab ? curTab.uid : null
        s.tabs.splice(i, 1)
        if (wasActive) pickNext(s, order.filter(k => k !== i).map(k => k > i ? k - 1 : k), pos)
        else keepActive(s, keep)
        const p = { uid: "pin:" + pin.url, url: pin.url, title: pin.name, icon: x.icon, loading: false, pin: true, media: x.media, audible: x.audible }
        const m2 = Object.assign({}, pinTabs); m2[pin.url] = p; pinTabs = m2
        if (v) { v.tabUid = p.uid; const m3 = Object.assign({}, views); m3[p.uid] = v; views = m3 }
        if (wasActive) activePin = p
        commit()
    }
    function openPin(p) {
        let x = pinTabs[p.url]
        if (!x) {
            x = { uid: "pin:" + p.url, url: p.url, title: p.name, icon: "", loading: false, pin: true }
            const m = Object.assign({}, pinTabs); m[p.url] = x; pinTabs = m
        }
        activePin = x
        ensureView(x)
        commit()
    }

    // ---------- arquivo: abas soltas sem uso há X horas são guardadas sozinhas ----------
    function autoArchive() {
        const limit = backend.archiveHours * 3600000
        if (limit <= 0) return
        const now = Date.now(), out = []
        let changed = false
        spaces.forEach(s => {
            const act = s.tabs[s.active]
            const old = s.tabs.filter(x => !isFolder(x) && zoneOf(x) === "open" && x !== act && !x.audible
                                         && x.uid !== miniUid && now - (x.seen || now) > limit)
            if (!old.length) return
            for (const x of old) {
                if (!isNewTab(x.url)) out.push({ url: x.url, title: x.title, space: s.name })
                dropView(x.uid)
            }
            s.tabs = s.tabs.filter(x => old.indexOf(x) < 0)
            s.active = act ? s.tabs.indexOf(act) : -1
            changed = true
        })
        if (!changed) return
        if (out.length) backend.archiveTabs(JSON.stringify(out))
        commit()
    }
    Timer { interval: 5 * 60 * 1000; running: true; repeat: true; onTriggered: win.autoArchive() }
    Timer { interval: 20000; running: true; onTriggered: win.autoArchive() }
    function sleepTabs() {
        const lim = (backend.batterySaver ? Math.min(5, backend.sleepMinutes || 5) : backend.sleepMinutes) * 60000
        const freezeAfter = 5 * 60000
        const now = Date.now()
        let n = 0
        for (const uid in views) {
            const v = views[uid]
            if (!v || uid === "peek") continue
            const x = tabOf(v.tabUid)
            if (!x || v.visible || x.audible || v.tabUid === miniUid || (panes && panes.map[v.tabUid])) continue
            const idle = now - (x.seen || now)
            if (idle >= freezeAfter && v.lifecycleState === WebEngineView.LifecycleState.Active && (lim <= 0 || idle < lim)) { v.lifecycleState = WebEngineView.LifecycleState.Frozen; continue }
            if (lim <= 0 || idle < lim) continue
            if (v.lifecycleState !== WebEngineView.LifecycleState.Discarded) {
                v.lifecycleState = WebEngineView.LifecycleState.Discarded
                x.asleep = true; n++
            }
        }
        if (n) commit()
    }
    Timer { interval: 60000; running: true; repeat: true; onTriggered: win.sleepTabs() }
    // "Limpar": guarda no arquivo todas as abas soltas deste espaço
    function clearOpen() {
        const s = spaces[cur]
        const loose = s.tabs.filter(x => zoneOf(x) === "open")
        if (!loose.length) return
        const out = []
        for (const x of loose) {
            if (isFolder(x)) continue
            if (!isNewTab(x.url)) out.push({ url: x.url, title: x.title, space: s.name })
            dropView(x.uid)
        }
        const act = s.tabs[s.active]
        s.tabs = s.tabs.filter(x => zoneOf(x) !== "open")
        s.active = act && !activePin ? s.tabs.indexOf(act) : -1
        if (out.length) backend.archiveTabs(JSON.stringify(out))
        commit()
        toast.show(out.length + (out.length === 1 ? " aba guardada no arquivo" : " abas guardadas no arquivo"))
        if (!activePin && (s.active < 0 || isFolder(s.tabs[s.active]))) newTab()
    }
    // "Arrumar": agrupa as abas soltas em pastas por assunto (IA em main.py)
    function tidy() {
        const loose = space.tabs.filter(x => !isFolder(x) && zoneOf(x) === "open" && !x.folder && !isNewTab(x.url))
        if (loose.length < 3) { toast.show("Arrumar precisa de pelo menos 3 abas soltas"); return }
        tidying = true
        backend.tidyTabs(JSON.stringify(loose.map(x => ({ id: x.uid, title: x.title || "", url: x.url }))))
    }
    function applyTidy(text) {
        tidying = false
        let groups = []
        try { groups = JSON.parse(text) } catch (e) { return }
        const s = spaces[cur]
        let made = 0
        for (const g of groups) {
            const ids = (g.ids || []).filter(id => s.tabs.some(t => t.uid === id && zoneOf(t) === "open" && !t.folder))
            if (ids.length < 2) continue
            const at = Math.min(...ids.map(id => s.tabs.findIndex(t => t.uid === id)))
            const f = { uid: uidSeq++, kind: "folder", name: g.name || "Grupo", open: true, zone: "open", folder: "",
                        color: groupColorIds[(made + s.tabs.filter(t => isFolder(t)).length) % 7], icon: autoEmoji(g.name) }
            const keep = s.tabs[s.active] ? s.tabs[s.active].uid : null
            s.tabs.splice(at, 0, f)
            for (const id of ids) { const t = s.tabs.find(q => q.uid === id); if (t) t.folder = f.uid }
            keepActive(s, keep)
            made++
        }
        commit()
        toast.show(made ? "Abas arrumadas em " + made + (made === 1 ? " pasta" : " pastas") : "Nada para agrupar")
    }

    // ---------- mídia ----------
    readonly property string jsToggle: "(function(){var m=[].slice.call(document.querySelectorAll('video,audio'));"
        + "var p=m.find(function(e){return !e.paused});if(p){m.forEach(function(e){e.pause()});return false}"
        + "var q=m.find(function(e){return e.currentTime>0})||m[0];if(q){q.play();return true}return false})()"
    readonly property string jsPause: "(function(){[].slice.call(document.querySelectorAll('video,audio')).forEach(function(e){e.pause()})})()"
    readonly property string jsHasVideo: "(function(){return [].slice.call(document.querySelectorAll('video')).some(function(e){return !e.paused&&e.videoWidth>0})})()"
    readonly property string jsMiniOn: "(function(){var vs=[].slice.call(document.querySelectorAll('video'));"
        + "var v=vs.find(function(e){return !e.paused&&e.videoWidth>0});if(!v)return false;"
        + "if(!document.getElementById('__orbeMiniCss')){var s=document.createElement('style');s.id='__orbeMiniCss';"
        + "s.textContent='html.__orbeMiniOn video.__orbeMini{position:fixed!important;left:0!important;top:0!important;width:100vw!important;height:100vh!important;"
        + "max-width:none!important;max-height:none!important;margin:0!important;z-index:2147483647!important;background:#000!important;object-fit:contain!important;transform:none!important}"
        + "html.__orbeMiniOn,html.__orbeMiniOn body{overflow:hidden!important}"
        + "html.__orbeMiniOn .__orbeMiniUp{transform:none!important;filter:none!important;contain:none!important;will-change:auto!important;perspective:none!important}';"
        + "document.documentElement.appendChild(s)}"
        + "v.classList.add('__orbeMini');for(var e=v.parentElement;e;e=e.parentElement)e.classList.add('__orbeMiniUp');"
        + "document.documentElement.classList.add('__orbeMiniOn');return true})()"
    readonly property string jsMiniOff: "(function(){document.documentElement.classList.remove('__orbeMiniOn');"
        + "[].slice.call(document.querySelectorAll('.__orbeMini,.__orbeMiniUp')).forEach(function(e){e.classList.remove('__orbeMini');e.classList.remove('__orbeMiniUp')})})()"
    function togglePlay(uid) {
        const v = views[uid], x = tabOf(uid)
        if (!v || !x) return
        v.runJavaScript(jsToggle, playing => { x.audible = !!playing; commit() })
    }
    function toggleMute(uid) { const v = views[uid]; if (v) v.audioMuted = !v.audioMuted }
    function dismissMedia(uid) {
        const v = views[uid], x = tabOf(uid)
        if (v) v.runJavaScript(jsPause)
        if (x) { x.media = false; x.audible = false; commit() }
    }
    // mini player: ao sair de uma aba com vídeo tocando, o vídeo fica num quadro no canto
    onCurUidChanged: {
        const prev = lastUid
        lastUid = curUid
        if (miniUid !== null && miniUid === curUid) exitMini(false)
        if (prev === null || prev === curUid || prev === miniUid) return
        if (panes && panes.map[prev]) return
        const v = views[prev], x = tabOf(prev)
        if (!v || !x || isNewTab(x.url) || v.loading) return
        v.runJavaScript(jsHasVideo, has => { if (has && win.curUid !== prev && win.views[prev]) win.enterMini(prev) })
    }
    function enterMini(uid) {
        if (!backend.miniOn) return
        if (miniUid !== null && miniUid !== uid) exitMini(true)
        const v = views[uid]
        if (!v) return
        v.runJavaScript(jsMiniOn, ok => {
            if (!ok || win.curUid === uid || !win.views[uid]) return
            miniBox.moved = false
            v.parent = miniContent
            win.miniUid = uid
            const x = win.tabOf(uid)
            if (x) { x.audible = true; x.media = true; win.commit() }
        })
    }
    function exitMini(pause) {
        const uid = miniUid
        miniUid = null
        const v = views[uid]
        if (!v) return
        v.runJavaScript(jsMiniOff)
        if (pause) v.runJavaScript(jsPause)
        v.parent = pageArea
    }

    Connections {
        target: backend
        function onToast(text) { toast.show(text) }
        function onOpenRequested(url) { win.openExternal(url) }
        // ícone novo baixado: redesenha as novas abas abertas (sem mexer nas que você já está digitando)
        function onIconsChanged() { iconRefresh.restart() }
        function onTidyReady(text) { win.applyTidy(text) }
        function onRenameReady(text) { win.applyRename(text) }
        function onSyncApply(text) { win.applySync(text) }
    }
    Timer {
        id: iconRefresh
        interval: 1500
        onTriggered: {
            for (const uid in win.views) {
                const v = win.views[uid]
                if (v && win.isNewTab(v.url))
                    v.runJavaScript("(document.querySelector('input[name=q]') || {}).value || ''",
                                    typed => { if (!typed) v.loadHtml(backend.newTabHtml(win.light), win.newTabUrl) })
            }
        }
    }

    // ---------- perfis (sessão permanente) ----------
    // "orbe-navegador" é o perfil de todos; um espaço com "contas separadas" ganha o seu
    // (orbe-navegador-<id>): logins, cookies e cache só dele
    WebEngineProfilePrototype {
        id: proto
        storageName: "orbe-navegador"
        persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies
        httpCacheType: WebEngineProfile.DiskHttpCache
        persistentPermissionsPolicy: WebEngineProfile.StoreOnDisk
    }
    Component {
        id: protoComp
        WebEngineProfilePrototype {
            persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies
            httpCacheType: WebEngineProfile.DiskHttpCache
            persistentPermissionsPolicy: WebEngineProfile.StoreOnDisk
        }
    }
    property var profiles: ({})
    function setupProfile(p) {
        p.httpUserAgent = backend.userAgent
        p.clientHints.fullVersionList = { "Google Chrome": backend.chromeVersion, "Chromium": backend.chromeVersion, "Not=A?Brand": "24.0.0.0" }
        p.clientHints.fullVersion = backend.chromeVersion
        p.downloadPath = backend.downloadDir
        p.downloadRequested.connect(d => {
            d.downloadDirectory = backend.downloadDir
            d.accept()
            toast.show("Baixando " + d.downloadFileName + "…  (Ctrl+J)")
            const entry = { req: d, name: d.downloadFileName, url: d.url.toString(), time: Date.now(), t0: Date.now() }
            win.dlLive = win.dlLive.concat([entry])
            d.isFinishedChanged.connect(() => {
                if (!d.isFinished) return
                win.dlLive = win.dlLive.filter(e => e !== entry)
                if (d.state === WebEngineDownloadRequest.DownloadCompleted) {
                    backend.addDownload(d.downloadFileName, d.downloadDirectory, entry.url)
                    backend.downloaded(d.downloadFileName, d.downloadDirectory)
                }
            })
        })
        p.presentNotification.connect(n => n.show())
        backend.attachProfile(p)
        return p
    }
    function profileOfSpace(sp) {
        if (!sp || !sp.separate || !sp.pid) return profile
        const name = "orbe-navegador-" + sp.pid
        if (!profiles[name]) {
            const proto2 = protoComp.createObject(win, { storageName: name })
            profiles[name] = setupProfile(proto2.instance())
        }
        return profiles[name]
    }
    function spaceOfUid(uid) {
        if (typeof uid === "string") return null
        for (const sp of spaces) if (sp.tabs.some(t => t.uid === uid)) return sp
        return null
    }
    Component.onCompleted: {
        profile = setupProfile(proto.instance())
        const s = JSON.parse(backend.loadSession())
        spaces = s.spaces.map(sp => {
            const ids = {}
            const tabs = (sp.tabs || []).map(x => {
                const uid = uidSeq++
                if (x.kind === "folder") ids[x.id] = uid
                return Object.assign({}, x, { uid: uid })
            })
            for (const x of tabs) {
                x.folder = x.folder !== "" && x.folder !== undefined && ids[x.folder] !== undefined ? ids[x.folder] : ""
                x.zone = x.zone || "open"
                delete x.id
                if (x.kind === "folder") { x.name = x.name || "Grupo"; if (x.icon === undefined) x.icon = autoEmoji(x.name); continue }
                x.title = x.title || hostOf(x.url); x.icon = ""; x.loading = false
                x.seen = x.seen || Date.now(); x.home = x.zone === "pin" ? (x.home || x.url) : ""
                if (!x.grp) { delete x.grp; delete x.w }
                if (!x.label) delete x.label
            }
            return { name: sp.name, active: Math.max(0, sp.active || 0), tabs: tabs,
                     icon: sp.icon || "", color: sp.color || "", separate: !!sp.separate, pid: sp.pid || "", intensity: sp.intensity === undefined ? 1 : sp.intensity, pinCollapsed: !!sp.pinCollapsed }
        })
        for (const sp of spaces) {
            fixGroups(sp)
            if (!sp.tabs[sp.active] || isFolder(sp.tabs[sp.active])) {
                const o = flatTabs(buildRows(sp))
                sp.active = o.length ? o[0].i : 0
            }
        }
        cur = Math.min(s.current || 0, spaces.length - 1)
        if (startUrl) newTab(startUrl)
        else if (!curTab) newTab()
        else { commit(); touch(curTab); ensureView(curTab); ensureGroup(curTab) }
        if (backend.briefDueToday()) Qt.callLater(() => openSpecial("orbe:brief"))
    }

    // ---------- atalhos ----------
    Shortcut { sequence: win.keyOf("newtab"); onActivated: cmd.show(true) }
    Shortcut { sequences: [win.keyOf("address"), "Alt+D", "F6"]; onActivated: cmd.show(false) }
    Shortcut { sequence: win.keyOf("close"); onActivated: win.selected.length > 1 ? win.closeSelected() : win.closeCurrent() }
    Shortcut { sequence: win.keyOf("reopen"); onActivated: win.reopenClosed() }
    Shortcut { sequence: "Ctrl+Tab"; onActivated: switcher.start(1) }
    Shortcut { sequence: "Ctrl+PgDown"; onActivated: win.cycle(1) }
    Shortcut { sequence: "Ctrl+Shift+Tab"; onActivated: switcher.start(-1) }
    Shortcut { sequence: "Ctrl+PgUp"; onActivated: win.cycle(-1) }
    Shortcut { sequence: win.keyOf("pinspace"); onActivated: if (win.curTab) (win.zoneOf(win.curTab) === "pin" ? win.unpinFromSpace(win.curTab.uid) : win.pinToSpace(win.curTab.uid)) }
    Shortcut { sequence: win.keyOf("archive"); onActivated: arch.show() }
    Shortcut { sequence: win.keyOf("capture"); onActivated: capture.start() }
    Shortcut { sequence: win.keyOf("boost"); onActivated: boostPanel.open ? (boostPanel.open = false) : boostPanel.show() }
    Shortcut { sequence: win.keyOf("downloads"); onActivated: lib.show(0) }
    Shortcut { sequence: win.keyOf("chat"); onActivated: askPanel.open ? (askPanel.open = false) : askPanel.show() }
    Shortcut { sequence: win.keyOf("focus"); onActivated: { win.focusMode = !win.focusMode; win.focusBarPeek = false; win.peek = false } }
    Shortcut { sequences: ["Ctrl+R", "F5"]; onActivated: { if (easelView.visible) win.easelTick++; else if (win.curView) win.curView.reload() } }
    // 14. Esc para de carregar (só quando nada mais está aberto)
    Shortcut {
        sequence: "Esc"
        enabled: win.curView !== null && win.curView.loading && !cmd.open && !win.peekOn && !capture.active && !lib.open && !settings.open && !switcher.open && !arch.open
        onActivated: { win.curView.stop(); toast.show("Carregamento parado") }
    }
    Shortcut { sequence: "Esc"; enabled: win.selected.length > 0 && !cmd.open && !(win.curView && win.curView.loading); onActivated: win.clearSelection() }
    // 25. mini player: espaço toca/pausa, setas pulam 5 s (com o mouse em cima)
    Shortcut { sequence: "Space"; enabled: miniHover.hovered && win.miniUid !== null; onActivated: win.togglePlay(win.miniUid) }
    Shortcut { sequence: "Left"; enabled: miniHover.hovered && win.miniUid !== null; onActivated: win.views[win.miniUid] && win.views[win.miniUid].runJavaScript("(function(){var v=document.querySelector('video.__orbeMini');if(v)v.currentTime=Math.max(0,v.currentTime-5)})()") }
    Shortcut { sequence: "Right"; enabled: miniHover.hovered && win.miniUid !== null; onActivated: win.views[win.miniUid] && win.views[win.miniUid].runJavaScript("(function(){var v=document.querySelector('video.__orbeMini');if(v)v.currentTime=v.currentTime+5})()") }
    Shortcut { sequence: "Ctrl+Shift+R"; onActivated: win.curView && win.curView.reloadAndBypassCache() }
    Shortcut { sequence: "Alt+Left"; onActivated: win.curView && win.curView.goBack() }
    Shortcut { sequence: "Alt+Right"; onActivated: win.curView && win.curView.goForward() }
    Shortcut { sequence: win.keyOf("find"); onActivated: { findBar.visible = true; findField.forceActiveFocus(); findField.selectAll() } }
    Shortcut { sequences: ["Ctrl+=", "Ctrl++"]; onActivated: win.zoomBy(0.1) }
    Shortcut { sequence: "Ctrl+-"; onActivated: win.zoomBy(-0.1) }
    Shortcut { sequence: "Ctrl+0"; onActivated: win.zoomBy(0) }
    Shortcut { sequences: ["F12", "Ctrl+Shift+I"]; onActivated: win.openDevTools() }
    Shortcut { sequence: "Ctrl+Alt+J"; onActivated: win.joinMeeting() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: win.askQuit() }
    Shortcut { sequences: ["Ctrl+B", win.keyOf("sidebar")]; onActivated: { win.sidebarOpen = !win.sidebarOpen; win.peek = false } }
    Shortcut { sequence: win.keyOf("pinfav"); onActivated: win.pinCurrent() }
    Shortcut { sequence: win.keyOf("copyurl"); onActivated: if (win.curItem && /^https?:/.test(win.curItem.url)) win.copyLink(win.curItem.url) }
    Shortcut { sequence: "F11"; onActivated: { win.fullscreen = !win.fullscreen; win.visibility = win.fullscreen ? Window.FullScreen : Window.Windowed } }
    Repeater {
        model: 9
        Item {
            required property int index
            Shortcut { sequence: "Ctrl+Alt+" + (index + 1); onActivated: win.switchSpace(index) }
        }
    }
    Repeater {
        model: 9
        Item {
            required property int index
            Shortcut { sequence: "Ctrl+" + (index + 1); onActivated: win.activateNth(index === 8 ? -1 : index) }
        }
    }
    TextEdit { id: clip; visible: false }
    TextEdit { id: clipRead; visible: false }

    // ================================================================ LATERAL (vidro)
    Rectangle {
        id: sidebar
        readonly property bool floating: !win.pageDocked            // por cima da página (aparecendo, ou abrindo/fechando)
        readonly property bool peeking: win.peek && !win.sidebarOpen  // aberta só pelo mouse na borda
        visible: win.reveal > 0.002
        layer.enabled: win.animating
        layer.smooth: true
        z: floating ? 40 : 0
        anchors { top: parent.top; bottom: parent.bottom }
        x: -(1 - win.reveal) * (win.sideW + 16)
        width: win.sideW
        opacity: Math.min(1, 0.2 + win.reveal) * (win.active ? 1 : 0.8)
        Behavior on opacity { NumberAnimation { duration: 200 } }
        DropArea {
            anchors.fill: parent
            onDropped: d => {
                if (d.hasUrls && d.urls.length) { for (const u of d.urls) win.newTab(u.toString(), true); toast.show(d.urls.length > 1 ? d.urls.length + " abas abertas" : "Aba aberta"); d.accept(); return }
                if (d.hasText && d.text.trim()) { win.newTab(backend.resolve(d.text.trim())); d.accept() }
            }
        }
        // aberta: vidro igual ao terminal (papel de parede nítido, escurecido);
        // por cima da página: a página atrás fica levemente desfocada + véu escuro
        color: "transparent"
        ShaderEffectSource {
            id: behind
            sourceItem: sidebar.floating && !win.animating ? pageArea : null
            sourceRect: Qt.rect(sidebar.x - pageArea.x, 0, sidebar.width, sidebar.height)
            live: true
            visible: false
        }
        MultiEffect {
            anchors.fill: parent
            visible: sidebar.floating && !win.animating
            source: behind
            autoPaddingEnabled: false
            blurEnabled: true
            blurMax: 20
            blur: 0.55
            saturation: -0.1
        }
        Rectangle {
            anchors.fill: parent
            visible: sidebar.floating
            color: Qt.rgba(0, 0, 0, win.animating ? 0.78 : 0.52)
        }
        Rectangle {   // fio à direita quando está por cima da página
            visible: sidebar.floating
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: 1; color: win.hl(0.14)
        }
        HoverHandler { id: sideHover }
        // cor do espaço: um degradê suave por cima do vidro
        Rectangle {
            anchors.fill: parent
            opacity: win.spaceTint ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 300 } }
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.alpha(win.spaceTint ? win.spaceTint[0] : "#000000", (win.light ? 0.10 : 0.34) * win.intensity); Behavior on color { ColorAnimation { duration: 350 } } }
                GradientStop { position: 1.0; color: Qt.alpha(win.spaceTint ? win.spaceTint[1] : "#000000", (win.light ? 0.05 : 0.16) * win.intensity); Behavior on color { ColorAnimation { duration: 350 } } }
            }
        }
        WheelHandler {
            target: null
            orientation: Qt.Horizontal
            acceptedDevices: PointerDevice.TouchPad | PointerDevice.Mouse
            onWheel: e => { const dx = e.pixelDelta.x !== 0 ? e.pixelDelta.x : e.angleDelta.x / 4; if (dx !== 0) win.swipe(dx) }
        }
        // some sozinha quando o mouse sai (a não ser que a barra de comando esteja aberta)
        Timer {
            interval: 350
            running: sidebar.peeking && !sideHover.hovered && !cmd.open
            onTriggered: win.peek = false
        }

        ColumnLayout {
            anchors { fill: parent; margins: 12 }
            spacing: 12
            // o conteúdo chega um pouco depois da lateral (efeito de líquido)
            transform: Translate { x: -(1 - win.reveal) * 22 }

            RowLayout {
                Layout.fillWidth: true
                spacing: 2
                Rectangle {
                    id: profBtn
                    width: 34; height: 28; radius: 8
                    color: profMa.containsMouse ? (win.light ? "#3a3a3c" : "#e5e5e7") : (win.light ? "#1c1c1e" : "#f2f2f2")
                    // pessoa desenhada (cabeça + ombros)
                    Rectangle { width: 9; height: 9; radius: 4.5; color: win.light ? "#ffffff" : "#1c1c1e"; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 6 } }
                    Rectangle { width: 16; height: 8; radius: 4; color: win.light ? "#ffffff" : "#1c1c1e"; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 } }
                    MouseArea {
                        id: profMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            ctx.renaming = false
                            ctx.items = [
                                { label: "Entrar com o Google", act: () => win.newTab("https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmyaccount.google.com%2F") },
                                { label: "Adicionar outra conta Google", act: () => win.newTab("https://accounts.google.com/AddSession?continue=https%3A%2F%2Fmyaccount.google.com%2F") },
                                { label: "Ver minha conta", act: () => win.newTab("https://myaccount.google.com/") },
                                { label: "Sair da conta Google", act: () => win.newTab("https://accounts.google.com/Logout") }
                            ].concat(win.spaces.map((sp, k) => ({ label: (k === win.cur ? "✓ " : "    ") + (sp.icon ? sp.icon + " " : "") + sp.name, act: () => win.switchSpace(k) })))
                             .concat([{ label: "Editar este espaço…", act: () => { settings.editSpace = win.cur; settings.show("espacos") } }])
                            ctx.place(profBtn, 0, profBtn.height + 4)
                            ctx.open()
                        }
                    }
                    ToolTip.visible: profMa.containsMouse; ToolTip.delay: 500; ToolTip.text: "Conta Google e espaços"
                }
                IconBtn { id: backBtn1; visible: !win.light; glyph: "‹"; big: true; fx: "left"; enabled: win.curView && win.curView.canGoBack; tip: "Voltar (Alt+←) · botão direito: histórico"; onClicked: win.curView.goBack(); onRightClicked: win.historyMenu(backBtn1, true) }
                IconBtn { id: fwdBtn1; visible: !win.light; glyph: "›"; big: true; fx: "right"; enabled: win.curView && win.curView.canGoForward; tip: "Avançar (Alt+→) · botão direito: histórico"; onClicked: win.curView.goForward(); onRightClicked: win.historyMenu(fwdBtn1, false) }
                IconBtn {
                    visible: !win.light
                    glyph: win.curView && win.curView.loading ? "×" : "↻"
                    fx: win.curView && win.curView.loading ? "" : "spin"
                    tip: win.curView && win.curView.loading ? "Parar" : "Recarregar (Ctrl+R)"
                    onClicked: win.curView && (win.curView.loading ? win.curView.stop() : win.curView.reload())
                }
                Item { Layout.fillWidth: true; visible: !win.light }
                Text {
                    visible: win.light
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    text: (win.space.icon ? win.space.icon + " " : "") + win.space.name
                    elide: Text.ElideRight
                    color: t.fg; font.family: win.ui; font.pixelSize: 14; font.weight: win.space.pinCollapsed ? Font.Bold : Font.DemiBold
                    MouseArea {
                        anchors.fill: parent; acceptedButtons: Qt.RightButton | Qt.LeftButton
                        onClicked: m => { if (m.button === Qt.RightButton) { settings.editSpace = win.cur; settings.show("espacos") } else win.togglePinned() }
                    }
                }
                IconBtn {
                    id: extBtn
                    small: true
                    visible: backend.extensions.some(e => e.enabled && e.popup)
                    glyph: "🧩"; tip: "Extensões"
                    onClicked: win.openExtensionMenu(extBtn)
                }
                IconBtn { small: true; glyph: "⚙"; tip: "Ajustes: conta Google, modo claro/escuro, bloqueio, sincronizar…"; onClicked: settings.show() }
                IconBtn {
                    glyph: sidebar.peeking ? "⇥" : "⇤"
                    tip: sidebar.peeking ? "Manter a lateral aberta (Ctrl+S)" : "Esconder a lateral (Ctrl+S)"
                    onClicked: { if (sidebar.peeking) { win.sidebarOpen = true; win.peek = false } else win.sidebarOpen = false }
                }
            }

            // endereço: só o site (estilo Arc); clicar abre a barra de comando no centro
            Rectangle {
                Layout.fillWidth: true
                height: 40; radius: 12
                color: addrMa.containsMouse ? win.hl(0.16) : win.hl(0.10)
                Behavior on color { ColorAnimation { duration: 120 } }
                Text {
                    id: lock
                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    readonly property bool insecure: win.curItem !== null && win.curItem.url.indexOf("http://") === 0 && !/^http:\/\/(localhost|127\.0\.0\.1)/.test(win.curItem.url)
                    text: insecure ? "⚠ Não seguro" : "⌕"
                    color: insecure ? "#ff9f0a" : t.fgDim; font.pixelSize: insecure ? 11 : 12; font.family: win.ui; font.weight: insecure ? Font.DemiBold : Font.Normal
                }
                Text {
                    anchors { left: lock.right; leftMargin: 8; right: shield.visible ? shield.left : parent.right; rightMargin: shield.visible ? 4 : 12; verticalCenter: parent.verticalCenter }
                    text: win.curItem && !win.isNewTab(win.curItem.url) ? win.hostOf(win.curItem.url) : "Buscar ou digitar endereço"
                    color: win.curItem && !win.isNewTab(win.curItem.url) ? t.fg : t.fgFaint
                    elide: Text.ElideRight
                    font.family: win.ui; font.pixelSize: 13; font.weight: Font.Medium
                }
                MouseArea { id: addrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.IBeamCursor; onClicked: cmd.show(false) }
                // escudo: quantos anúncios/rastreadores foram bloqueados neste site
                Rectangle {
                    id: shield
                    readonly property string host: win.curItem && /^https?:/.test(win.curItem.url) ? win.hostOf(win.curItem.url) : ""
                    property int count: 0
                    readonly property bool allowed: host !== "" && backend.adblockAllowed(host) && backend.adblock !== undefined
                    visible: host !== ""
                    anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    height: 26; radius: 8; width: shT.implicitWidth + 14
                    color: shMa.containsMouse ? win.hl(0.16) : "transparent"
                    Text {
                        id: shT
                        anchors.centerIn: parent
                        text: !backend.adblock || shield.allowed ? "🛡︎ off" : "🛡︎ " + shield.count
                        color: !backend.adblock || shield.allowed ? t.fgFaint : t.fgDim
                        font.family: win.ui; font.pixelSize: 11
                    }
                    Timer { interval: 1500; running: shield.visible && win.showing; repeat: true; triggeredOnStart: true; onTriggered: shield.count = backend.blockedOn(shield.host) }
                    MouseArea {
                        id: shMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const h = shield.host
                            ctx.renaming = false
                            ctx.items = [
                                { label: backend.adblockAllowed(h) ? "Bloquear anúncios em " + h : "Não bloquear em " + h, act: () => { backend.toggleAdblockSite(h); win.curView && win.curView.reload() } },
                                { label: backend.adblock ? "Desligar o bloqueio em todos os sites" : "Ligar o bloqueio de anúncios", act: () => { backend.setAdblock(!backend.adblock); win.curView && win.curView.reload() } },
                                { label: "Ajustes…", act: () => settings.show() }
                            ]
                            ctx.place(shield, 0, shield.height + 4)
                            ctx.open()
                        }
                    }
                    ToolTip.visible: shMa.containsMouse
                    ToolTip.delay: 500
                    ToolTip.text: shield.count + " anúncios e rastreadores bloqueados neste site"
                }
            }

            // abas fixas: se reorganizam em mais ou menos colunas conforme a largura
            Flow {
                id: pinFlow
                Layout.fillWidth: true
                readonly property int cols: Math.max(3, Math.floor((width + spacing) / (88 + spacing)))
                readonly property real cell: (width - (cols - 1) * spacing) / cols
                spacing: 8
                Repeater {
                    model: backend.pins
                    Rectangle {
                        id: pinCell
                        required property var modelData
                        required property int index
                        readonly property var ptab: win.pinTabs[modelData.url] || null
                        readonly property string host: win.hostOf(modelData.url)
                        readonly property bool on: win.activePin !== null && win.activePin.url === modelData.url
                        readonly property bool isCal: host === "calendar.google.com"
                        readonly property bool glow: isCal && win.calGlow
                        width: pinFlow.cell; height: isCal && win.calLabel ? 64 : 50; radius: 12
                        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        color: glow ? (win.light ? "#ffffff" : "#2a2a30") : on ? win.hl(0.30) : pinMa.containsMouse ? win.hl(0.18) : win.hl(0.10)
                        border.width: on ? 1 : 0; border.color: win.hl(0.35)
                        Behavior on color { ColorAnimation { duration: 120 } }
                        // brilho em degradê em volta (compromisso começando): halo suave + borda fina
                        Rectangle {
                            visible: pinCell.glow
                            anchors { fill: parent; margins: -6 }
                            radius: 18; z: -2
                            opacity: 0.28
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "#8fb4ff" }
                                GradientStop { position: 1.0; color: "#ffc8a0" }
                            }
                        }
                        Rectangle {      // dentro: branco com um toque de azul → pêssego
                            visible: pinCell.glow
                            anchors.fill: parent
                            radius: 12
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: win.light ? "#f6f9ff" : "#2b2e38" }
                                GradientStop { position: 1.0; color: win.light ? "#fff5ec" : "#352f2c" }
                            }
                        }
                        Rectangle {
                            visible: pinCell.glow
                            anchors { fill: parent; margins: -2 }
                            radius: 14; z: -1
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "#8fb4ff" }
                                GradientStop { position: 1.0; color: "#ffc8a0" }
                            }
                            SequentialAnimation on opacity { running: pinCell.glow; loops: Animation.Infinite; NumberAnimation { to: 0.55; duration: 1200 } NumberAnimation { to: 1; duration: 1200 } }
                        }
                        // Agenda: o ícone do Google Agenda desenhado, com o número do dia de hoje
                        Canvas {
                            id: calIcon
                            visible: pinCell.isCal
                            readonly property int sz: win.calLabel ? 26 : 22
                            anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: win.calLabel ? -10 : 0 }
                            width: sz; height: sz
                            property int day: win.nowTick.getDate()
                            onDayChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            onPaint: {
                                const g = getContext("2d"); g.reset()
                                const k = width / 24, a = 5.5 * k, b = 18.5 * k, w = width, r = 2.6 * k
                                // recorte arredondado do ícone inteiro
                                g.beginPath()
                                g.moveTo(r, 0); g.lineTo(w - r, 0); g.quadraticCurveTo(w, 0, w, r)
                                g.lineTo(w, w - r); g.quadraticCurveTo(w, w, w - r, w)
                                g.lineTo(r, w); g.quadraticCurveTo(0, w, 0, w - r)
                                g.lineTo(0, r); g.quadraticCurveTo(0, 0, r, 0)
                                g.closePath(); g.clip()
                                g.fillStyle = "#4285f4"; g.fillRect(0, 0, b, a); g.fillRect(0, a, a, b - a)   // azul: em cima e à esquerda
                                g.fillStyle = "#1967d2"; g.fillRect(b, 0, w - b, a)                             // canto de cima, azul escuro
                                g.fillStyle = "#fbbc04"; g.fillRect(b, a, w - b, b - a)                         // amarelo à direita
                                g.fillStyle = "#34a853"; g.fillRect(a, b, b - a, w - b)                         // verde embaixo
                                g.fillStyle = "#188038"; g.fillRect(0, b, a, w - b)                             // canto de baixo, verde escuro
                                g.fillStyle = "#ea4335"                                                          // dobra vermelha
                                g.beginPath(); g.moveTo(b, b); g.lineTo(w, b); g.lineTo(b, w); g.closePath(); g.fill()
                                g.fillStyle = "#ffffff"; g.fillRect(a, a, b - a, b - a)                         // folha branca
                                g.fillStyle = "#1a73e8"
                                g.font = "bold " + Math.round(8.6 * k) + "px sans-serif"
                                g.textAlign = "center"; g.textBaseline = "middle"
                                g.fillText(String(day), w / 2, w / 2 + 0.4 * k)
                            }
                        }
                        Rectangle {
                            visible: pinCell.isCal && win.calLabel !== ""
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 }
                            height: 20; radius: 10; width: calT.implicitWidth + 18
                            color: win.calJoin ? "#1a73e8" : (win.light ? Qt.rgba(0, 0, 0, 0.07) : win.hl(0.16))
                            Text { id: calT; anchors.centerIn: parent; text: win.calJoin ? "Entrar" : win.calLabel; color: win.calJoin ? "#ffffff" : (win.light ? "#2b2b2e" : t.fg); font.family: win.ui; font.pixelSize: 11; font.weight: Font.DemiBold }
                            MouseArea { anchors.fill: parent; anchors.margins: -4; enabled: win.calJoin; cursorShape: Qt.PointingHandCursor; onClicked: win.joinMeeting() }
                        }
                        Image {
                            id: pinIcon
                            anchors.centerIn: parent
                            width: 22; height: 22
                            readonly property string saved: backend.icons[pinCell.host] || ""
                            source: saved || (pinCell.ptab && pinCell.ptab.icon ? pinCell.ptab.icon : "")
                            sourceSize: Qt.size(44, 44)
                            smooth: true; mipmap: true
                            visible: status === Image.Ready && !pinCell.isCal
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            visible: !pinIcon.visible && !pinCell.isCal
                            width: 22; height: 22; radius: 7
                            color: pinCell.modelData.color
                            Text { anchors.centerIn: parent; text: pinCell.modelData.name.charAt(0).toUpperCase(); color: t.fg; font.family: win.ui; font.pixelSize: 12; font.weight: Font.Bold }
                        }
                        Rectangle {      // não lidos do Gmail
                            visible: pinCell.host === "mail.google.com" && win.gmailUnread > 0
                            anchors { right: parent.right; top: parent.top; margins: 5 }
                            height: 16; radius: 8; width: Math.max(16, gmT.implicitWidth + 8)
                            color: "#ea4335"
                            Text { id: gmT; anchors.centerIn: parent; text: win.gmailUnread > 99 ? "99+" : win.gmailUnread; color: "#ffffff"; font.family: win.ui; font.pixelSize: 10; font.weight: Font.Bold }
                        }
                        Text {      // tocando música: notinha pulando
                            id: noteT
                            visible: pinCell.ptab !== null && !!pinCell.ptab.audible
                            anchors { right: parent.right; top: parent.top; margins: 5 }
                            text: "♪"; color: t.fg; font.pixelSize: 13
                            SequentialAnimation on anchors.topMargin {
                                running: noteT.visible; loops: Animation.Infinite
                                NumberAnimation { to: 1; duration: 380; easing.type: Easing.OutQuad }
                                NumberAnimation { to: 6; duration: 380; easing.type: Easing.InQuad }
                            }
                        }
                        Rectangle {
                            visible: pinCell.ptab !== null && !pinCell.on
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 }
                            width: 4; height: 4; radius: 2
                            color: win.hl(0.7)
                        }
                        MouseArea {
                            id: pinMa
                            anchors.fill: parent
                            hoverEnabled: true
                            onContainsMouseChanged: containsMouse ? preview.want(pinCell.modelData, pinCell) : preview.leave()
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: m => {
                                if (m.button === Qt.RightButton) ctx.openPin(pinCell.index, pinCell)
                                else if (m.button === Qt.MiddleButton) win.newTab(pinCell.modelData.url, true)
                                else win.openPin(pinCell.modelData)
                            }
                        }
                        ToolTip.visible: pinMa.containsMouse && !preview.visible && win.hostOf(modelData.url) !== "mail.google.com" && win.hostOf(modelData.url) !== "calendar.google.com"
                        ToolTip.delay: 450
                        ToolTip.text: modelData.name + "  ·  botão direito: mais opções"
                    }
                }
                // bloco "+": fixa o site aberto
                Rectangle {
                    readonly property bool dropHi: win.dropTarget !== null && win.dropTarget.kind === "fav"
                    width: pinFlow.cell; height: 50; radius: 12
                    color: dropHi ? win.hl(0.30) : addMa.containsMouse ? win.hl(0.14) : "transparent"
                    border.width: 1; border.color: dropHi ? t.fg : win.hl(addMa.containsMouse ? 0.30 : 0.16)
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Text { anchors.centerIn: parent; text: "+"; color: t.fgSoft; font.family: win.ui; font.pixelSize: 20 }
                    MouseArea { id: addMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.pinCurrent() }
                    ToolTip.visible: addMa.containsMouse
                    ToolTip.delay: 450
                    ToolTip.text: "Fixar o site aberto aqui (Ctrl+D)"
                }
            }

            Text {
                visible: !win.light
                text: (win.space.icon ? win.space.icon + "  " : "") + win.space.name.toUpperCase() + (win.space.pinCollapsed ? "   ·  fixas escondidas" : "")
                font.bold: !!win.space.pinCollapsed
                MouseArea {
                    anchors.fill: parent; acceptedButtons: Qt.RightButton | Qt.LeftButton; cursorShape: Qt.PointingHandCursor
                    onClicked: m => { if (m.button === Qt.RightButton) { settings.editSpace = win.cur; settings.show("espacos") } else win.togglePinned() }
                }
                leftPadding: 6; topPadding: 2
                transform: Translate { x: win.listShift }
                opacity: 1 - Math.abs(win.listShift) / 70
                color: t.fgFaint; font.family: win.ui; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 1.6
            }

            Rectangle {
                Layout.fillWidth: true
                visible: win.staleCount >= 10 && win.staleDismissed !== new Date().toDateString()
                height: 62; radius: 12
                color: win.hl(0.08)
                Text { x: 12; y: 9; width: parent.width - 40; text: win.staleCount + " abas paradas há mais de um dia"; elide: Text.ElideRight; color: t.fg; font.family: win.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
                Row {
                    x: 8; y: 30; spacing: 4
                    Btn { text: "✦ Arrumar"; onClicked: win.tidy() }
                    Btn { text: "↓ Limpar"; onClicked: win.clearOpen() }
                }
                IconBtn {
                    anchors { right: parent.right; top: parent.top; margins: 4 }
                    small: true; glyph: "×"; onClicked: win.staleDismissed = new Date().toDateString()
                }
            }

            // lista do espaço: fixas (com pastas) · linha · Nova aba · soltas.
            // As linhas só desenham; cliques, arrastar e menus ficam na área por cima (tabArea),
            // assim arrastar continua firme mesmo quando a lista se redesenha (título, carregando…)
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                transform: Translate { x: win.listShift }
                opacity: 1 - Math.abs(win.listShift) / 70

                ListView {
                    id: tabList
                    anchors.fill: parent
                    clip: true
                    spacing: 0
                    interactive: false
                    model: win.rows
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property string kind: modelData.kind
                        readonly property var it: modelData.x || null
                        readonly property bool hov: tabArea.hoverIdx === index && win.dragUid === null
                        readonly property bool sel: it !== null && win.selected.indexOf(it.uid) >= 0
                        readonly property bool on: (kind === "tab" && modelData.i === win.space.active && !win.activePin)
                                                   || (kind === "split" && !win.activePin && win.curTab !== null && win.curTab.grp === (it ? it.grp : null))
                        readonly property var segs: kind === "split" ? modelData.members : []
                        readonly property real segW: segs.length ? (width - 8) / segs.length : 0
                        // qual pedaço da linha dividida está sob o mouse (e se é o × dele)
                        function segAt(px) {
                            if (!segs.length) return null
                            const k = Math.max(0, Math.min(segs.length - 1, Math.floor((px - 4) / segW)))
                            const local = px - 4 - k * segW
                            return { uid: segs[k].x.uid, i: segs[k].i, x: segs[k].x, close: segW > 64 && local > segW - 24 }
                        }
                        readonly property bool pinned: it !== null && win.zoneOf(it) === "pin"
                        readonly property bool loaded: it !== null && !!win.views[it.uid]
                        readonly property bool dragged: it !== null && win.dragUid === it.uid
                        readonly property bool dropInto: win.dropTarget !== null && it !== null && ((win.dropTarget.kind === "into" && win.dropTarget.folder === it.uid) || (win.dropTarget.kind === "splitwith" && win.dropTarget.target === it.uid))
                        readonly property real indent: 12 + (modelData.depth || 0) * 18
                        property Item btnClose: kind === "folder" ? gClose : closeG
                        property Item btnSound: soundG
                        property Item btnHome: homeG
                        property Item btnTidy: tidyB
                        property Item btnClear: clearB
                        width: tabList.width
                        height: kind === "divider" ? 28 : kind === "folder" ? 36 : kind === "newtab" ? 36 : 38
                        opacity: dragged ? 0.35 : 1

                        Item {
                            anchors.fill: parent
                            clip: true
                            visible: !!row.modelData.box
                            readonly property string box: row.modelData.box || ""
                            Rectangle {
                                x: 0; width: parent.width
                                y: parent.box === "first" || parent.box === "only" ? 0 : -14
                                height: parent.height + (parent.box === "first" || parent.box === "only" ? 0 : 14) + (parent.box === "last" || parent.box === "only" ? 0 : 14)
                                radius: 12
                                readonly property string bc: row.modelData.bc || ""
                                color: bc && bc !== "cinza" ? Qt.alpha(win.groupColor(bc), win.light ? 0.13 : 0.16) : (win.light ? Qt.rgba(0, 0, 0, 0.045) : win.hl(0.05))
                            }
                        }
                        Rectangle {
                            anchors { fill: parent; topMargin: 1; bottomMargin: 1; leftMargin: row.modelData.box ? 4 : 0; rightMargin: row.modelData.box ? 4 : 0 }
                            radius: 10
                            visible: row.kind !== "divider" && row.kind !== "split"
                            color: row.on ? (win.light ? "#ffffff" : win.hl(0.24)) : row.sel ? Qt.alpha(t.blue, 0.22) : row.dropInto ? win.hl(0.16) : row.hov && row.kind !== "folder" ? win.hl(0.10) : "transparent"
                            border.width: row.dropInto ? 1 : 0
                            border.color: win.hl(0.45)
                        }

                        // ---- aba
                        Rectangle {   // barrinha: abas na mesma tela dividida
                            visible: row.kind === "tab" && row.it !== null && !!row.it.grp
                            x: 2; width: 3; radius: 1.5
                            anchors { top: parent.top; bottom: parent.bottom; topMargin: 6; bottomMargin: 6 }
                            color: win.curTab && row.it && win.curTab.grp === row.it.grp ? t.fg : win.hl(0.4)
                        }
                        Item {
                            anchors.fill: parent
                            visible: row.kind === "tab"
                            Item {
                                id: fav
                                anchors { left: parent.left; leftMargin: row.indent; verticalCenter: parent.verticalCenter }
                                width: 16; height: 16
                                opacity: (row.pinned && !row.loaded) || (row.it && row.it.asleep) ? 0.55 : 1
                                readonly property string saved: row.it && row.it.url ? (backend.icons[win.hostOf(row.it.url)] || "") : ""
                                Image {
                                    id: favImg
                                    anchors.fill: parent
                                    source: row.kind === "tab" && row.it ? (row.it.icon || fav.saved) : ""
                                    sourceSize: Qt.size(32, 32)
                                    visible: status === Image.Ready && !(row.it && row.it.loading)
                                }
                                Rectangle {
                                    anchors.fill: parent; radius: 4
                                    visible: !favImg.visible && !(row.it && row.it.loading)
                                    color: row.it && win.isNewTab(row.it.url) ? win.hl(0.3) : t.blue
                                }
                                Rectangle {
                                    anchors.fill: parent; radius: 8
                                    visible: row.it !== null && !!row.it.loading
                                    color: "transparent"; border.width: 2; border.color: t.fgDim
                                    RotationAnimation on rotation { running: row.it !== null && !!row.it.loading; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                                    Rectangle { width: 6; height: 6; radius: 3; color: t.fg; anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: -2 } }
                                }
                            }
                            Text {
                                anchors { left: fav.right; leftMargin: 10; right: soundG.visible ? soundG.left : closeG.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                                text: row.it ? win.displayTitle(row.it) : ""
                                elide: Text.ElideRight
                                color: row.on ? t.fg : row.pinned && !row.loaded ? t.fgDim : t.fgSoft
                                font.family: win.ui; font.pixelSize: 13; font.weight: row.on ? Font.DemiBold : Font.Normal
                            }
                            Rectangle {      // aba fixa fora do endereço fixado: clique volta (a página atual abre numa aba nova)
                                id: homeG
                                anchors { right: soundG.visible ? soundG.left : closeG.left; rightMargin: 2; verticalCenter: parent.verticalCenter }
                                visible: row.pinned && row.it !== null && !!row.it.home && row.it.url !== row.it.home
                                width: 22; height: 22; radius: 6
                                color: tabArea.hoverIdx === row.index && tabArea.hoverBtn === "home" ? win.hl(0.16) : "transparent"
                                Text { anchors.centerIn: parent; text: "↩"; color: t.fgDim; font.pixelSize: 12 }
                            }
                            Rectangle {
                                id: soundG
                                anchors { right: closeG.left; rightMargin: 2; verticalCenter: parent.verticalCenter }
                                visible: row.it !== null && (!!row.it.audible || !!row.it.muted)
                                width: 24; height: 24; radius: 7
                                color: tabArea.hoverIdx === row.index && tabArea.hoverBtn === "sound" ? win.hl(0.16) : "transparent"
                                Text { anchors.centerIn: parent; text: row.it && row.it.muted ? "🔇" : "🔊"; font.pixelSize: 12; opacity: 0.9 }
                            }
                            Rectangle {
                                id: closeG
                                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                visible: (row.hov || row.on) && (!row.pinned || row.loaded)
                                width: 24; height: 24; radius: 7
                                color: tabArea.hoverIdx === row.index && tabArea.hoverBtn === "close" ? win.hl(0.16) : "transparent"
                                Text { anchors.centerIn: parent; text: row.pinned ? "–" : "×"; color: t.fgSoft; font.family: win.ui; font.pixelSize: 14 }
                            }
                        }

                        // ---- tela dividida: abas lado a lado numa pílula só
                        Rectangle {
                            visible: row.kind === "split"
                            anchors { fill: parent; topMargin: 1; bottomMargin: 1 }
                            radius: 10
                            color: row.on ? win.hl(0.12) : row.hov ? win.hl(0.08) : win.hl(0.04)
                            border.width: 1; border.color: Qt.rgba(1, 1, 1, row.on ? 0.22 : 0.10)
                            Repeater {
                                model: row.segs
                                Rectangle {
                                    id: seg
                                    required property var modelData
                                    required property int index
                                    readonly property var st: modelData.x
                                    readonly property bool act: !win.activePin && modelData.i === win.space.active
                                    readonly property bool shov: row.hov && tabArea.hoverSeg === st.uid
                                    x: 3 + index * row.segW; y: 3
                                    width: row.segW - 2; height: parent.height - 6
                                    radius: 8
                                    color: act ? win.hl(0.26) : shov ? win.hl(0.12) : "transparent"
                                    Rectangle {   // divisória entre os pedaços
                                        visible: seg.index > 0 && !seg.act && !(row.segs[seg.index - 1] && row.segs[seg.index - 1].i === win.space.active)
                                        x: -2; anchors.verticalCenter: parent.verticalCenter
                                        width: 1; height: parent.height - 12
                                        color: win.hl(0.18)
                                    }
                                    Image {
                                        id: segIc
                                        anchors { left: parent.left; leftMargin: row.segW < 52 ? (parent.width - 16) / 2 : 8; verticalCenter: parent.verticalCenter }
                                        width: 16; height: 16
                                        sourceSize: Qt.size(32, 32)
                                        source: seg.st.icon || (backend.icons[win.hostOf(seg.st.url)] || "")
                                        visible: status === Image.Ready
                                    }
                                    Rectangle {
                                        anchors.fill: segIc; radius: 4
                                        visible: !segIc.visible
                                        color: win.isNewTab(seg.st.url) ? win.hl(0.3) : t.blue
                                    }
                                    Text {
                                        visible: row.segW >= 52
                                        anchors { left: segIc.right; leftMargin: 7; right: segX.visible ? segX.left : parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                        text: win.displayTitle(seg.st)
                                        elide: Text.ElideRight
                                        color: seg.act ? t.fg : t.fgSoft
                                        font.family: win.ui; font.pixelSize: 12; font.weight: seg.act ? Font.DemiBold : Font.Normal
                                    }
                                    Text {
                                        id: segX
                                        visible: seg.shov && row.segW > 64
                                        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                        text: "×"
                                        color: tabArea.hoverBtn === "segclose" ? t.fg : t.fgDim
                                        font.family: win.ui; font.pixelSize: 14
                                    }
                                }
                            }
                        }

                        // ---- grupo (pasta), no jeito do Dia: emoji, nome (na cor do grupo), ⌄ logo depois; × com o mouse
                        Item {
                            anchors.fill: parent
                            visible: row.kind === "folder"
                            readonly property bool tinted: row.it !== null && !!row.it.color && row.it.color !== "cinza"
                            readonly property color grpColor: tinted ? win.groupColor(row.it.color) : t.fg
                            Text {
                                id: gIcon
                                anchors { left: parent.left; leftMargin: row.indent; verticalCenter: parent.verticalCenter }
                                width: 18; horizontalAlignment: Text.AlignHCenter
                                text: row.it && row.it.icon ? row.it.icon : "▤"
                                color: parent.tinted ? parent.grpColor : t.fgDim
                                font.pixelSize: row.it && row.it.icon ? 16 : 13
                            }
                            Text {
                                id: gName
                                anchors { left: gIcon.right; leftMargin: 9; verticalCenter: parent.verticalCenter }
                                width: Math.min(implicitWidth, parent.width - row.indent - 76)
                                text: row.kind === "folder" && row.it ? (row.it.name || "") : ""
                                elide: Text.ElideRight
                                color: parent.grpColor; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold
                            }
                            Text {
                                anchors { left: gName.right; leftMargin: 5; verticalCenter: parent.verticalCenter; verticalCenterOffset: row.it && row.it.open ? 0 : -1 }
                                text: "›"
                                rotation: row.it && row.it.open ? 90 : 0
                                Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                color: parent.tinted ? Qt.alpha(parent.grpColor, 0.7) : t.fgFaint; font.family: win.ui; font.pixelSize: 14
                            }
                            Rectangle {     // × do grupo (fecha as abas abertas dele)
                                id: gClose
                                visible: row.hov
                                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                width: 22; height: 22; radius: 6
                                color: tabArea.hoverIdx === row.index && tabArea.hoverBtn === "close" ? win.hl(0.16) : "transparent"
                                Text { anchors.centerIn: parent; text: "×"; color: t.fgDim; font.family: win.ui; font.pixelSize: 14 }
                            }
                        }

                        // ---- linha entre fixas e soltas
                        Item {
                            anchors.fill: parent
                            visible: row.kind === "divider"
                            Text {      // abas fixas escondidas
                                anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                                visible: !!row.modelData.collapsed && win.dragUid === null
                                text: row.modelData.hidden + (row.modelData.hidden === 1 ? " aba fixa escondida" : " abas fixas escondidas")
                                color: t.fgFaint; font.family: win.ui; font.pixelSize: 11
                            }
                            Text {
                                anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                                visible: win.dragUid !== null && row.modelData.pinned === 0
                                text: "solte acima da linha para fixar"
                                color: t.fgFaint; font.family: win.ui; font.pixelSize: 11
                            }
                            Rectangle {
                                anchors { left: parent.left; leftMargin: 8; right: pills.visible ? pills.left : parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                visible: !(win.dragUid !== null && row.modelData.pinned === 0) && !row.modelData.collapsed
                                height: 1; color: win.hl(0.16)
                            }
                            Row {
                                id: pills
                                anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                                spacing: 4
                                visible: row.hov || win.tidying
                                Rectangle {
                                    id: tidyB
                                    height: 22; radius: 11; width: tidyT.implicitWidth + 16
                                    color: tabArea.hoverIdx === row.index && tabArea.hoverBtn === "tidy" ? win.hl(0.18) : win.hl(0.08)
                                    Text { id: tidyT; anchors.centerIn: parent; text: win.tidying ? "Arrumando…" : "✦ Arrumar"; color: t.fgSoft; font.family: win.ui; font.pixelSize: 11; font.weight: Font.Medium }
                                }
                                Rectangle {
                                    id: clearB
                                    visible: !win.tidying
                                    height: 22; radius: 11; width: clearT.implicitWidth + 16
                                    color: tabArea.hoverIdx === row.index && tabArea.hoverBtn === "clear" ? win.hl(0.18) : win.hl(0.08)
                                    Text { id: clearT; anchors.centerIn: parent; text: "↓ Limpar"; color: t.fgSoft; font.family: win.ui; font.pixelSize: 11; font.weight: Font.Medium }
                                }
                            }
                        }

                        // ---- nova aba
                        Text {
                            visible: row.kind === "newtab"
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            text: "+   Nova aba"; color: t.fgDim; font.family: win.ui; font.pixelSize: 13
                        }
                    }
                }

                // linha que mostra onde a aba vai cair
                Rectangle {
                    z: 3
                    visible: win.dropTarget !== null && win.dropTarget.kind === "slot"
                    x: win.dropTarget && win.dropTarget.kind === "slot" ? win.dropTarget.lineX : 0
                    y: win.dropTarget && win.dropTarget.kind === "slot" ? win.dropTarget.lineY - 1 : 0
                    width: parent.width - x - 6; height: 2; radius: 1
                    color: t.fg
                    Rectangle { x: -3; y: -2; width: 6; height: 6; radius: 3; color: t.fg }
                }

                MouseArea {
                    id: tabArea
                    anchors.fill: parent
                    z: 2
                    hoverEnabled: true
                    preventStealing: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    property int hoverIdx: -1
                    property string hoverBtn: ""
                    property var hoverSeg: null
                    property var pressSeg: null
                    function segAtRow(idx, mx, my) {
                        const d = tabList.itemAtIndex(idx)
                        if (!d || d.kind !== "split") return null
                        return d.segAt(d.mapFromItem(tabArea, mx, my).x)
                    }
                    property int pressIdx: -1
                    property real pressX: 0
                    property real pressY: 0
                    property bool dragging: false
                    property real lastY: 0

                    function rowAt(y) {
                        const p = tabList.contentItem.mapFromItem(tabArea, 20, y)
                        return tabList.indexAt(p.x, p.y)
                    }
                    function hit(item, mx, my) {
                        if (!item || !item.visible) return false
                        const p = item.mapFromItem(tabArea, mx, my)
                        return p.x >= 0 && p.y >= 0 && p.x <= item.width && p.y <= item.height
                    }
                    function btnAt(idx, mx, my) {
                        const d = tabList.itemAtIndex(idx)
                        if (!d) return ""
                        if (hit(d.btnHome, mx, my)) return "home"
                        if (hit(d.btnClose, mx, my)) return "close"
                        if (hit(d.btnSound, mx, my)) return "sound"
                        if (hit(d.btnTidy, mx, my)) return "tidy"
                        if (hit(d.btnClear, mx, my)) return "clear"
                        return ""
                    }
                    function contains(item, mx, my) {
                        if (!item || !item.visible) return false
                        const p = item.mapFromItem(tabArea, mx, my)
                        return p.x >= 0 && p.y >= 0 && p.x <= item.width && p.y <= item.height
                    }
                    function startDrag(idx) {
                        const r = win.rows[idx]
                        if (!r || (r.kind !== "tab" && r.kind !== "folder" && r.kind !== "split")) return
                        // numa linha dividida, arrasta o pedaço em que você clicou (e ele sai da divisão)
                        const x = r.kind === "split" && pressSeg ? pressSeg.x : r.x
                        dragging = true
                        ghost.title = r.kind === "folder" ? x.name : win.displayTitle(x)
                        ghost.icon = r.kind === "folder" ? "" : (x.icon || "")
                        ghost.folder = r.kind === "folder"
                        win.dragUid = x.uid
                    }
                    function updateDrag(mx, my) {
                        const wp = tabArea.mapToItem(win.contentItem, mx, my)
                        ghost.x = wp.x + 14; ghost.y = wp.y - 16
                        lastY = my
                        const dragged = win.tabOf(win.dragUid)
                        // atalhos do topo
                        if (!win.isFolder(dragged) && contains(pinFlow, mx, my)) { win.dropTarget = { kind: "fav" }; return }
                        // página: divide a tela com a aba atual
                        if (!win.isFolder(dragged) && win.curTab && !win.activePin && win.curTab.uid !== win.dragUid
                            && contains(pageArea, mx, my)) { win.dropTarget = { kind: "split" }; return }
                        // botões de espaço
                        for (let k = 0; k < spaceRep.count; k++) {
                            const b = spaceRep.itemAt(k)
                            if (k !== win.cur && contains(b, mx, my)) { win.dropTarget = { kind: "space", k: k }; return }
                        }
                        if (my < -40 || my > height + 40) { win.dropTarget = null; return }
                        const rows = win.rows
                        let idx = rowAt(Math.max(1, Math.min(my, height - 1)))
                        let slot
                        if (idx < 0) slot = my <= 0 ? 0 : rows.length
                        else {
                            const d = tabList.itemAtIndex(idx)
                            const f = d ? d.mapFromItem(tabArea, mx, my).y / d.height : 0.5
                            const r = rows[idx]
                            // soltar no meio de outra aba: divide a tela com ela (metade esquerda/direita escolhe o lado)
                            if ((r.kind === "tab" || r.kind === "split") && f > 0.3 && f < 0.7 && r.x.uid !== win.dragUid && !win.isFolder(dragged)) {
                                const d2 = tabList.itemAtIndex(idx)
                                const side = d2 && d2.mapFromItem(tabArea, mx, my).x < d2.width / 2 ? "left" : "right"
                                win.dropTarget = { kind: "splitwith", target: r.x.uid, side: side }
                                return
                            }
                            if (r.kind === "folder" && f > 0.28 && f < 0.72 && r.x.uid !== win.dragUid
                                && !win.isInside(win.space, r.x.uid, win.dragUid)) {
                                win.dropTarget = { kind: "into", folder: r.x.uid, zone: win.zoneOf(r.x) }
                                return
                            }
                            slot = f < 0.5 ? idx : idx + 1
                        }
                        // onde cai: antes da linha "slot"
                        let t
                        if (slot >= rows.length) t = { zone: "open", folder: "", before: null }
                        else {
                            const r = rows[slot]
                            if (r.kind === "divider" || r.kind === "newtab") t = { zone: "pin", folder: "", before: null }
                            else t = { zone: win.zoneOf(r.x), folder: r.x.folder || "", before: r.x.uid }
                        }
                        // posição da linha guia
                        let lineY = 0, lineX = 10
                        const ref = tabList.itemAtIndex(Math.min(slot, rows.length - 1))
                        if (ref) {
                            const p = ref.mapToItem(tabArea, 0, 0)
                            lineY = slot < rows.length ? p.y : p.y + ref.height
                            if (rows[Math.min(slot, rows.length - 1)].kind === "newtab" && slot < rows.length) {
                                const dv = tabList.itemAtIndex(slot - 1)
                                if (dv) lineY = dv.mapToItem(tabArea, 0, 0).y + 2
                            }
                            const rr = rows[Math.min(slot, rows.length - 1)]
                            lineX = 10 + ((slot < rows.length && rr.depth) ? rr.depth * 16 : 0)
                        }
                        win.dropTarget = Object.assign({ kind: "slot", lineY: lineY, lineX: lineX }, t)
                    }
                    function finishDrag() {
                        const uid = win.dragUid, t = win.dropTarget
                        dragging = false
                        win.dragUid = null
                        win.dropTarget = null
                        if (uid === null || !t) return
                        Qt.callLater(() => {
                            const dx = win.tabOf(uid)
                            if (dx && dx.grp && t.kind !== "split" && t.kind !== "splitwith") win.unsplit(uid)
                            if (t.kind === "fav") win.favFromTab(uid)
                            else if (t.kind === "split") { if (win.curTab) win.splitWith(uid, win.curTab.uid) }
                            else if (t.kind === "splitwith") {
                                win.splitWith(uid, t.target)
                                if (t.side === "left") { const tg = win.tabOf(t.target); if (tg) win.moveItem(uid, win.zoneOf(tg), tg.folder || "", t.target) }
                            }
                            else if (t.kind === "space") win.moveToSpace(uid, t.k)
                            else if (t.kind === "into") win.moveItem(uid, t.zone, t.folder, null)
                            else win.moveItem(uid, t.zone, t.folder, t.before)
                        })
                    }

                    onPressed: m => { pressIdx = rowAt(m.y); pressSeg = pressIdx >= 0 ? segAtRow(pressIdx, m.x, m.y) : null; pressX = m.x; pressY = m.y; dragging = false }
                    onPositionChanged: m => {
                        if (pressed && (m.buttons & Qt.LeftButton) && !dragging && pressIdx >= 0
                            && Math.abs(m.x - pressX) + Math.abs(m.y - pressY) > 7) startDrag(pressIdx)
                        if (dragging) { updateDrag(m.x, m.y); return }
                        hoverIdx = rowAt(m.y)
                        const sg = hoverIdx >= 0 ? segAtRow(hoverIdx, m.x, m.y) : null
                        hoverSeg = sg ? sg.uid : null
                        hoverBtn = sg ? (sg.close ? "segclose" : "") : hoverIdx >= 0 ? btnAt(hoverIdx, m.x, m.y) : ""
                    }
                    onExited: if (!dragging) { hoverIdx = -1; hoverBtn = ""; hoverSeg = null }
                    onCanceled: { dragging = false; win.dragUid = null; win.dropTarget = null }
                    onReleased: m => {
                        if (dragging) { finishDrag(); return }
                        const idx = rowAt(m.y)
                        if (idx < 0 || idx !== pressIdx) return
                        const r = win.rows[idx]
                        if (r.kind === "split") {
                            const sg = segAtRow(idx, m.x, m.y)
                            if (!sg) return
                            if (m.modifiers & Qt.AltModifier) { win.unsplit(sg.uid); toast.show("Separada da tela dividida"); return }
                            if (m.button === Qt.RightButton) ctx.openTab(sg.uid, tabArea, m.x, m.y)
                            else if (m.button === Qt.MiddleButton || sg.close) win.closeTab(sg.i)
                            else win.activate(sg.i)
                            return
                        }
                        if (m.button === Qt.RightButton) {
                            if (r.kind === "tab" && win.selected.length > 1 && win.selected.indexOf(r.x.uid) >= 0) ctx.openSelection(tabArea, m.x, m.y)
                            else if (r.kind === "tab") ctx.openTab(r.x.uid, tabArea, m.x, m.y)
                            else if (r.kind === "folder") ctx.openFolder(r.x.uid, tabArea, m.x, m.y)
                            else ctx.openDivider(tabArea, m.x, m.y)
                            return
                        }
                        if (r.kind === "newtab") { if (m.button === Qt.LeftButton) cmd.show(true); return }
                        if (r.kind === "divider") {
                            const b = btnAt(idx, m.x, m.y)
                            if (b === "tidy" && !win.tidying) win.tidy()
                            else if (b === "clear") win.clearOpen()
                            return
                        }
                        if (r.kind === "folder") {
                            if (btnAt(idx, m.x, m.y) === "close") win.closeGroupTabs(r.x.uid)
                            else win.toggleFolder(r.x.uid)
                            return
                        }
                        if (m.button === Qt.MiddleButton) { win.closeTab(r.i); return }
                        if (m.modifiers & Qt.ControlModifier) { win.toggleSelect(r.x.uid); return }
                        if (m.modifiers & Qt.ShiftModifier) { win.rangeSelect(r.x.uid); return }
                        if (m.modifiers & Qt.AltModifier) { win.altClick(r, r.x.uid); return }
                        if (win.selected.length) win.clearSelection()
                        const b = btnAt(idx, m.x, m.y)
                        if (b === "home") win.resetPinnedKeep(r.x.uid)
                        else if (b === "close") win.closeTab(r.i)
                        else if (b === "sound") win.toggleMute(r.x.uid)
                        else win.activate(r.i)
                    }
                    onDoubleClicked: m => {
                        const idx = rowAt(m.y)
                        const r = win.rows[idx]
                        if (!r && m.button === Qt.LeftButton) { cmd.show(true); return }      // dois cliques no vazio: nova aba
                        if (!r || m.button !== Qt.LeftButton) return
                        if (r.kind === "tab") { ctx.items = []; ctx.place(tabArea, m.x, m.y); ctx.open(); ctx.startRename(win.displayTitle(r.x), n => win.renameTab(r.x.uid, n)) }
                        else if (r.kind === "folder") { win.toggleFolder(r.x.uid); ctx.items = []; ctx.place(tabArea, m.x, m.y); ctx.open(); ctx.startRename(r.x.name, n => win.renameFolder(r.x.uid, n)) }
                    }
                    onWheel: w => {
                        const hx = w.pixelDelta.x !== 0 ? w.pixelDelta.x : w.angleDelta.x / 4
                        const vy = w.pixelDelta.y !== 0 ? w.pixelDelta.y : w.angleDelta.y / 4
                        if (Math.abs(hx) > Math.abs(vy)) { win.swipe(hx); return }
                        const max = tabList.originY + tabList.contentHeight - tabList.height
                        if (max <= tabList.originY) return
                        const d = w.pixelDelta.y !== 0 ? w.pixelDelta.y : w.angleDelta.y / 120 * 60
                        tabList.contentY = Math.max(tabList.originY, Math.min(max, tabList.contentY - d))
                    }
                    // rola sozinha quando você arrasta perto da borda
                    Timer {
                        interval: 30; repeat: true
                        running: tabArea.dragging && (tabArea.lastY < 28 || tabArea.lastY > tabArea.height - 28)
                        onTriggered: {
                            const max = tabList.originY + tabList.contentHeight - tabList.height
                            if (max <= tabList.originY) return
                            const d = tabArea.lastY < 28 ? -8 : 8
                            tabList.contentY = Math.max(tabList.originY, Math.min(max, tabList.contentY + d))
                        }
                    }
                }
            }

            // downloads em andamento: tamanho, tempo restante, cancelar
            Repeater {
                model: win.dlLive
                Rectangle {
                    id: dlc
                    required property var modelData
                    Layout.fillWidth: true
                    height: 50; radius: 12
                    color: win.hl(0.08)
                    readonly property real rec: modelData.req.receivedBytes
                    readonly property real tot: modelData.req.totalBytes
                    property real tick: 0
                    Timer { interval: 1000; running: true; repeat: true; onTriggered: dlc.tick++ }
                    readonly property string timeLeft: { tick; const secs = (Date.now() - modelData.t0) / 1000; if (tot <= 0 || rec <= 0 || secs < 1) return ""; const r = (tot - rec) / (rec / secs); return r < 60 ? Math.ceil(r) + " s" : Math.ceil(r / 60) + " min" }
                    Column {
                        anchors { left: parent.left; leftMargin: 12; right: dlX.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        spacing: 4
                        Text { width: parent.width; text: "⤓ " + dlc.modelData.name; elide: Text.ElideMiddle; color: t.fg; font.family: win.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
                        Rectangle {
                            width: parent.width; height: 4; radius: 2; color: win.hl(0.14)
                            Rectangle { height: parent.height; radius: 2; color: t.blue; width: dlc.tot > 0 ? parent.width * dlc.rec / dlc.tot : parent.width * 0.15 }
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: lib.size(dlc.rec) + (dlc.tot > 0 ? " de " + lib.size(dlc.tot) : "") + (dlc.timeLeft ? " · faltam " + dlc.timeLeft : "")
                            color: t.fgFaint; font.family: win.ui; font.pixelSize: 10
                        }
                    }
                    IconBtn {
                        id: dlX
                        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        small: true; glyph: "×"; tip: "Cancelar"
                        onClicked: dlc.modelData.req.cancel()
                    }
                }
            }
            // mídia tocando em outras abas: tocar/pausar, silenciar, ir para a aba
            Column {
                Layout.fillWidth: true
                spacing: 6
                visible: win.mediaTabs.length > 0
                Repeater {
                    model: win.mediaTabs
                    Rectangle {
                        id: mcard
                        required property var modelData
                        width: parent.width; height: 48; radius: 12
                        color: mHover.hovered ? win.hl(0.16) : win.hl(0.10)
                        border.width: 1; border.color: win.hl(0.10)
                        HoverHandler { id: mHover }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.goToUid(mcard.modelData.uid) }
                        Image {
                            id: mIc
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            width: 18; height: 18
                            source: mcard.modelData.icon || (backend.icons[win.hostOf(mcard.modelData.url)] || "")
                            sourceSize: Qt.size(36, 36)
                        }
                        Column {
                            anchors { left: mIc.right; leftMargin: 10; right: mBtns.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            Item {
                                width: parent.width; height: mqT.implicitHeight; clip: true
                                Text {
                                    id: mqT
                                    text: mcard.modelData.title || ""
                                    color: t.fg; font.family: win.ui; font.pixelSize: 12; font.weight: Font.DemiBold
                                    readonly property real over: implicitWidth - parent.width
                                    SequentialAnimation on x {
                                        running: mqT.over > 0 && mcard.visible
                                        loops: Animation.Infinite
                                        PauseAnimation { duration: 1500 }
                                        NumberAnimation { to: -mqT.over - 12; duration: Math.max(1500, mqT.over * 40); easing.type: Easing.InOutSine }
                                        PauseAnimation { duration: 1200 }
                                        NumberAnimation { to: 0; duration: 600; easing.type: Easing.OutCubic }
                                    }
                                }
                            }
                            Text { width: parent.width; text: (mcard.modelData.audible ? "tocando · " : "pausado · ") + win.hostOf(mcard.modelData.url); elide: Text.ElideRight; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                        }
                        Row {
                            id: mBtns
                            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            IconBtn { small: true; glyph: mcard.modelData.audible ? "❚❚" : "▶"; tip: mcard.modelData.audible ? "Pausar" : "Tocar"; onClicked: win.togglePlay(mcard.modelData.uid) }
                            IconBtn { small: true; glyph: mcard.modelData.muted ? "🔇" : "🔊"; tip: mcard.modelData.muted ? "Ativar som" : "Silenciar"; onClicked: win.toggleMute(mcard.modelData.uid) }
                            IconBtn { small: true; glyph: "×"; tip: "Parar e esconder"; onClicked: win.dismissMedia(mcard.modelData.uid) }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                IconBtn {
                    glyph: "🗂"; tip: "Biblioteca: downloads, capturas, quadros, notas, boosts"
                    onClicked: lib.show(win.dlLive.length ? 0 : undefined)
                    Rectangle {
                        visible: win.dlLive.length > 0
                        anchors { right: parent.right; top: parent.top; margins: 3 }
                        width: 8; height: 8; radius: 4; color: t.blue
                        SequentialAnimation on opacity { running: win.dlLive.length > 0; loops: Animation.Infinite; NumberAnimation { to: 0.3; duration: 600 } NumberAnimation { to: 1; duration: 600 } }
                    }
                }
                Item { Layout.fillWidth: true }
                Repeater {
                    id: spaceRep
                    model: win.spaces
                    Item {
                        required property var modelData
                        required property int index
                        readonly property bool on: index === win.cur
                        readonly property bool dropHi: win.dropTarget !== null && win.dropTarget.kind === "space" && win.dropTarget.k === index
                        Layout.preferredWidth: 26; Layout.preferredHeight: 30
                        readonly property var tint: win.spaceColors[modelData.color] || null
                        // ícone do espaço (ou a inicial numa bolinha com a cor dele); o atual fica destacado
                        Rectangle {
                            anchors.centerIn: parent
                            width: 30; height: 30; radius: 9
                            color: parent.dropHi ? win.hl(0.30) : "transparent"
                            border.width: 0
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Text {
                                anchors.centerIn: parent
                                visible: !!parent.parent.modelData.icon
                                text: parent.parent.modelData.icon || ""
                                font.pixelSize: 13
                                opacity: parent.parent.on || spMa.containsMouse ? 1 : 0.45
                                scale: spMa.pressed ? 0.88 : 1
                                Behavior on scale { NumberAnimation { duration: 90 } }
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                visible: !parent.parent.modelData.icon
                                width: 14; height: 14; radius: 7
                                color: parent.parent.tint ? parent.parent.tint[0] : win.hl(0.30)
                                opacity: parent.parent.on || spMa.containsMouse ? 1 : 0.45
                                Text { anchors.centerIn: parent; text: (parent.parent.parent.modelData.name || "?").charAt(0).toUpperCase(); color: "#ffffff"; font.family: win.ui; font.pixelSize: 8; font.weight: Font.Bold }
                            }
                            Rectangle {      // tracinho embaixo do espaço atual
                                visible: false
                                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 }
                                width: 10; height: 2; radius: 1
                                color: parent.parent.tint ? parent.parent.tint[0] : t.fg
                            }
                        }
                        MouseArea {
                            id: spMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: m => { if (m.button === Qt.RightButton) { settings.editSpace = index; settings.show("espacos") } else win.switchSpace(index) }
                            onDoubleClicked: { settings.editSpace = index; settings.show("espacos") }
                        }
                        Connections {
                            target: spMa
                            function onContainsMouseChanged() { if (spMa.containsMouse) spaceTip.showFor(index, spMa.parent); else spaceTip.hideSoon() }
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                IconBtn {
                    id: spacesMenuBtn
                    glyph: "⌄"; tip: "Espaços"
                    onClicked: {
                        ctx.renaming = false
                        ctx.items = win.spaces.map((sp, k) => ({ label: (k === win.cur ? "✓ " : "    ") + (sp.icon ? sp.icon + " " : "") + sp.name, act: () => win.switchSpace(k) }))
                            .concat([{ label: "Novo espaço", act: () => { const k = win.addSpace(); settings.editSpace = k; settings.show("espacos") } },
                                     { label: "Editar este espaço…", act: () => { settings.editSpace = win.cur; settings.show("espacos") } }])
                        ctx.place(spacesMenuBtn, 0, -win.spaces.length * 34 - 90)
                        ctx.open()
                    }
                }
            }
        }
    }

    // borda da lateral: arrastar muda a largura; até o fim esconde; dois cliques = padrão
    MouseArea {
        id: grip
        z: 15
        visible: sidebar.visible && win.sidebarOpen
        x: sidebar.x + sidebar.width - 4
        width: 9
        anchors { top: parent.top; bottom: parent.bottom }
        hoverEnabled: true
        cursorShape: Qt.SplitHCursor
        preventStealing: true
        property real startX: 0
        property real startW: 0
        property real rawW: 0
        onPressed: m => { startX = mapToItem(null, m.x, 0).x; startW = win.sideW; rawW = startW }
        onPositionChanged: m => {
            if (!pressed) return
            rawW = startW + mapToItem(null, m.x, 0).x - startX
            win.sideW = Math.max(150, Math.min(520, rawW))
        }
        onReleased: {
            if (rawW < 110) { win.sidebarOpen = false; win.peek = false; win.sideW = startW }
            backend.setSidebarWidth(win.sideW)
        }
        onDoubleClicked: { win.sideW = 270; backend.setSidebarWidth(270) }
        Rectangle {
            anchors { top: parent.top; bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
            width: grip.pressed ? 2 : 1
            color: grip.pressed ? win.hl(0.45) : grip.containsMouse ? win.hl(0.25) : win.hl(0.08)
        }
    }

    // borda esquerda: com a lateral escondida, passar o mouse aqui faz ela aparecer por cima
    Item {
        z: 45
        visible: !win.sidebarOpen && !win.peek && !win.fullscreen
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: 6
        HoverHandler {
            onHoveredChanged: hovered ? peekDelay.restart() : peekDelay.stop()
        }
        Timer { id: peekDelay; interval: 120; onTriggered: win.peek = true }
    }

    // ================================================================ PÁGINA
    Item {
        id: pageArea
        anchors {
            left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom
            leftMargin: (win.pageDocked && win.docking ? win.sideW : 0) + (win.light && !(win.pageDocked && win.docking) && !win.focusMode ? 8 : 0)
            topMargin: win.stripH + win.barH + (win.light && !win.focusMode && !win.fullscreen ? 8 : 0)
            rightMargin: win.light && !win.focusMode && !win.fullscreen ? 8 : 0
            bottomMargin: win.light && !win.focusMode && !win.fullscreen ? 8 : 0
        }
        Rectangle {
            z: 5
            anchors { left: parent.left; top: parent.top }
            height: 2
            visible: win.curView && win.curView.loading
            width: parent.width * ((win.curView ? win.curView.loadProgress : 0) / 100)
            color: t.blue
            Behavior on width { NumberAnimation { duration: 200 } }
        }
        // ---- Brief da manhã (orbe:brief): página de revista com o dia
        Rectangle {
            id: briefPage
            anchors.fill: parent
            z: 3
            visible: win.curItem !== null && win.curItem.url === "orbe:brief"
            color: win.light ? "#fbfaf6" : win.pageBg
            property var b: null
            property bool loading: false
            onVisibleChanged: if (visible && !b && !loading) { loading = true; backend.morningBrief(false) }
            Connections {
                target: backend
                function onBriefReady(text) { briefPage.loading = false; try { briefPage.b = JSON.parse(text) } catch (e) {} }
            }
            readonly property string serif: Qt.fontFamilies().indexOf("DM Serif Display") >= 0 ? "DM Serif Display" : "Noto Serif"
            readonly property color ink: win.light ? "#1d1b16" : "#f2efe6"
            readonly property color soft: win.light ? "#5f5a4e" : "#c9c3b4"
            readonly property var meses: ["JAN", "FEV", "MAR", "ABR", "MAI", "JUN", "JUL", "AGO", "SET", "OUT", "NOV", "DEZ"]
            property var now: new Date()
            Timer { interval: 30000; running: briefPage.visible; repeat: true; onTriggered: briefPage.now = new Date() }
            Flickable {
                id: briefFlick
                anchors.fill: parent
                contentHeight: briefCol.implicitHeight + 120
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Column {
                    id: briefCol
                    width: Math.min(820, briefFlick.width - 160)
                    x: (briefFlick.width - width) / 2
                    y: 50
                    spacing: 22
                    // capa: papel de parede + título grande serifado; data e hora na vertical dos lados
                    Item {
                        width: parent.width; height: Math.round(width * 0.42)
                        Text {
                            text: ("0" + briefPage.now.getDate()).slice(-2) + " " + briefPage.meses[briefPage.now.getMonth()] + " " + briefPage.now.getFullYear()
                            rotation: -90
                            x: -height - 26 - (width - height) / 2; y: parent.height / 2 - height / 2
                            color: briefPage.ink; font.family: briefPage.serif; font.italic: true; font.pixelSize: 30
                        }
                        Text {
                            text: Qt.formatTime(briefPage.now, "hh:mm")
                            rotation: 90
                            x: parent.width + 26 - (width - height) / 2; y: parent.height / 2 - height / 2
                            color: briefPage.ink; font.family: briefPage.serif; font.italic: true; font.pixelSize: 30
                        }
                        Image {
                            id: cover
                            anchors.fill: parent
                            source: backend.wallpaper
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 1600
                        }
                        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.14) }
                        Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.10) }
                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 60
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: briefPage.b && briefPage.b.titulo ? briefPage.b.titulo : "O Brief de hoje"
                            color: "#f8e27a"; style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.35)
                            font.family: briefPage.serif; font.pixelSize: Math.round(parent.width * 0.095); lineHeight: 0.9
                        }
                    }
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap
                        text: briefPage.loading ? "✦ Lendo a sua agenda, o Gmail e as conversas…" : briefPage.b ? (briefPage.b.erro ? "⚠ " + briefPage.b.erro : (briefPage.b.abertura || "")) : ""
                        color: briefPage.soft; font.family: "Noto Serif"; font.italic: true; font.pixelSize: 15; lineHeight: 1.3
                    }
                    // para fazer hoje
                    Rectangle {
                        visible: briefPage.b !== null && (briefPage.b.afazeres || []).length > 0
                        width: parent.width; height: todoCol.implicitHeight + 40
                        radius: 14
                        color: win.light ? "#f3f0e8" : win.hl(0.05)
                        Column {
                            id: todoCol
                            x: 24; y: 20; width: parent.width - 48
                            spacing: 14
                            Text { text: "Para fazer hoje"; color: briefPage.ink; font.family: briefPage.serif; font.italic: true; font.pixelSize: 24 }
                            Repeater {
                                model: briefPage.b ? (briefPage.b.afazeres || []) : []
                                Row {
                                    required property var modelData
                                    required property int index
                                    property bool done: !!modelData.feito
                                    spacing: 14
                                    width: todoCol.width
                                    Rectangle {
                                        width: 20; height: 20; radius: 10
                                        color: parent.done ? "#30d158" : "transparent"
                                        border.width: parent.done ? 0 : 2; border.color: briefPage.soft
                                        Text { anchors.centerIn: parent; visible: parent.parent.done; text: "✓"; color: "#ffffff"; font.pixelSize: 12; font.weight: Font.Bold }
                                        MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: { parent.parent.done = !parent.parent.done; backend.briefCheck(parent.parent.index, parent.parent.done) } }
                                    }
                                    Column {
                                        width: parent.width - 34
                                        Text { width: parent.width; wrapMode: Text.WordWrap; text: modelData.titulo; color: briefPage.ink; opacity: parent.parent.done ? 0.45 : 1; font.strikeout: parent.parent.done; font.family: win.ui; font.pixelSize: 15; font.weight: Font.DemiBold }
                                        Text { width: parent.width; wrapMode: Text.WordWrap; text: modelData.detalhe + (modelData.fonte ? "  ·  " + modelData.fonte : ""); color: briefPage.soft; font.family: win.ui; font.pixelSize: 13 }
                                    }
                                }
                            }
                        }
                    }
                    // novidades
                    Column {
                        visible: briefPage.b !== null && (briefPage.b.novidades || []).length > 0
                        width: parent.width; spacing: 12
                        Text { text: "Novidades"; color: briefPage.ink; font.family: briefPage.serif; font.italic: true; font.pixelSize: 24 }
                        Repeater {
                            model: briefPage.b ? (briefPage.b.novidades || []) : []
                            Row {
                                required property var modelData
                                spacing: 14; width: parent.width
                                Rectangle { width: 3; height: nvCol.implicitHeight; radius: 1.5; color: "#e8a830" }
                                Column {
                                    id: nvCol
                                    width: parent.width - 17
                                    Text { width: parent.width; wrapMode: Text.WordWrap; text: modelData.titulo; color: briefPage.ink; font.family: win.ui; font.pixelSize: 15; font.weight: Font.DemiBold }
                                    Text { width: parent.width; wrapMode: Text.WordWrap; text: modelData.detalhe; color: briefPage.soft; font.family: win.ui; font.pixelSize: 13 }
                                }
                            }
                        }
                    }
                    // empurrão do dia, com o selo amarelo
                    Rectangle {
                        visible: briefPage.b !== null && !!briefPage.b.empurrao
                        width: parent.width; height: Math.max(130, pushCol.implicitHeight + 40)
                        radius: 14
                        color: win.light ? "#f3f0e8" : win.hl(0.05)
                        Text { x: 24; y: 22; text: "Empurrão do dia"; color: briefPage.ink; font.family: briefPage.serif; font.italic: true; font.pixelSize: 22 }
                        Rectangle {
                            x: 30; y: 62; width: 66; height: 66; radius: 33; rotation: -12
                            color: "#f8e27a"
                            Text { anchors.centerIn: parent; text: "Vamos\nlá →"; horizontalAlignment: Text.AlignHCenter; color: "#5a4a10"; font.family: briefPage.serif; font.italic: true; font.pixelSize: 14 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.openChatTab("", "Me ajude a fazer isto agora: " + briefPage.b.empurrao.titulo + ". " + (briefPage.b.empurrao.texto || "")) }
                        }
                        Column {
                            id: pushCol
                            x: parent.width * 0.36; y: 22; width: parent.width * 0.6
                            spacing: 6
                            Text { width: parent.width; wrapMode: Text.WordWrap; text: briefPage.b && briefPage.b.empurrao ? briefPage.b.empurrao.titulo : ""; color: briefPage.ink; font.family: win.ui; font.pixelSize: 15; font.weight: Font.DemiBold }
                            Text { width: parent.width; wrapMode: Text.WordWrap; text: briefPage.b && briefPage.b.empurrao ? (briefPage.b.empurrao.texto || "") : ""; color: briefPage.soft; font.family: win.ui; font.pixelSize: 13 }
                        }
                    }
                    Row {
                        spacing: 10
                        visible: briefPage.b !== null
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: briefPage.b && briefPage.b.fontes ? ("Feito com " + briefPage.b.fontes.emails + " e-mails e " + briefPage.b.fontes.eventos + " eventos · " + Qt.formatTime(new Date(briefPage.b.made || 0), "hh:mm")) : ""
                            color: briefPage.soft; font.family: win.ui; font.pixelSize: 11
                        }
                        Btn { text: "↻ Refazer"; onClicked: { briefPage.loading = true; briefPage.b = null; backend.morningBrief(true) } }
                    }
                }
            }
        }
        // ---- página de conversa (orbe:chat:<id>)
        Rectangle {
            id: chatPage
            property alias pane: chatPagePane
            anchors.fill: parent
            z: 3
            visible: win.curItem !== null && win.curItem.url.indexOf("orbe:chat:") === 0
            color: win.light ? win.card : win.pageBg
            readonly property string urlId: visible ? win.curItem.url.slice(10) : ""
            onUrlIdChanged: if (visible) { chatPagePane.cid = urlId === "novo" ? "" : urlId; if (urlId === "novo") chatPagePane.reset(); chatPagePane.focusInput() }
            ChatPane {
                id: chatPagePane
                anchors.fill: parent
                wide: true
                onCidChanged: {
                    const x = win.curItem
                    if (cid && chatPage.visible && x && x.url === "orbe:chat:novo") { x.url = "orbe:chat:" + cid; x.title = chat.title || "Chat"; win.commit() }
                }
            }
        }
        // ---- página de nota (orbe:nota:<id>)
        Rectangle {
            id: noteView
            anchors.fill: parent
            z: 3
            visible: win.curItem !== null && win.curItem.url.indexOf("orbe:nota:") === 0
            color: win.pageBg
            property string nid: visible ? win.curItem.url.slice(10) : ""
            property bool loading: false
            onNidChanged: load()
            function load() {
                if (!nid) return
                loading = true
                const n = backend.notes.find(x => x.id === nid)
                noteTitle.text = n ? n.title : ""
                noteBody.text = n ? n.text : ""
                loading = false
                if (!noteTitle.text) noteTitle.forceActiveFocus(); else noteBody.forceActiveFocus()
            }
            function changed() { if (!loading && nid) noteSave.restart() }
            Timer {
                id: noteSave; interval: 500
                onTriggered: {
                    backend.saveNote(noteView.nid, noteTitle.text, noteBody.text)
                    const ti = noteTitle.text || noteBody.text.split("\n")[0] || "Nota"
                    for (const s of win.spaces) for (const x of s.tabs) if (x.url === "orbe:nota:" + noteView.nid) x.title = ti.slice(0, 60)
                    win.commit()
                }
            }
            Flickable {
                id: noteFlick
                anchors.fill: parent
                contentHeight: noteCol.implicitHeight + 120
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Column {
                    id: noteCol
                    width: Math.min(760, noteFlick.width - 80)
                    x: (noteFlick.width - width) / 2
                    y: 60
                    spacing: 14
                    TextField {
                        id: noteTitle
                        width: parent.width
                        background: null
                        color: t.fg; font.family: win.ui; font.pixelSize: 30; font.weight: Font.Bold
                        placeholderText: "Título"
                        placeholderTextColor: win.hl(0.3)
                        onTextChanged: noteView.changed()
                        Keys.onReturnPressed: noteBody.forceActiveFocus()
                    }
                    TextArea {
                        id: noteBody
                        width: parent.width
                        background: null
                        wrapMode: TextArea.Wrap
                        color: t.fgSoft; font.family: win.ui; font.pixelSize: 16
                        selectByMouse: true
                        placeholderText: "Escreva aqui…"
                        placeholderTextColor: win.hl(0.3)
                        onTextChanged: noteView.changed()
                    }
                }
            }
            Text {
                anchors { right: parent.right; bottom: parent.bottom; margins: 16 }
                text: "Salva sozinha · Biblioteca → Notas"
                color: win.hl(0.35); font.family: win.ui; font.pixelSize: 11
            }
        }

        // ---- página de quadro (orbe:quadro:<id>): notas, imagens, recortes ao vivo e desenho
        Rectangle {
            id: easelView
            anchors.fill: parent
            z: 3
            visible: win.curItem !== null && win.curItem.url.indexOf("orbe:quadro:") === 0
            color: win.pageBg
            property string eid: visible ? win.curItem.url.slice(12) : ""
            property var doc: ({ name: "", items: [] })
            property bool pen: false
            property string penColor: "#ffffff"
            property var curStroke: null
            onEidChanged: load()
            function load() {
                if (!eid) return
                const e = backend.easels.find(x => x.id === eid)
                doc = e ? JSON.parse(JSON.stringify(e)) : { name: "", items: [] }
                easelName.text = doc.name || ""
                strokes.requestPaint()
            }
            // o quadro mudou por fora (ex.: captura nova): recarrega se não estou editando
            Connections {
                target: backend
                function onEaselsChanged() {
                    if (!easelView.visible || easelSave.running) return
                    const e = backend.easels.find(x => x.id === easelView.eid)
                    if (e && e.items.length !== easelView.doc.items.length) easelView.load()
                }
            }
            function save() { easelSave.restart() }
            function refresh() { doc = Object.assign({}, doc, { items: doc.items.slice() }); save() }
            Timer {
                id: easelSave; interval: 500
                onTriggered: {
                    backend.saveEasel(easelView.eid, JSON.stringify(easelView.doc))
                    for (const s of win.spaces) for (const x of s.tabs) if (x.url === "orbe:quadro:" + easelView.eid) x.title = easelView.doc.name || "Quadro"
                    win.commit()
                }
            }
            function addNote() {
                const c = easelFlick.contentX + easelFlick.width / 2 - 110, d = easelFlick.contentY + easelFlick.height / 2 - 80
                doc.items.push({ kind: "note", x: c, y: d, w: 220, h: 160, text: "", color: "#f7d154" })
                refresh()
            }
            // barra de ferramentas
            Row {
                id: easelBar
                z: 5
                anchors { left: parent.left; top: parent.top; margins: 14 }
                spacing: 8
                TextField {
                    id: easelName
                    width: 220; height: 34
                    color: t.fg; font.family: win.ui; font.pixelSize: 15; font.weight: Font.DemiBold
                    leftPadding: 10
                    placeholderText: "Nome do quadro"
                    placeholderTextColor: win.hl(0.35)
                    background: Rectangle { radius: 9; color: Qt.rgba(1, 1, 1, easelName.activeFocus ? 0.10 : 0.05) }
                    onTextEdited: { easelView.doc.name = text; easelView.save() }
                }
                Btn { text: "+ Nota"; onClicked: easelView.addNote() }
                Btn { text: easelView.pen ? "✎ Desenhando" : "✎ Desenhar"; primary: easelView.pen; onClicked: easelView.pen = !easelView.pen }
                Repeater {
                    model: easelView.pen ? ["#ffffff", "#f7d154", "#ff6b61", "#5b8cff", "#30d158"] : []
                    Rectangle {
                        required property string modelData
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22; height: 22; radius: 11; color: modelData
                        border.width: easelView.penColor === modelData ? 3 : 1
                        border.color: easelView.penColor === modelData ? "#000000" : win.hl(0.3)
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: easelView.penColor = modelData }
                    }
                }
                Btn {
                    text: "Desfazer traço"
                    visible: easelView.pen
                    onClicked: {
                        for (let i = easelView.doc.items.length - 1; i >= 0; i--)
                            if (easelView.doc.items[i].kind === "stroke") { easelView.doc.items.splice(i, 1); break }
                        easelView.refresh(); strokes.requestPaint()
                    }
                }
            }
            Text {
                z: 5
                anchors { right: parent.right; top: parent.top; margins: 20 }
                text: "Capture uma área de um site (Ctrl+Shift+S) e escolha “Pôr num quadro”"
                color: win.hl(0.35); font.family: win.ui; font.pixelSize: 11
            }
            Flickable {
                id: easelFlick
                anchors { fill: parent; topMargin: 60 }
                contentWidth: 3200; contentHeight: 2200
                clip: true
                interactive: !easelView.pen
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
                // pontinhos de fundo
                Canvas {
                    width: 3200; height: 2200
                    onPaint: {
                        const g = getContext("2d")
                        g.fillStyle = "rgba(255,255,255,0.08)"
                        for (let x = 20; x < width; x += 32) for (let y = 20; y < height; y += 32) g.fillRect(x, y, 2, 2)
                    }
                }
                Repeater {
                    model: easelView.doc.items
                    Item {
                        id: card
                        required property var modelData
                        required property int index
                        visible: modelData.kind !== "stroke"
                        x: modelData.x || 0; y: modelData.y || 0
                        width: modelData.w || 220; height: modelData.h || 160
                        property int tick: 0
                        HoverHandler { id: cardHover }
                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            color: card.modelData.kind === "note" ? (card.modelData.color || "#f7d154") : "#1c1c22"
                            border.width: 1; border.color: Qt.rgba(1, 1, 1, cardHover.hovered ? 0.35 : 0.12)
                        }
                        // nota
                        TextArea {
                            visible: card.modelData.kind === "note"
                            anchors { fill: parent; margins: 6; topMargin: 18 }
                            background: null
                            wrapMode: TextArea.Wrap
                            color: "#1a1a1a"; font.family: win.ui; font.pixelSize: 14
                            placeholderText: "Escreva…"
                            placeholderTextColor: Qt.rgba(0, 0, 0, 0.35)
                            text: card.modelData.text || ""
                            onTextChanged: if (activeFocus) { easelView.doc.items[card.index].text = text; easelView.save() }
                        }
                        // imagem
                        Image {
                            visible: card.modelData.kind === "image"
                            anchors { fill: parent; margins: 6 }
                            fillMode: Image.PreserveAspectFit
                            source: card.modelData.kind === "image" ? card.modelData.src : ""
                            asynchronous: true
                        }
                        // recorte ao vivo: o site de verdade, rolado e cortado na área capturada
                        Loader {
                            active: card.modelData.kind === "clip"
                            anchors { fill: parent; margins: 6 }
                            sourceComponent: Item {
                                clip: true
                                Item {
                                    width: card.modelData.cw; height: card.modelData.ch
                                    scale: parent.width / card.modelData.cw
                                    transformOrigin: Item.TopLeft
                                    clip: true
                                    WebEngineView {
                                        id: clipView
                                        x: -card.modelData.cx; y: -card.modelData.cy
                                        width: card.modelData.vw; height: card.modelData.vh
                                        profile: win.profile
                                        url: card.modelData.url
                                        onLoadingChanged: r => {
                                            if (r.status === WebEngineLoadingInfo.LoadSucceededStatus)
                                                clipView.runJavaScript("setTimeout(function(){scrollTo(" + card.modelData.sx + "," + card.modelData.sy + ")},400)")
                                        }
                                    }
                                    Timer { interval: 5 * 60 * 1000; running: true; repeat: true; onTriggered: clipView.reload() }
                                    Connections { target: card; function onTickChanged() { clipView.reload() } }
                                    Connections { target: win; function onEaselTickChanged() { clipView.reload() } }
                                }
                            }
                        }
                        // arrastar (pela borda de cima / pelo cartão), redimensionar, apagar
                        MouseArea {
                            anchors { left: parent.left; right: parent.right; top: parent.top }
                            height: card.modelData.kind === "note" ? 18 : parent.height
                            enabled: !easelView.pen
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            drag.target: card
                            drag.threshold: 3
                            onReleased: { easelView.doc.items[card.index].x = card.x; easelView.doc.items[card.index].y = card.y; easelView.save() }
                            onDoubleClicked: if (card.modelData.kind === "clip") win.newTab(card.modelData.url)
                        }
                        Rectangle {
                            visible: cardHover.hovered && !easelView.pen
                            anchors { right: parent.right; bottom: parent.bottom }
                            width: 16; height: 16; radius: 4
                            color: win.hl(0.5)
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.SizeFDiagCursor
                                preventStealing: true
                                property real sx: 0
                                property real sy: 0
                                property real sw: 0
                                property real sh: 0
                                onPressed: m => { const p = mapToItem(easelFlick.contentItem, m.x, m.y); sx = p.x; sy = p.y; sw = card.width; sh = card.height }
                                onPositionChanged: m => {
                                    if (!pressed) return
                                    const p = mapToItem(easelFlick.contentItem, m.x, m.y)
                                    card.width = Math.max(80, sw + p.x - sx)
                                    card.height = card.modelData.kind === "note" ? Math.max(60, sh + p.y - sy) : card.width * sh / sw
                                }
                                onReleased: { easelView.doc.items[card.index].w = card.width; easelView.doc.items[card.index].h = card.height; easelView.save() }
                            }
                        }
                        Row {
                            visible: cardHover.hovered && !easelView.pen
                            anchors { right: parent.right; top: parent.top; margins: 2 }
                            IconBtn { small: true; glyph: "↻"; visible: card.modelData.kind === "clip"; tip: "Atualizar"; onClicked: card.tick++ }
                            IconBtn { small: true; glyph: "×"; tip: "Tirar do quadro"; onClicked: { easelView.doc.items.splice(card.index, 1); easelView.refresh() } }
                        }
                    }
                }
                // desenho à mão
                Canvas {
                    id: strokes
                    width: 3200; height: 2200
                    z: 4
                    onPaint: {
                        const g = getContext("2d")
                        g.clearRect(0, 0, width, height)
                        g.lineCap = "round"; g.lineJoin = "round"; g.lineWidth = 3
                        const all = easelView.doc.items.filter(i => i.kind === "stroke")
                        if (easelView.curStroke) all.push(easelView.curStroke)
                        for (const st of all) {
                            const p = st.pts
                            if (!p || p.length < 4) continue
                            g.strokeStyle = st.color
                            g.beginPath(); g.moveTo(p[0], p[1])
                            for (let i = 2; i < p.length; i += 2) g.lineTo(p[i], p[i + 1])
                            g.stroke()
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: easelView.pen
                        cursorShape: Qt.CrossCursor
                        preventStealing: true
                        onPressed: m => { easelView.curStroke = { kind: "stroke", color: easelView.penColor, pts: [Math.round(m.x), Math.round(m.y)] } }
                        onPositionChanged: m => { if (easelView.curStroke) { easelView.curStroke.pts.push(Math.round(m.x), Math.round(m.y)); strokes.requestPaint() } }
                        onReleased: { if (easelView.curStroke) { easelView.doc.items.push(easelView.curStroke); easelView.curStroke = null; easelView.refresh(); strokes.requestPaint() } }
                    }
                }
            }
        }

        Repeater {
            model: win.light && win.barH > 0 ? [0, 1] : []
            Canvas {
                required property int modelData
                z: 9
                width: 10; height: 10
                x: modelData === 0 ? 0 : pageArea.width - 10
                y: pageArea.height - 10
                property color bg: win.paper
                onBgChanged: requestPaint()
                onPaint: {
                    const g = getContext("2d")
                    g.reset()
                    g.fillStyle = bg
                    g.beginPath()
                    if (modelData === 0) { g.moveTo(0, 0); g.arc(10, 0, 10, Math.PI, Math.PI / 2, true); g.lineTo(0, 10) }
                    else { g.moveTo(10, 0); g.arc(0, 0, 10, 0, Math.PI / 2, false); g.lineTo(10, 10) }
                    g.closePath(); g.fill()
                }
            }
        }
        Rectangle {
            id: crashCard
            z: 8
            anchors.fill: parent
            visible: win.curItem !== null && !!win.curItem.crashed
            color: win.pageBg
            Column {
                anchors.centerIn: parent
                spacing: 12
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "☹"; color: t.fgDim; font.pixelSize: 44 }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "A página travou"; color: t.fg; font.family: win.ui; font.pixelSize: 18; font.weight: Font.DemiBold }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: win.curItem ? win.hostOf(win.curItem.url) : ""; color: t.fgFaint; font.family: win.ui; font.pixelSize: 12 }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    Btn { text: "Recarregar"; primary: true; onClicked: win.reviveTab(win.curItem) }
                    Btn { text: "Fechar aba"; onClicked: win.closeCurrent() }
                }
            }
        }
        // tela dividida: moldura na tela ativa e divisórias arrastáveis
        Rectangle {
            z: 4
            readonly property var p: win.panes ? win.panes.map[win.panes.focus] : null
            visible: p !== null && p !== undefined
            x: p && !p.v ? Math.round(p.x * parent.width) + (p.i > 0 ? 3 : 0) : 0
            y: p && p.v ? Math.round(p.x * parent.height) + (p.i > 0 ? 3 : 0) : 0
            width: p && !p.v ? Math.round(p.w * parent.width) - (p.i > 0 ? 3 : 0) - (p.i < p.n - 1 ? 3 : 0) : parent.width
            height: p && p.v ? Math.round(p.w * parent.height) - (p.i > 0 ? 3 : 0) - (p.i < p.n - 1 ? 3 : 0) : parent.height
            color: "transparent"
            border.width: 2; border.color: win.hl(0.45)
        }
        Repeater {
            model: win.panes ? win.panes.list.length - 1 : 0
            MouseArea {
                id: divider
                required property int index
                readonly property var p: win.panes ? win.panes.map[win.panes.list[index + 1]] : null
                z: 6
                readonly property bool vert: p !== null && p !== undefined && !!p.v
                x: vert ? 0 : (p ? Math.round(p.x * pageArea.width) - 5 : 0)
                y: vert ? (p ? Math.round(p.x * pageArea.height) - 5 : 0) : 0
                width: vert ? pageArea.width : 10; height: vert ? 10 : pageArea.height
                hoverEnabled: true
                preventStealing: true
                cursorShape: vert ? Qt.SplitVCursor : Qt.SplitHCursor
                onPositionChanged: m => { if (pressed) win.resizePanes(index, vert ? mapToItem(pageArea, 0, m.y).y / pageArea.height : mapToItem(pageArea, m.x, 0).x / pageArea.width) }
                Rectangle {
                    anchors.centerIn: parent
                    width: divider.vert ? 44 : 4; height: divider.vert ? 4 : 44; radius: 2
                    color: divider.pressed || divider.containsMouse ? win.hl(0.8) : win.hl(0.35)
                }
            }
        }
        // arrastar uma aba da lateral para cá divide a tela
        Rectangle {
            z: 7
            visible: win.dropTarget !== null && win.dropTarget.kind === "split"
            anchors { top: parent.top; bottom: parent.bottom; right: parent.right; margins: 10 }
            width: parent.width / 2 - 15
            radius: 14
            color: win.hl(0.14)
            border.width: 2; border.color: win.hl(0.7)
            Text { anchors.centerIn: parent; text: "Soltar para dividir a tela"; color: t.fg; font.family: win.ui; font.pixelSize: 15; font.weight: Font.DemiBold }
        }
    }

    Component {
        id: viewComp
        WebEngineView {
            id: view
            property var tabUid: -1
            // tela dividida: cada aba do grupo ocupa a sua fatia (com 3 px de folga de cada lado)
            readonly property var pane: win.panes && parent === pageArea ? (win.panes.map[tabUid] || null) : null
            readonly property real g1: pane && pane.i > 0 ? 3 : 0
            readonly property real g2: pane && pane.i < pane.n - 1 ? 3 : 0
            x: pane && !pane.v ? Math.round(pane.x * parent.width) + g1 : 0
            y: pane && pane.v ? Math.round(pane.x * parent.height) + g1 : 0
            width: pane && !pane.v ? Math.round(pane.w * parent.width) - g1 - g2 : parent.width
            height: pane && pane.v ? Math.round(pane.w * parent.height) - g1 - g2 : parent.height
            profile: win.profile
            visible: (win.curItem !== null && win.curItem.uid === tabUid) || win.miniUid === tabUid || pane !== null || tabUid === "peek"
            // aba dormindo: acorda quando volta a aparecer
            onVisibleChanged: if (visible) {
                if (lifecycleState !== WebEngineView.LifecycleState.Active) lifecycleState = WebEngineView.LifecycleState.Active
                const x = tab(); if (x && x.asleep) { x.asleep = false; win.commit() }
            }
            // clicar numa das telas divididas faz dela a aba ativa
            onActiveFocusChanged: {
                if (!activeFocus || !pane || !win.curTab || win.curTab.uid === tabUid) return
                const s = win.spaces[win.cur]
                const i = s.tabs.findIndex(t => t.uid === tabUid)
                if (i >= 0) { s.active = i; win.touch(s.tabs[i]); win.commit() }
            }
            backgroundColor: win.isNewTab(url) ? "transparent" : "#ffffff"
            settings.focusOnNavigationEnabled: true
            settings.fullScreenSupportEnabled: true
            settings.playbackRequiresUserGesture: false
            settings.javascriptCanAccessClipboard: true
            settings.javascriptCanPaste: true
            settings.localContentCanAccessRemoteUrls: true
            function tab() { return win.tabOf(tabUid) }
            // Na página de login do Google, esconde o que entrega o Chromium (userAgentData,
            // window.chrome) para combinar com a identificação de Firefox
            userScripts.collection: [{
                name: "orbe-login-firefox",
                injectionPoint: WebEngineScript.DocumentCreation,
                worldId: WebEngineScript.MainWorld,
                runsOnSubFrames: true,
                sourceCode: "(function(){ if (!/^accounts\\.google\\./.test(location.hostname)) return;"
                    + " try { Object.defineProperty(Navigator.prototype, 'userAgentData', { get: function(){ return undefined }, configurable: true }); } catch (e) {}"
                    + " try { delete window.chrome; Object.defineProperty(window, 'chrome', { get: function(){ return undefined }, configurable: true }); } catch (e) {}"
                    + " try { Object.defineProperty(Navigator.prototype, 'vendor', { get: function(){ return '' }, configurable: true }); } catch (e) {}"
                    + " try { Object.defineProperty(Navigator.prototype, 'productSub', { get: function(){ return '20100101' }, configurable: true }); } catch (e) {}"
                    + " try { Object.defineProperty(Navigator.prototype, 'buildID', { get: function(){ return '20181001000000' }, configurable: true }); } catch (e) {}"
                    + " })();"
            }]
            // trocar a identificação no meio de um pedido derruba o motor: segura este,
            // troca e carrega de novo logo em seguida
            onNavigationRequested: r => {
                // link "Brief de hoje" da nova aba
                if (r.isMainFrame && r.url.toString() === win.newTabUrl + "brief") { r.reject(); Qt.callLater(() => win.openSpecial("orbe:brief")); return }
                // Peek: link clicado num atalho/aba fixa que leva para outro site abre por cima
                if (r.isMainFrame && r.navigationType === WebEngineNavigationRequest.LinkClickedNavigation
                    && win.isPeekSource(tabUid) && !win.isMeeting(r.url) && win.hostOf(r.url) && win.hostOf(r.url) !== win.hostOf(view.url)
                    && !win.isLogin(r.url)) {
                    const pu = r.url
                    r.reject()
                    Qt.callLater(() => win.openPeek(pu, view.profile))
                    return
                }
                if (!r.isMainFrame || !win.needsUA(r.url, view.profile)) return
                const u = r.url
                r.reject()
                Qt.callLater(() => { win.applyUA(u, view.profile); view.url = u })
            }
            onUrlChanged: {
                const x = tab(); if (!x) return
                const u = url.toString()
                x.url = win.isNewTab(u) ? "orbe:nova" : u
                win.commit()
            }
            onTitleChanged: {
                const x = tab(); if (!x) return
                x.title = win.isNewTab(url.toString()) ? "Nova aba" : (title || win.hostOf(url.toString()))
                backend.setTitle(url.toString(), title)
                win.commit()
            }
            onIconChanged: { const x = tab(); if (x) { x.icon = icon.toString(); win.commit() } }
            onRenderProcessTerminated: (status, code) => {
                if (status === WebEngineView.RenderProcessTerminationStatus.NormalTerminationStatus) return
                const x = tab(); if (x) { x.crashed = true; win.commit() }
            }
            onRecentlyAudibleChanged: function(audible) {
                const x = tab(); if (!x) return
                x.audible = audible
                if (audible) x.media = true
                win.commit()
            }
            onAudioMutedChanged: function(muted) { const x = tab(); if (x) { x.muted = muted; win.commit() } }
            onLoadingChanged: r => {
                const x = tab(); if (!x) return
                x.loading = loading
                win.commit()
                if (r.status === WebEngineLoadingInfo.LoadSucceededStatus) { backend.visit(url.toString(), title); win.applyBoost(view, true); win.adCosmetic(view) }
            }
            onNewWindowRequested: r => {
                if (win.isPeekSource(tabUid) && !win.isMeeting(r.requestedUrl) && r.destination === WebEngineNewWindowRequest.InNewTab) {
                    r.openIn(win.peekView(view.profile))
                    return
                }
                const bg = r.destination === WebEngineNewWindowRequest.InNewBackgroundTab
                const x = win.newTab("about:blank", bg, true)
                r.openIn(win.views[x.uid])
            }
            onFullScreenRequested: r => {
                r.accept()
                win.fullscreen = r.toggleOn
                win.visibility = r.toggleOn ? Window.FullScreen : Window.Windowed
            }
            onPermissionRequested: p => permBar.ask(p, url)
            onLinkHovered: u => { linkTip.text = u.toString(); if (view.visible) linkSum.hovered(u.toString()) }
            onWindowCloseRequested: {
                if (typeof tabUid === "string") { win.closeCurrent(); return }
                const i = win.space.tabs.findIndex(x => x.uid === tabUid)
                if (i >= 0) win.closeTab(i, true)
            }
        }
    }

    // ================================================================ BARRA DE COMANDO (estilo Arc)
    Item {
        id: cmd
        property bool open: false
        property bool newTabMode: false
        property var items: []
        property int idx: 0
        anchors.fill: parent
        z: 50
        visible: opacity > 0
        opacity: open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 130 } }

        property string site: ""          // busca por site ativa ("yt", "w"…)
        function show(nt) {
            site = ""
            newTabMode = nt
            cmdInput.text = !nt && win.curItem && !win.isNewTab(win.curItem.url) ? win.curItem.url : ""
            open = true
            cmdInput.forceActiveFocus()
            cmdInput.selectAll()
            update("")
        }
        function hide() { open = false; win.curView && win.curView.forceActiveFocus() }
        function update(text) {
            const q = text.trim().toLowerCase()
            const out = []
            if (!q && site === "") {
                const cu = win.clipboardUrl()
                if (cu) out.push({ kind: "colar", title: "Colar e ir: " + cu.replace(/^https?:\/\//, "").slice(0, 70), url: cu })
                win.space.tabs.map((x, i) => ({ x: x, i: i })).filter(o => !win.isFolder(o.x) && !win.isNewTab(o.x.url) && o.x !== win.curTab)
                    .sort((a, b) => (b.x.seen || 0) - (a.x.seen || 0)).slice(0, 6)
                    .forEach(o => out.push({ kind: "aba", title: win.displayTitle(o.x), url: o.x.url, icon: o.x.icon, index: o.i }))
            } else {
                const asUrl = backend.resolve(text)
                if (asUrl.indexOf("google.com/search") < 0) out.push({ kind: "ir", title: asUrl.replace(/^https?:\/\//, ""), url: asUrl })
                if (q.charAt(0) === "?") {     // "?" = perguntar à página (no Chat ao lado)
                    const pq = text.trim().slice(1).trim()
                    items = [{ kind: "cmd", title: pq ? "Perguntar à página: " + pq : "Perguntar à página (escreva a pergunta depois do ?)", act: () => askPanel.show(pq) }]
                    idx = 0
                    return
                }
                if (q.charAt(0) === ">") {     // ">" = só comandos
                    const qq = q.slice(1).trim()
                    for (const c of commands()) if (!qq || (c.title + " " + c.key).toLowerCase().indexOf(qq) >= 0) out.push({ kind: "cmd", title: c.title, act: c.act })
                    items = out.slice(0, 9); idx = 0
                    return
                }
                if (q.length >= 2) for (const c of commands()) if ((c.title + " " + c.key).toLowerCase().indexOf(q) >= 0 && out.length < 3) out.push({ kind: "cmd", title: c.title, act: c.act })
                win.space.tabs.forEach((x, i) => {
                    if (out.length < 5 && !win.isFolder(x) && (x.title + " " + x.url).toLowerCase().indexOf(q) >= 0) out.push({ kind: "aba", title: x.title, url: x.url, icon: x.icon, index: i })
                })
                for (const p of backend.pins) if ((p.name + " " + p.url).toLowerCase().indexOf(q) >= 0 && out.length < 6) out.push({ kind: "fixa", title: p.name, url: p.url, pin: p })
                const sk = text.trim().match(/^(\w+)\s+(.+)$/)
                if (site === "" && sk && backend.siteSearch[sk[1]]) out.unshift({ kind: "site", title: backend.siteSearch[sk[1]][0] + ": " + sk[2], url: siteUrl(sk[1], sk[2]) })
                else if (site === "" && backend.siteSearch[q]) out.push({ kind: "site", title: "Tab para buscar no " + backend.siteSearch[q][0], url: "", key: q })
                for (const h of backend.suggest(q)) if (!out.find(o => o.url === h.url)) out.push(h)
                out.push({ kind: "busca", title: text.trim(), url: text.trim() })
            }
            items = out.slice(0, 8)
            idx = 0
        }
        function commands() {
            const v = win.curView, x = win.curTab, it = win.curItem
            const host = it && !win.isNewTab(it.url) ? win.hostOf(it.url) : ""
            const extra = []
            win.spaces.forEach((sp, k) => {
                if (k !== win.cur) extra.push({ title: "Ir para o espaço " + sp.name, key: "espaço ir trocar " + sp.name, act: () => win.switchSpace(k) })
                if (k !== win.cur && x) extra.push({ title: "Mover aba para " + sp.name, key: "mover aba espaço " + sp.name, act: () => win.moveToSpace(x.uid, k) })
            })
            return [
                { title: "Traduzir esta página", key: "traduzir tradução translate português", act: () => win.translatePage() },
                { title: "Dividir à direita", key: "dividir direita split", act: () => win.splitDir("h", false) },
                { title: "Dividir à esquerda", key: "dividir esquerda split", act: () => win.splitDir("h", true) },
                { title: "Dividir embaixo", key: "dividir embaixo baixo vertical split", act: () => win.splitDir("v", false) },
                { title: "Dividir em cima", key: "dividir cima vertical split", act: () => win.splitDir("v", true) },
                { title: "Virar a tela dividida (lado a lado ↔ em cima/embaixo)", key: "virar girar orientação dividida split", act: () => win.flipSplit() },
                { title: "Ferramentas de desenvolvedor (F12)", key: "devtools desenvolvedor inspecionar console f12", act: () => win.openDevTools() },
                { title: "Entrar na reunião agora (Ctrl+Alt+J)", key: "reunião meet entrar join aula agenda", act: () => win.joinMeeting() },
                { title: win.space.pinCollapsed ? "Mostrar as abas fixas" : "Esconder as abas fixas", key: "esconder mostrar fixas pinned recolher", act: () => win.togglePinned() },
                { title: "Colar e ir", key: "colar ir paste go endereço", act: () => win.pasteAndGo() },
                { title: "Brief da manhã", key: "brief manhã resumo dia agenda", act: () => win.openSpecial("orbe:brief") },
                { title: win.focusMode ? "Sair do modo foco" : "Modo foco (só a página)", key: "foco focus esconder tudo", act: () => { win.focusMode = !win.focusMode; win.focusBarPeek = false } },
                { title: "Entrar com o Google", key: "login google conta entrar gmail", act: () => win.newTab("https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmyaccount.google.com%2F") },
                { title: win.light ? "Modo escuro" : "Modo claro", key: "modo tema claro escuro dark light aparência estilo", act: () => backend.setLook(win.light ? "orbe" : "dia") },
                { title: win.tabsTop ? "Abas na lateral" : "Abas no topo", key: "abas topo lateral layout horizontal vertical", act: () => backend.setTabsTop(!win.tabsTop) },
                { title: "Salvar a página como PDF", key: "pdf salvar imprimir", act: () => win.savePdf() },
                { title: "Exportar as abas (Markdown)", key: "exportar markdown abas lista", act: () => win.exportMarkdown(false) },
                { title: "Compartilhar…", key: "compartilhar share", act: () => win.shareMenu(topBar.visible ? topBar : sidebar) },
                { title: "Chat ao lado (com esta página)", key: "chat perguntar ia pergunta resumir página ask", act: () => askPanel.show() },
                { title: "Nova conversa numa aba", key: "chat nova conversa aba ia", act: () => win.openChatTab("") },
                { title: "Dar nomes curtos às abas (IA)", key: "renomear nomes curtos ia abas", act: () => win.renameAllAI() },
                { title: "Enviar esta aba para o celular", key: "celular telefone enviar kde connect", act: () => it && /^https?:/.test(it.url) && backend.sendToPhone(it.url) },
                { title: "Ajustes", key: "ajustes configurações preferências", act: () => settings.show() },
                { title: "Extensões", key: "extensões extensão chrome web store", act: () => settings.show("ext") },
                { title: backend.adblock ? "Desligar o bloqueio de anúncios" : "Ligar o bloqueio de anúncios", key: "bloqueio anúncios adblock propaganda", act: () => backend.setAdblock(!backend.adblock) },
                { title: "Sincronizar agora", key: "sincronizar sync drive", act: () => backend.syncOn ? win.syncNow() : settings.show() },
                { title: "Importar do Chrome", key: "importar chrome histórico favoritos", act: () => settings.show() },
                { title: "Capturar uma área da página", key: "captura print screenshot imagem recortar", act: () => capture.start() },
                { title: "Boost deste site (cores, fonte, apagar partes)", key: "boost zap cores fonte css estilo apagar", act: () => boostPanel.show() },
                { title: "Nova nota", key: "nota anotar escrever", act: () => win.openNote(backend.newNote()) },
                { title: "Novo quadro", key: "quadro easel mural board", act: () => win.openEasel(backend.newEasel("Novo quadro")) },
                { title: "Biblioteca", key: "biblioteca library capturas quadros notas", act: () => lib.show() },
                { title: "Downloads", key: "downloads baixados", act: () => lib.show(0) },
                { title: "Dividir a tela (nova aba ao lado)", key: "dividir split lado a lado tela", act: () => win.splitNew() },
                { title: "Desfazer a tela dividida", key: "desfazer dividir juntar split", act: () => win.unsplitAll() },
                { title: "Links e regras de destino…", key: "regras destino links janela rápida outros apps", act: () => rulesPanel.show() },
                { title: backend.littleWindow ? "Links de outros apps: abrir em aba (desligar janela rápida)" : "Links de outros apps: abrir em janela rápida", key: "janela rápida little links outros apps",
                  act: () => backend.setLittleWindow(!backend.littleWindow) },
                { title: host ? "Sempre abrir " + host + " em " + win.space.name : "Sempre abrir este site neste espaço", key: "sempre regra abrir espaço site", act: () => host && backend.addRule(host, win.space.name) },
                { title: "Recarregar", key: "recarregar atualizar reload", act: () => v && v.reload() },
                { title: "Reabrir aba fechada", key: "reabrir desfazer fechada", act: () => win.reopenClosed() },
                { title: "Duplicar aba", key: "duplicar copiar aba", act: () => it && win.newTab(it.url, true) },
                { title: v && v.audioMuted ? "Ativar o som da aba" : "Silenciar a aba", key: "som mudo silenciar áudio", act: () => it && win.toggleMute(it.uid) },
                { title: win.sidebarOpen ? "Esconder a lateral" : "Mostrar a lateral", key: "lateral barra esconder mostrar", act: () => { win.sidebarOpen = !win.sidebarOpen; win.peek = false } },
                { title: "Tela cheia", key: "tela cheia fullscreen", act: () => { win.fullscreen = !win.fullscreen; win.visibility = win.fullscreen ? Window.FullScreen : Window.Windowed } },
                { title: "Aumentar o zoom", key: "zoom aumentar maior", act: () => v && (v.zoomFactor = Math.min(3, v.zoomFactor + 0.1)) },
                { title: "Diminuir o zoom", key: "zoom diminuir menor", act: () => v && (v.zoomFactor = Math.max(0.3, v.zoomFactor - 0.1)) },
                { title: "Zoom 100%", key: "zoom normal 100", act: () => v && (v.zoomFactor = 1) },
                { title: "Ver código-fonte", key: "código fonte source html", act: () => it && win.newTab("view-source:" + it.url) },
                { title: "Copiar endereço como link Markdown", key: "copiar markdown link", act: () => { if (it) { clip.text = "[" + (it.title || host) + "](" + it.url + ")"; clip.selectAll(); clip.copy(); toast.show("Link Markdown copiado") } } },
                { title: "Abrir a pasta de downloads", key: "downloads baixados pasta", act: () => backend.openPath(backend.downloadDir) },
                { title: "Novo espaço", key: "novo espaço criar", act: () => { const k = win.addSpace(); Qt.callLater(() => spaceEd.edit(k, spaceRep.itemAt(k))) } },
                { title: "Editar este espaço (nome, ícone, cor)", key: "editar espaço cor ícone nome", act: () => spaceEd.edit(win.cur, spaceRep.itemAt(win.cur)) },
                { title: x && win.zoneOf(x) === "pin" ? "Desafixar deste espaço" : "Fixar esta aba neste espaço", key: "fixar desafixar espaço pin", act: () => x && (win.zoneOf(x) === "pin" ? win.unpinFromSpace(x.uid) : win.pinToSpace(x.uid)) },

                { title: "Abas arquivadas", key: "arquivo arquivadas restaurar", act: () => arch.show() },
                { title: "Arrumar abas soltas em pastas", key: "arrumar organizar agrupar tidy", act: () => win.tidy() },
                { title: "Limpar abas soltas (vão para o arquivo)", key: "limpar fechar todas clear", act: () => win.clearOpen() },
                { title: "Nova pasta", key: "nova pasta folder criar", act: () => win.newFolderPrompt() },
                { title: "Fixar nos atalhos do topo", key: "atalho favorito topo", act: () => win.pinCurrent() },
                { title: "Copiar endereço", key: "copiar link endereço url", act: () => { if (win.curItem) { clip.text = win.curItem.url; clip.selectAll(); clip.copy(); toast.show("Link copiado") } } }
            ].concat(extra)
        }
        function siteUrl(key, q) { const e = backend.siteSearch[key]; return e ? e[1].replace("%s", encodeURIComponent(q)) : "" }
        function pick(s) {
            open = false
            if (site !== "" && (!s || s.kind === "busca" || s.kind === "ir")) { win.navigate(siteUrl(site, cmdInput.text.trim()), newTabMode); site = ""; return }
            if (s && s.kind === "cmd") { win.curView && win.curView.forceActiveFocus(); s.act(); return }
            if (s && s.kind === "colar") { win.navigate(s.url, newTabMode); return }
            if (s && s.kind === "site") { if (s.url) win.navigate(s.url, newTabMode); else { open = true; site = s.key; cmdInput.text = ""; update(""); cmdInput.forceActiveFocus() } return }
            if (!s) { win.navigate(cmdInput.text, newTabMode); return }
            if (s.kind === "aba") win.activate(s.index)
            else if (s.kind === "fixa") win.openPin(s.pin)
            else win.navigate(s.url, newTabMode)
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.35)
            MouseArea { anchors.fill: parent; onClicked: cmd.hide() }
        }
        Rectangle {
            id: cmdCard
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.16)
            width: Math.min(680, parent.width - 60)
            height: cmdCol.implicitHeight
            radius: 18
            color: win.card
            border.width: 1; border.color: win.hl(0.12)
            scale: cmd.open ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }
            Column {
                id: cmdCol
                width: parent.width
                Item {
                    width: parent.width; height: 62
                    Text {
                        id: cmdIcon
                        anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                        text: cmd.newTabMode ? "+" : "⌕"
                        color: t.fgDim; font.pixelSize: cmd.newTabMode ? 22 : 18
                    }
                    TextField {
                        id: cmdInput
                        anchors { left: cmdIcon.right; leftMargin: 12; right: cmdHint.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        background: null
                        color: t.fg; font.family: win.ui; font.pixelSize: 19
                        placeholderText: cmd.newTabMode ? "Busque, digite um endereço · > comandos · Ctrl+Enter manda para o Chat" : "Busque ou digite · > comandos · ? pergunte à página · Ctrl+Enter: Chat"
                        placeholderTextColor: t.fgFaint
                        selectByMouse: true
                        onTextEdited: cmd.update(text)
                        leftPadding: cmd.site ? siteChip.width + 10 : 0
                        Rectangle {
                            id: siteChip
                            visible: cmd.site !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            height: 28; radius: 8; width: scT.implicitWidth + 18
                            color: t.blue
                            Text { id: scT; anchors.centerIn: parent; text: cmd.site && backend.siteSearch[cmd.site] ? "⌕ " + backend.siteSearch[cmd.site][0] : ""; color: "#ffffff"; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
                        }
                        Keys.onTabPressed: e => {
                            const q = text.trim().toLowerCase()
                            if (cmd.site === "" && backend.siteSearch[q]) { cmd.site = q; text = ""; cmd.update(""); e.accepted = true }
                            else e.accepted = false
                        }

                        Keys.onDownPressed: if (cmd.items.length) cmd.idx = (cmd.idx + 1) % cmd.items.length
                        Keys.onUpPressed: if (cmd.items.length) cmd.idx = (cmd.idx - 1 + cmd.items.length) % cmd.items.length
                        Keys.onEscapePressed: cmd.hide()
                        Keys.onPressed: e => {
                            if (e.key === Qt.Key_Backspace && cmd.site !== "" && text === "") { cmd.site = ""; e.accepted = true; return }
                            if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && (e.modifiers & Qt.ControlModifier) && text.trim()) { const q = text.trim(); cmd.open = false; win.openChatTab("", q); e.accepted = true; return }
                            // Shift+Enter: abre direto o primeiro resultado da busca (sem passar pela página de resultados)
                            if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && (e.modifiers & Qt.ShiftModifier) && text.trim()) {
                                const q = text.trim(); cmd.open = false
                                const u = /^[^\s]+\.[a-z]{2,}(\/.*)?$/i.test(q) ? q : "https://duckduckgo.com/?q=" + encodeURIComponent("\\" + q)
                                win.navigate(u, cmd.newTabMode); e.accepted = true
                            }
                        }
                        onAccepted: cmd.pick(text.trim() === "" ? null : (cmd.items.length ? cmd.items[cmd.idx] : null))
                    }
                    Rectangle {
                        id: cmdHint
                        anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                        height: 22; radius: 6; width: hintT.implicitWidth + 14
                        color: win.hl(0.08)
                        Text { id: hintT; anchors.centerIn: parent; text: cmd.newTabMode ? "Ctrl T" : "Ctrl L"; color: t.fgDim; font.family: win.ui; font.pixelSize: 11; font.weight: Font.DemiBold }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: win.hl(0.08); visible: cmd.items.length > 0 }
                Column {
                    width: parent.width
                    topPadding: cmd.items.length ? 8 : 0
                    bottomPadding: cmd.items.length ? 8 : 0
                    Repeater {
                        model: cmd.items
                        Rectangle {
                            id: cmdRow
                            required property var modelData
                            required property int index
                            x: 8; width: cmdCol.width - 16; height: 46; radius: 12
                            color: index === cmd.idx ? win.hl(0.10) : "transparent"
                            Item {
                                id: rowIc
                                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                                width: 20; height: 20
                                Image { anchors.fill: parent; source: cmdRow.modelData.icon || ""; sourceSize: Qt.size(40, 40); visible: status === Image.Ready }
                                Text {
                                    anchors.centerIn: parent
                                    visible: !cmdRow.modelData.icon
                                    text: cmdRow.modelData.kind === "colar" ? "⎘" : cmdRow.modelData.kind === "site" ? "⌕" : cmdRow.modelData.kind === "cmd" ? "⌘" : cmdRow.modelData.kind === "busca" ? "⌕" : cmdRow.modelData.kind === "ir" ? "↗" : cmdRow.modelData.kind === "fixa" ? "★" : cmdRow.modelData.kind === "aba" ? "▢" : "◷"
                                    color: t.fgDim; font.pixelSize: 15
                                }
                            }
                            Text {
                                anchors { left: rowIc.right; leftMargin: 14; right: rowTag.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                textFormat: Text.StyledText
                                elide: Text.ElideRight
                                text: (cmdRow.modelData.kind === "busca" ? "Buscar <b>" + win.esc(cmdRow.modelData.title) + "</b>" : "<b>" + win.esc(cmdRow.modelData.title) + "</b>")
                                      + (cmdRow.modelData.kind === "historico" || cmdRow.modelData.kind === "aba" ? "<font color='" + t.fgFaint + "'>&nbsp;&nbsp;" + win.esc(win.hostOf(cmdRow.modelData.url)) + "</font>" : "")
                                color: t.fg; font.family: win.ui; font.pixelSize: 14
                            }
                            Text {
                                id: rowTag
                                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                visible: cmdRow.index === cmd.idx
                                text: cmdRow.modelData.kind === "cmd" ? "Executar  ↵" : cmdRow.modelData.kind === "aba" ? "Ir para a aba  ↵" : cmdRow.modelData.kind === "fixa" ? "Abrir fixa  ↵" : cmdRow.modelData.kind === "busca" ? "Google  ↵" : (cmd.newTabMode ? "Nova aba  ↵" : "Abrir  ↵")
                                color: t.fgDim; font.family: win.ui; font.pixelSize: 12
                            }
                            MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: cmd.idx = cmdRow.index; onClicked: cmd.pick(cmdRow.modelData) }
                            IconBtn {      // apagar esta sugestão do histórico
                                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                visible: cmdRow.modelData.kind === "historico" && cmdRow.index === cmd.idx
                                small: true; glyph: "×"; tip: "Apagar do histórico"
                                onClicked: { backend.forgetHistory(cmdRow.modelData.url); cmd.update(cmdInput.text) }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---------- permissão ----------
    Rectangle {
        id: permBar
        property var req: null
        property string host: ""
        z: 30
        visible: req !== null
        anchors { horizontalCenter: pageArea.horizontalCenter; top: pageArea.top; topMargin: 14 }
        width: permRow.implicitWidth + 28; height: 50; radius: 25
        color: win.card
        border.width: 1; border.color: win.hl(0.14)
        function label(p) {
            const T = WebEnginePermission
            switch (p.permissionType) {
            case T.PermissionType.MediaAudioCapture: return "usar o microfone"
            case T.PermissionType.MediaVideoCapture: return "usar a câmera"
            case T.PermissionType.MediaAudioVideoCapture: return "usar a câmera e o microfone"
            case T.PermissionType.DesktopVideoCapture:
            case T.PermissionType.DesktopAudioVideoCapture: return "compartilhar a sua tela"
            case T.PermissionType.Geolocation: return "saber a sua localização"
            case T.PermissionType.Notifications: return "mostrar notificações"
            case T.PermissionType.ClipboardReadWrite: return "ler a área de transferência"
            default: return "usar um recurso do computador"
            }
        }
        function ask(p, u) { req = p; host = win.hostOf(u.toString()); permText.text = "<b>" + host + "</b> quer " + label(p) }
        Row {
            id: permRow
            anchors.centerIn: parent
            spacing: 12
            Text { id: permText; anchors.verticalCenter: parent.verticalCenter; textFormat: Text.StyledText; color: t.fg; font.family: win.ui; font.pixelSize: 13 }
            Btn { text: "Permitir"; primary: true; onClicked: { permBar.req.grant(); permBar.req = null } }
            Btn { text: "Não"; onClicked: { permBar.req.deny(); permBar.req = null } }
        }
    }

    // ---------- buscar na página ----------
    Rectangle {
        id: findBar
        visible: false
        z: 30
        anchors { right: pageArea.right; top: pageArea.top; margins: 14 }
        width: 340; height: 46; radius: 23
        color: win.card
        border.width: 1; border.color: win.hl(0.14)
        onVisibleChanged: if (!visible && win.curView) win.curView.findText("")
        TextField {
            id: findField
            anchors { left: parent.left; leftMargin: 16; right: findCount.left; verticalCenter: parent.verticalCenter }
            background: null
            color: t.fg; font.family: win.ui; font.pixelSize: 13
            placeholderText: "Buscar na página"
            placeholderTextColor: t.fgFaint
            onTextEdited: win.curView && win.curView.findText(text)
            onAccepted: win.curView && win.curView.findText(text)
            Keys.onEscapePressed: findBar.visible = false
        }
        Text {
            id: findCount
            anchors { right: findClose.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
            text: win.curView && findField.text ? (win.curView.findTextResult.numberOfMatches > 0 ? win.curView.findTextResult.activeMatch + "/" + win.curView.findTextResult.numberOfMatches : "0") : ""
            color: t.fgDim; font.family: win.ui; font.pixelSize: 12
        }
        IconBtn {
            id: findClose
            small: true; glyph: "×"
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            onClicked: findBar.visible = false
        }
    }

    // ---------- link sob o mouse ----------
    Rectangle {
        z: 25
        visible: linkTip.text !== ""
        anchors { left: pageArea.left; bottom: pageArea.bottom; margins: 8 }
        width: Math.min(linkTip.implicitWidth + 20, pageArea.width * 0.6); height: 26; radius: 8
        color: win.card
        Text {
            id: linkTip
            anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            elide: Text.ElideMiddle; color: t.fgDim; font.family: win.ui; font.pixelSize: 12
        }
    }

    // ================================================================ ARRASTAR: a aba "na mão"
    Rectangle {
        id: ghost
        property string title: ""
        property string icon: ""
        property bool folder: false
        z: 95
        visible: win.dragUid !== null
        width: Math.min(240, ghostRow.implicitWidth + 24); height: 34; radius: 10
        color: win.card
        border.width: 1
        border.color: win.dropTarget && (win.dropTarget.kind === "fav" || win.dropTarget.kind === "space") ? t.fg : win.hl(0.18)
        Row {
            id: ghostRow
            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 8
            Image { width: 14; height: 14; source: ghost.icon; visible: ghost.icon !== ""; sourceSize: Qt.size(28, 28); anchors.verticalCenter: parent.verticalCenter }
            Text { text: ghost.folder ? "›" : ""; visible: ghost.folder; color: t.fgDim; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
            Text {
                text: win.dropTarget && win.dropTarget.kind === "fav" ? "Soltar nos atalhos do topo"
                    : win.dropTarget && win.dropTarget.kind === "space" ? "Mover para " + win.spaces[win.dropTarget.k].name
                    : win.dropTarget && win.dropTarget.kind === "split" ? "Dividir a tela"
                    : win.dropTarget && win.dropTarget.kind === "splitwith" ? "Dividir a tela " + (win.dropTarget.side === "left" ? "(à esquerda)" : "(à direita)")
                    : ghost.title
                width: Math.min(implicitWidth, 190); elide: Text.ElideRight
                color: t.fg; font.family: win.ui; font.pixelSize: 12; font.weight: Font.Medium
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    // ================================================================ CARTÃO DA PÁGINA (estilo Dia)
    Rectangle {      // sombra suave
        z: -2
        visible: win.light && win.barH > 0
        x: pageArea.x; y: pageArea.y - win.barH + 1
        width: pageArea.width; height: pageArea.height + win.barH
        radius: 11
        color: Qt.rgba(0, 0, 0, 0.07)
    }
    Rectangle {
        id: pageCard
        z: -1
        visible: win.light && win.barH > 0
        x: pageArea.x; y: pageArea.y - win.barH
        width: pageArea.width; height: pageArea.height + win.barH
        radius: 10
        color: win.card
        border.width: 1; border.color: win.hl(0.10)
    }

    // ================================================================ BARRA DE CIMA: ‹ › ↻  Espaço / Título  ·  Compartilhar  Chat
    Item {
        id: topBar
        z: 16
        visible: win.barH > 0
        x: pageArea.x; y: pageArea.y - win.barH
        width: pageArea.width; height: win.barH
        RowLayout {
            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
            spacing: 2
            IconBtn {
                visible: !win.tabsTop
                glyph: "▯"; tip: win.sidebarOpen ? "Esconder a lateral (Ctrl+S)" : "Mostrar a lateral (Ctrl+S)"
                onClicked: { win.sidebarOpen = !win.sidebarOpen; win.peek = false }
            }
            IconBtn { id: backBtn2; glyph: "‹"; big: true; fx: "left"; enabled: win.curView && win.curView.canGoBack; tip: "Voltar (Alt+←) · botão direito: histórico"; onClicked: win.curView.goBack(); onRightClicked: win.historyMenu(backBtn2, true) }
            IconBtn { id: fwdBtn2; glyph: "›"; big: true; fx: "right"; enabled: win.curView && win.curView.canGoForward; tip: "Avançar (Alt+→) · botão direito: histórico"; onClicked: win.curView.goForward(); onRightClicked: win.historyMenu(fwdBtn2, false) }
            IconBtn {
                glyph: win.curView && win.curView.loading ? "×" : "↻"
                fx: win.curView && win.curView.loading ? "" : "spin"
                tip: win.curView && win.curView.loading ? "Parar" : "Recarregar (Ctrl+R)"
                onClicked: win.curView && (win.curView.loading ? win.curView.stop() : win.curView.reload())
            }
            // caminho: espaço / título (clicar abre a barra de comando)
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                height: 30; radius: 8
                color: crumbMa.containsMouse ? win.hl(0.08) : "transparent"
                Text {
                    anchors { left: parent.left; leftMargin: 8; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    textFormat: Text.StyledText
                    elide: Text.ElideRight
                    text: !win.curItem || win.isNewTab(win.curItem.url) ? "<font color='" + t.fgFaint + "'>Buscar ou digitar endereço</font>"
                          : win.isSpecial(win.curItem.url) ? win.esc(win.displayTitle(win.curItem))
                          : win.esc(win.hostOf(win.curItem.url)) + "<font color='" + t.fgFaint + "'>&nbsp;/&nbsp;" + win.esc(win.displayTitle(win.curItem)) + "</font>"
                    color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.Medium
                }
                MouseArea { id: crumbMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.IBeamCursor; onClicked: cmd.show(false) }
            }
            Rectangle {
                id: shield2
                readonly property string host: win.curItem && /^https?:/.test(win.curItem.url) ? win.hostOf(win.curItem.url) : ""
                property int count: 0
                visible: host !== "" && win.light
                height: 28; radius: 8; width: sh2.implicitWidth + 14
                color: sh2Ma.containsMouse ? win.hl(0.10) : "transparent"
                Text { id: sh2; anchors.centerIn: parent; text: !backend.adblock || backend.adblockAllowed(shield2.host) ? "🛡︎ off" : "🛡︎ " + shield2.count; color: t.fgDim; font.family: win.ui; font.pixelSize: 11 }
                Timer { interval: 1500; running: shield2.visible; repeat: true; triggeredOnStart: true; onTriggered: shield2.count = backend.blockedOn(shield2.host) }
                MouseArea {
                    id: sh2Ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const h = shield2.host
                        ctx.renaming = false
                        ctx.items = [
                            { label: backend.adblockAllowed(h) ? "Bloquear anúncios em " + h : "Não bloquear em " + h, act: () => { backend.toggleAdblockSite(h); win.curView && win.curView.reload() } },
                            { label: backend.adblock ? "Desligar o bloqueio em todos os sites" : "Ligar o bloqueio de anúncios", act: () => { backend.setAdblock(!backend.adblock); win.curView && win.curView.reload() } }
                        ]
                        ctx.place(shield2, 0, shield2.height + 4); ctx.open()
                    }
                }
            }
            Rectangle {
                id: shareBtn
                height: 28; radius: 8; width: shareT.implicitWidth + 20
                color: shareMa.containsMouse ? win.hl(0.10) : "transparent"
                border.width: 1; border.color: win.hl(0.14)
                Text { id: shareT; anchors.centerIn: parent; text: "⇪  Compartilhar"; color: t.fgSoft; font.family: win.ui; font.pixelSize: 12; font.weight: Font.Medium }
                MouseArea { id: shareMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.shareMenu(shareBtn) }
            }
            Rectangle {
                id: chatBtn
                height: 30; radius: 10; width: chatT.implicitWidth + 22
                readonly property color tint: win.spaceTint ? win.spaceTint[0] : "#ff6f9a"
                color: Qt.alpha(tint, askPanel.open ? 0.32 : chatMa.containsMouse ? 0.24 : 0.16)
                Text { id: chatT; anchors.centerIn: parent; text: "💬  Chat"; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.Medium }
                MouseArea { id: chatMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: askPanel.open ? (askPanel.open = false) : askPanel.show() }
                ToolTip.visible: chatMa.containsMouse; ToolTip.delay: 600; ToolTip.text: "Chat com a página (Ctrl+Shift+K)"
            }
        }
        Rectangle {   // linha fina embaixo (estilo escuro, sem cartão)
            visible: !win.light
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 1; color: win.hl(0.08)
        }
    }
    function shareMenu(item) {
        const it = curItem
        const web = it && /^https?:/.test(it.url)
        ctx.renaming = false
        ctx.items = [
            { label: "Copiar link (sem rastreadores)", off: !web, act: () => win.copyLink(it.url) },
            { label: "Copiar como link Markdown", off: !web, act: () => { clip.text = "[" + displayTitle(it) + "](" + cleanUrl(it.url) + ")"; clip.selectAll(); clip.copy(); toast.show("Link Markdown copiado") } },
            { label: "Salvar a página como PDF", off: !curView, act: () => win.savePdf() },
            { label: "Enviar para o celular", off: !web, act: () => backend.sendToPhone(it.url) },
            { label: "Exportar as abas deste espaço (Markdown)", act: () => win.exportMarkdown(false) },
            { label: "Exportar todos os espaços (Markdown)", act: () => win.exportMarkdown(true) }
        ]
        ctx.place(item, 0, item.height + 4)
        ctx.open()
    }
    function savePdf() {
        const v = curView
        if (!v) return
        const p = backend.pdfPath(displayTitle(curItem))
        v.printToPdf(p)
        toast.show("Salvando PDF em " + p.replace(/^\/home\/[^/]+/, "~"))
    }
    function exportMarkdown(all) {
        const md = []
        const list = all ? spaces : [space]
        for (const sp of list) {
            md.push("## " + (sp.icon ? sp.icon + " " : "") + sp.name, "")
            const rs = buildRows(sp)
            for (const r of rs) {
                if (r.kind === "divider") { md.push(""); continue }
                const pad = "  ".repeat(r.depth || 0)
                if (r.kind === "folder") md.push(pad + "- **" + r.x.name + "**")
                else if (r.kind === "tab" && !isNewTab(r.x.url)) md.push(pad + "- [" + displayTitle(r.x) + "](" + r.x.url + ")" + (zoneOf(r.x) === "pin" ? " 📌" : ""))
                else if (r.kind === "split") md.push(pad + "- Tela dividida: " + r.members.map(m => "[" + displayTitle(m.x) + "](" + m.x.url + ")").join(" | "))
            }
            md.push("")
        }
        const text = md.join("\n")
        clip.text = text; clip.selectAll(); clip.copy()
        const f = backend.saveText("abas-" + (all ? "todas" : space.name), text)
        toast.show("Copiado e salvo em " + f.replace(/^\/home\/[^/]+/, "~"))
    }

    // ================================================================ ABAS NO TOPO
    Item {
        id: strip
        z: 16
        visible: win.stripH > 0
        x: win.light ? 8 : 0
        y: win.light ? 6 : 0
        width: parent.width - 2 * x
        height: win.stripH - (win.light ? 8 : 0)
        readonly property var tabsList: win.flatTabs(win.rows)
        // grupos viram pílulas coloridas; as abas de um grupo aberto vêm logo depois dela
        readonly property var items: {
            const out = []
            for (const r of win.rows) {
                if (r.kind === "folder") out.push({ kind: "folder", x: r.x, n: r.n })
                else if (r.kind === "tab") out.push({ kind: "tab", i: r.i, x: r.x, gc: r.gc || "" })
                else if (r.kind === "split") for (const m of r.members) out.push({ kind: "tab", i: m.i, x: m.x, gc: r.gc || "" })
            }
            return out
        }
        readonly property real avail: width - spaceChip.width - favRow.width - 60
        clip: true
        readonly property int nGroups: items.filter(x => x.kind === "folder").length
        readonly property int nPinned: items.filter(x => x.kind === "tab" && win.zoneOf(x.x) === "pin").length
        readonly property int nLoose: items.filter(x => x.kind === "tab" && win.zoneOf(x.x) !== "pin").length
        readonly property real chipW: Math.max(40, Math.min(220, (avail - nGroups * 160 - nPinned * 40) / Math.max(1, nLoose) - 4))
        Rectangle { anchors.fill: parent; visible: !win.light; color: Qt.rgba(0, 0, 0, 0.25) }
        Row {
            anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
            spacing: 4
            Rectangle {
                id: spaceChip
                height: 30; radius: 8; width: spcT.implicitWidth + 18
                color: spcMa.containsMouse ? win.hl(0.10) : "transparent"
                Text { id: spcT; anchors.centerIn: parent; text: (win.space.icon || "◐") + " " + win.space.name + "  ▾"; color: t.fgSoft; font.family: win.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
                MouseArea {
                    id: spcMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ctx.renaming = false
                        ctx.items = win.spaces.map((sp, k) => ({ label: (k === win.cur ? "✓ " : "    ") + (sp.icon ? sp.icon + " " : "") + sp.name, act: () => win.switchSpace(k) }))
                            .concat([{ label: "Editar este espaço…", act: () => spaceEd.edit(win.cur, spaceChip) }, { label: "Biblioteca", act: () => lib.show() }, { label: "Ajustes", act: () => settings.show() }])
                        ctx.place(spaceChip, 0, spaceChip.height + 4); ctx.open()
                    }
                }
            }
            Row {
                id: favRow
                spacing: 2
                Repeater {
                    model: backend.pins
                    Rectangle {
                        id: fv
                        required property var modelData
                        required property int index
                        readonly property bool on: win.activePin !== null && win.activePin.url === modelData.url
                        width: 30; height: 30; radius: 8
                        color: on ? win.hl(0.20) : fvMa.containsMouse ? win.hl(0.10) : "transparent"
                        Image {
                            id: fvIc
                            anchors.centerIn: parent; width: 16; height: 16; sourceSize: Qt.size(32, 32)
                            source: backend.icons[win.hostOf(fv.modelData.url)] || ""
                            visible: status === Image.Ready
                        }
                        Rectangle { anchors.centerIn: parent; visible: !fvIc.visible; width: 16; height: 16; radius: 5; color: fv.modelData.color
                            Text { anchors.centerIn: parent; text: fv.modelData.name.charAt(0); color: "#ffffff"; font.pixelSize: 9; font.weight: Font.Bold } }
                        MouseArea {
                            id: fvMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onContainsMouseChanged: containsMouse ? preview.want(fv.modelData, fv) : preview.leave()
                            onClicked: m => {
                                if (m.button === Qt.RightButton) ctx.openPin(fv.index, fv)
                                else if (m.button === Qt.MiddleButton) win.newTab(fv.modelData.url, true)
                                else win.openPin(fv.modelData)
                            }
                        }
                    }
                }
            }
            Rectangle { width: 1; height: 18; color: win.hl(0.18); anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: strip.items
                Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool group: modelData.kind === "folder"
                    readonly property var tx: modelData.x
                    readonly property bool on: !win.activePin && modelData.i === win.space.active
                    readonly property bool pinned: win.zoneOf(tx) === "pin"
                    width: group ? grpRow.implicitWidth + 20 : pinned ? 36 : strip.chipW; height: 30; radius: group ? 15 : 8
                    color: group ? Qt.alpha(win.groupColor(tx.color), chipHover.hovered ? 0.30 : 0.20)
                         : on ? (win.light ? win.card : win.hl(0.20)) : chipHover.hovered ? win.hl(0.08) : "transparent"
                    Row {     // pílula do grupo: ícone, nome, ›
                        id: grpRow
                        visible: chip.group
                        anchors.centerIn: parent
                        spacing: 6
                        Text { text: chip.group ? (chip.tx.icon || "▤") : ""; color: chip.group ? win.groupColor(chip.tx.color) : "transparent"; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: chip.group ? chip.tx.name : ""; color: t.fg; font.family: win.ui; font.pixelSize: 12; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            text: chip.group && !chip.tx.open ? (chip.modelData.n || 0) + " ›" : "‹"
                            color: t.fgDim; font.family: win.ui; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    Rectangle {   // traço na cor do grupo embaixo das abas de dentro
                        visible: !chip.group && chip.modelData.gc !== ""
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 8; rightMargin: 8 }
                        height: 2; radius: 1
                        color: chip.modelData.gc ? win.groupColor(chip.modelData.gc) : "transparent"
                    }
                    border.width: on && win.light ? 1 : 0; border.color: win.hl(0.12)
                    HoverHandler { id: chipHover }
                    Image {
                        id: chIc
                        visible: !chip.group && status === Image.Ready
                        anchors { left: parent.left; leftMargin: chip.width < 60 ? (chip.width - 16) / 2 : 10; verticalCenter: parent.verticalCenter }
                        width: 16; height: 16; sourceSize: Qt.size(32, 32)
                        source: chip.group ? "" : (chip.tx.icon || (backend.icons[win.hostOf(chip.tx.url)] || ""))
                    }
                    Rectangle { anchors.fill: chIc; radius: 4; visible: !chip.group && !chIc.visible; color: win.isNewTab(chip.tx.url) ? win.hl(0.25) : t.blue }
                    Text {
                        visible: !chip.group && chip.width >= 60
                        anchors { left: chIc.right; leftMargin: 8; right: chX.visible ? chX.left : parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        text: win.displayTitle(chip.tx); elide: Text.ElideRight
                        color: chip.on ? t.fg : t.fgSoft; font.family: win.ui; font.pixelSize: 12; font.weight: chip.on ? Font.DemiBold : Font.Normal
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        onClicked: m => {
                            if (chip.group) {
                                if (m.button === Qt.RightButton) ctx.openFolder(chip.tx.uid, chip, m.x, m.y)
                                else win.toggleFolder(chip.tx.uid)
                                return
                            }
                            if (m.button === Qt.MiddleButton) win.closeTab(chip.modelData.i)
                            else if (m.button === Qt.RightButton) ctx.openTab(chip.tx.uid, chip, m.x, m.y)
                            else win.activate(chip.modelData.i)
                        }
                    }
                    Text {
                        id: chX
                        visible: !chip.group && (chipHover.hovered || chip.on) && chip.width >= 90 && !chip.pinned
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        text: "×"; color: t.fgDim; font.family: win.ui; font.pixelSize: 14
                        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: win.closeTab(chip.modelData.i) }
                    }
                }
            }
            IconBtn { glyph: "+"; tip: "Nova aba (Ctrl+T)"; onClicked: cmd.show(true) }
        }
    }

    // ================================================================ MODO FOCO: só a página; passe o mouse no topo para os controles
    Item {
        z: 45
        visible: win.focusMode && !win.fullscreen
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 6
        HoverHandler { onHoveredChanged: if (hovered) focusPeek.restart(); else focusPeek.stop() }
        Timer { id: focusPeek; interval: 150; onTriggered: win.focusBarPeek = true }
    }
    Rectangle {
        id: focusBar
        z: 46
        visible: win.focusMode && win.focusBarPeek
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 8 }
        width: Math.min(720, parent.width - 40); height: 44; radius: 14
        color: win.card
        border.width: 1; border.color: win.hl(0.14)
        HoverHandler { id: focusBarHover; onHoveredChanged: if (!hovered) focusHide.restart(); else focusHide.stop() }
        Timer { id: focusHide; interval: 500; onTriggered: if (!focusBarHover.hovered) win.focusBarPeek = false }
        Row {
            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
            spacing: 2
            IconBtn { anchors.verticalCenter: parent.verticalCenter; glyph: "‹"; big: true; enabled: win.curView && win.curView.canGoBack; onClicked: win.curView.goBack() }
            IconBtn { anchors.verticalCenter: parent.verticalCenter; glyph: "›"; big: true; enabled: win.curView && win.curView.canGoForward; onClicked: win.curView.goForward() }
            IconBtn { anchors.verticalCenter: parent.verticalCenter; glyph: "↻"; onClicked: win.curView && win.curView.reload() }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 220; leftPadding: 10
                text: win.curItem ? win.displayTitle(win.curItem) : ""; elide: Text.ElideRight
                color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.Medium
                MouseArea { anchors.fill: parent; onClicked: cmd.show(false) }
            }
            Btn { anchors.verticalCenter: parent.verticalCenter; text: "Sair do foco"; onClicked: win.focusMode = false }
        }
    }

    // ================================================================ MINIATURAS DAS ABAS (para a prévia e o Ctrl+Tab)
    property var thumbs: ({})        // uid → url da miniatura (guarda o resultado para a imagem continuar valendo)
    property var thumbKeep: ({})
    property var mru: []             // abas usadas por último (uids)
    function snapThumb(uid) {
        const v = views[uid]
        if (!v || !v.visible || v.width < 50) return
        v.grabToImage(res => {
            const k = Object.assign({}, thumbKeep); k[uid] = res; thumbKeep = k
            const m = Object.assign({}, thumbs); m[uid] = res.url; thumbs = m
        }, Qt.size(360, Math.round(360 * v.height / Math.max(1, v.width))))
    }
    Connections {
        target: win
        function onCurUidChanged() {
            if (win.curUid !== null) win.mru = [win.curUid].concat(win.mru.filter(u => u !== win.curUid)).slice(0, 30)
            thumbTimer.restart()
        }
    }
    Timer { id: thumbTimer; interval: 1200; onTriggered: if (win.curUid !== null) win.snapThumb(win.curUid) }
    Timer { interval: 20000; running: true; repeat: true; onTriggered: if (win.curUid !== null && win.active) win.snapThumb(win.curUid) }

    // ---- prévia ao passar o mouse numa aba da lateral
    Rectangle {
        id: tabPreview
        property var x_: null
        z: 84
        visible: x_ !== null && win.showing && win.dragUid === null
        x: sidebar.x + sidebar.width + 6
        y: Math.max(8, Math.min(win.height - height - 8, anchorY - 30))
        property real anchorY: 0
        width: 300; height: tpCol.implicitHeight + 20
        radius: 14
        color: win.card
        border.width: 1; border.color: win.hl(0.14)
        Timer {
            id: tpShow; interval: 650
            onTriggered: {
                const idx = tabArea.hoverIdx
                const r = win.rows[idx]
                if (!r || r.kind !== "tab") { tabPreview.x_ = null; return }
                const d = tabList.itemAtIndex(idx)
                tabPreview.anchorY = d ? d.mapToItem(win.contentItem, 0, 0).y : 0
                tabPreview.x_ = r.x
            }
        }
        Connections {
            target: tabArea
            function onHoverIdxChanged() { tabPreview.x_ = null; if (tabArea.hoverIdx >= 0) tpShow.restart(); else tpShow.stop() }
        }
        Column {
            id: tpCol
            x: 10; y: 10; width: parent.width - 20
            spacing: 8
            Rectangle {
                width: parent.width; height: 160; radius: 8; clip: true
                color: win.hl(0.06)
                readonly property string th: tabPreview.x_ ? (win.thumbs[tabPreview.x_.uid] || "") : ""
                Image { anchors.fill: parent; source: parent.th; fillMode: Image.PreserveAspectCrop; visible: parent.th !== "" }
                Text {
                    anchors.centerIn: parent; visible: parent.th === ""
                    text: tabPreview.x_ && win.views[tabPreview.x_.uid] ? "abra a aba uma vez para ver a prévia" : "aba descansando (não carregada)"
                    color: t.fgFaint; font.family: win.ui; font.pixelSize: 11
                }
            }
            Text { width: parent.width; text: tabPreview.x_ ? win.displayTitle(tabPreview.x_) : ""; elide: Text.ElideRight; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
            Text {
                width: parent.width; elide: Text.ElideRight
                text: tabPreview.x_ ? win.hostOf(tabPreview.x_.url) + (tabPreview.x_.seen ? "  ·  usada " + arch.ago(tabPreview.x_.seen) + (arch.ago(tabPreview.x_.seen) === "agora" ? "" : " atrás") : "") : ""
                color: t.fgFaint; font.family: win.ui; font.pixelSize: 11
            }
        }
    }

    // ---- Ctrl+Tab: as abas usadas por último, com miniatura (segure Ctrl, Tab passa, soltar escolhe)
    FocusScope {
        id: switcher
        property bool open: false
        property int idx: 1
        property var items: []
        anchors.fill: parent
        z: 90
        visible: open
        function start(dir) {
            const list = win.mru.map(u => win.tabOf(u)).filter(x => x && !win.isFolder(x)).slice(0, 6)
            if (list.length < 2) { win.cycle(dir); return }
            items = list
            idx = dir > 0 ? 1 : list.length - 1
            open = true
            swKeys.forceActiveFocus()
        }
        function finish() {
            open = false
            const x = items[idx]
            if (x) win.goToUid(x.uid)
            win.curView && win.curView.forceActiveFocus()
        }
        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.25) }
        Item {
            id: swKeys
            focus: true
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
                    const back = e.key === Qt.Key_Backtab || (e.modifiers & Qt.ShiftModifier)
                    switcher.idx = (switcher.idx + (back ? -1 : 1) + switcher.items.length) % switcher.items.length
                    e.accepted = true
                } else if (e.key === Qt.Key_W) {
                    const x = switcher.items[switcher.idx]
                    if (x) {
                        const k = win.space.tabs.indexOf(x)
                        if (k >= 0) win.closeTab(k, true)
                        switcher.items = switcher.items.filter(o => o !== x)
                        if (switcher.items.length < 2) { switcher.open = false; win.curView && win.curView.forceActiveFocus() }
                        else switcher.idx = Math.min(switcher.idx, switcher.items.length - 1)
                    }
                    e.accepted = true
                } else if (e.key === Qt.Key_Escape) { switcher.open = false; e.accepted = true }
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { switcher.finish(); e.accepted = true }
            }
            Keys.onReleased: e => { if (e.key === Qt.Key_Control) { switcher.finish(); e.accepted = true } }
        }
        Rectangle {
            anchors.centerIn: parent
            width: swRow.implicitWidth + 28; height: 210; radius: 18
            color: win.card; border.width: 1; border.color: win.hl(0.14)
            Row {
                id: swRow
                anchors.centerIn: parent
                spacing: 12
                Repeater {
                    model: switcher.items
                    Rectangle {
                        required property var modelData
                        required property int index
                        width: 190; height: 180; radius: 12
                        color: index === switcher.idx ? win.hl(0.14) : "transparent"
                        border.width: index === switcher.idx ? 2 : 0; border.color: t.blue
                        Column {
                            x: 10; y: 10; width: parent.width - 20; spacing: 8
                            Rectangle {
                                width: parent.width; height: 110; radius: 8; clip: true; color: win.hl(0.06)
                                readonly property string th: win.thumbs[modelData.uid] || ""
                                Image { anchors.fill: parent; source: parent.th; fillMode: Image.PreserveAspectCrop; visible: parent.th !== "" }
                                Image {
                                    anchors.centerIn: parent; visible: parent.th === ""
                                    width: 28; height: 28; sourceSize: Qt.size(56, 56)
                                    source: modelData.icon || (backend.icons[win.hostOf(modelData.url)] || "")
                                }
                            }
                            Text { width: parent.width; text: win.displayTitle(modelData); elide: Text.ElideRight; color: t.fg; font.family: win.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
                            Text { width: parent.width; text: win.hostOf(modelData.url) || "Orbe"; elide: Text.ElideRight; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                        }
                        MouseArea { anchors.fill: parent; onClicked: { switcher.idx = index; switcher.finish() } }
                    }
                }
            }
        }
    }

    // ---- atalhos de teclado personalizáveis
    readonly property var keyActions: [
        { id: "newtab", label: "Nova aba / barra de comando", def: "Ctrl+T" },
        { id: "address", label: "Endereço (barra de comando)", def: "Ctrl+L" },
        { id: "close", label: "Fechar aba", def: "Ctrl+W" },
        { id: "reopen", label: "Reabrir aba fechada", def: "Ctrl+Shift+T" },
        { id: "sidebar", label: "Mostrar/esconder a lateral", def: "Ctrl+S" },
        { id: "focus", label: "Modo foco", def: "Ctrl+Shift+F" },
        { id: "chat", label: "Chat ao lado", def: "Ctrl+Shift+K" },
        { id: "capture", label: "Capturar área", def: "Ctrl+Shift+S" },
        { id: "boost", label: "Boost do site", def: "Ctrl+Shift+B" },
        { id: "pinfav", label: "Fixar nos atalhos do topo", def: "Ctrl+D" },
        { id: "pinspace", label: "Fixar/desafixar no espaço", def: "Ctrl+Shift+D" },
        { id: "archive", label: "Abas arquivadas", def: "Ctrl+Shift+A" },
        { id: "downloads", label: "Downloads", def: "Ctrl+J" },
        { id: "copyurl", label: "Copiar endereço", def: "Ctrl+Shift+C" },
        { id: "find", label: "Buscar na página", def: "Ctrl+F" }
    ]
    function keyOf(id) {
        const custom = backend.keys[id]
        if (custom) return custom
        const a = keyActions.find(k => k.id === id)
        return a ? a.def : ""
    }
    function keyName(e) {
        const mods = []
        if (e.modifiers & Qt.ControlModifier) mods.push("Ctrl")
        if (e.modifiers & Qt.AltModifier) mods.push("Alt")
        if (e.modifiers & Qt.ShiftModifier) mods.push("Shift")
        if (e.modifiers & Qt.MetaModifier) mods.push("Meta")
        let k = ""
        if (e.key >= Qt.Key_A && e.key <= Qt.Key_Z) k = String.fromCharCode(e.key)
        else if (e.key >= Qt.Key_0 && e.key <= Qt.Key_9) k = String.fromCharCode(e.key)
        else if (e.key >= Qt.Key_F1 && e.key <= Qt.Key_F12) k = "F" + (e.key - Qt.Key_F1 + 1)
        else {
            const names = {}
            names[Qt.Key_Space] = "Space"; names[Qt.Key_Period] = "."; names[Qt.Key_Comma] = ","; names[Qt.Key_Slash] = "/"
            names[Qt.Key_Minus] = "-"; names[Qt.Key_Equal] = "="; names[Qt.Key_Left] = "Left"; names[Qt.Key_Right] = "Right"
            names[Qt.Key_Up] = "Up"; names[Qt.Key_Down] = "Down"; names[Qt.Key_Semicolon] = ";"
            k = names[e.key] || ""
        }
        if (!k || !mods.length && !/^F\d+$/.test(k)) return ""
        return mods.concat([k]).join("+")
    }
    property string recordingKey: ""

    // ---- colar e ir
    function pasteAndGo() {
        clip.text = ""; clip.paste()
        const t0 = clip.text.trim()
        if (t0) navigate(t0, true)
        else toast.show("Nada para colar")
    }

    // ---- aviso de abas paradas (10+ soltas sem uso há mais de 1 dia)
    property string staleDismissed: ""
    readonly property int staleCount: { const now = Date.now(); return space.tabs.filter(x => !isFolder(x) && zoneOf(x) === "open" && !isNewTab(x.url) && now - (x.seen || now) > 86400000).length }

    // ================================================================ MINI PLAYER
    // O vídeo de uma aba que você deixou fica tocando aqui (arrastável; clique volta para a aba)
    Rectangle {
        id: miniBox
        property bool moved: false
        property real mx: 0
        property real my: 0
        z: 36
        visible: win.miniUid !== null
        width: 400; height: 225; radius: 0
        color: "#000000"
        x: moved ? mx : pageArea.x + pageArea.width - width - 20
        y: moved ? my : pageArea.y + pageArea.height - height - 20
        // o vídeo vai encaixado no cartão (máscara arredondada deixa o vídeo do motor preto)
        Item {
            id: miniContent
            anchors.fill: parent
            clip: true
        }
        HoverHandler { id: miniHover }
        MouseArea {
            anchors.fill: parent
            z: 2
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            property real sx: 0
            property real sy: 0
            property real bx: 0
            property real by: 0
            property bool drag: false
            onPressed: m => { const p = mapToItem(win.contentItem, m.x, m.y); sx = p.x; sy = p.y; bx = miniBox.x; by = miniBox.y; drag = false }
            onPositionChanged: m => {
                const p = mapToItem(win.contentItem, m.x, m.y)
                if (!drag && Math.abs(p.x - sx) + Math.abs(p.y - sy) < 6) return
                drag = true
                miniBox.mx = Math.max(0, Math.min(win.width - miniBox.width, bx + p.x - sx))
                miniBox.my = Math.max(0, Math.min(win.height - miniBox.height, by + p.y - sy))
                miniBox.moved = true
            }
            onReleased: if (!drag && win.miniUid !== null) win.goToUid(win.miniUid)
        }
        Rectangle {   // botões por cima, aparecem com o mouse
            z: 3
            anchors { top: parent.top; right: parent.right; margins: 8 }
            visible: miniHover.hovered
            width: miniBtns.implicitWidth + 8; height: 32; radius: 10
            color: Qt.rgba(0, 0, 0, 0.62)
            Row {
                id: miniBtns
                anchors.centerIn: parent
                IconBtn { small: true; glyph: "⤢"; tip: "Voltar para a aba"; onClicked: win.goToUid(win.miniUid) }
                IconBtn {
                    small: true
                    readonly property var mt: win.miniUid !== null ? win.tabOf(win.miniUid) : null
                    glyph: mt && mt.audible ? "❚❚" : "▶"
                    tip: "Tocar / pausar"
                    onClicked: win.togglePlay(win.miniUid)
                }
                IconBtn { small: true; glyph: "×"; tip: "Fechar o mini player (pausa)"; onClicked: win.exitMini(true) }
            }
        }
        Rectangle {      // sombra suave em volta (sem moldura)
            z: -1
            anchors { fill: parent; margins: -10 }
            radius: 14
            color: "transparent"
            Rectangle {
                anchors { fill: parent; margins: 6 }
                radius: 10
                color: Qt.rgba(0, 0, 0, 0.18)
            }
            Rectangle {
                anchors { fill: parent; margins: 9 }
                radius: 6
                color: Qt.rgba(0, 0, 0, 0.22)
            }
        }
    }

    // ================================================================ ABAS ARQUIVADAS
    Item {
        id: arch
        property bool open: false
        property string q: ""
        anchors.fill: parent
        z: 52
        visible: opacity > 0
        opacity: open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 130 } }
        function show() { open = true; archField.text = ""; q = ""; archField.forceActiveFocus() }
        function hide() { open = false; win.curView && win.curView.forceActiveFocus() }
        function ago(ms) {
            const m = Math.round((Date.now() - ms) / 60000)
            if (m < 60) return m <= 1 ? "agora" : m + " min"
            const h = Math.round(m / 60)
            if (h < 24) return h + " h"
            const d = Math.round(h / 24)
            return d === 1 ? "ontem" : d + " dias"
        }
        readonly property var list: {
            const qq = q.trim().toLowerCase()
            const out = []
            const all = backend.archived
            for (let i = 0; i < all.length && out.length < 200; i++) {
                const a = all[i]
                if (!qq || (a.title + " " + a.url).toLowerCase().indexOf(qq) >= 0) out.push(Object.assign({ i: i }, a))
            }
            return out
        }
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.35)
            MouseArea { anchors.fill: parent; onClicked: arch.hide() }
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.12)
            width: Math.min(680, parent.width - 60)
            height: Math.min(parent.height * 0.76, archCol.implicitHeight)
            radius: 18
            color: win.card
            border.width: 1; border.color: win.hl(0.12)
            clip: true
            scale: arch.open ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }
            Column {
                id: archCol
                width: parent.width
                Item {
                    width: parent.width; height: 60
                    Text {
                        id: archTitle
                        anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                        text: "Arquivo"; color: t.fg; font.family: win.ui; font.pixelSize: 17; font.weight: Font.DemiBold
                    }
                    TextField {
                        id: archField
                        anchors { left: archTitle.right; leftMargin: 16; right: archClose.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        background: Rectangle { radius: 10; color: win.hl(0.07) }
                        leftPadding: 12
                        color: t.fg; font.family: win.ui; font.pixelSize: 13
                        placeholderText: "Buscar nas abas arquivadas"
                        placeholderTextColor: t.fgFaint
                        onTextEdited: arch.q = text
                        Keys.onEscapePressed: arch.hide()
                        onAccepted: if (arch.list.length) { win.restoreArchived(arch.list[0]); arch.hide() }
                    }
                    IconBtn {
                        id: archClose
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        glyph: "×"; onClicked: arch.hide()
                    }
                }
                // de quanto em quanto tempo as abas soltas vão para o arquivo
                Row {
                    x: 22; spacing: 6; height: 34
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Guardar abas soltas sem uso há"; color: t.fgDim; font.family: win.ui; font.pixelSize: 12; rightPadding: 4 }
                    Repeater {
                        model: [{ h: 12, l: "12 h" }, { h: 24, l: "1 dia" }, { h: 168, l: "7 dias" }, { h: 720, l: "30 dias" }, { h: 0, l: "nunca" }]
                        Rectangle {
                            required property var modelData
                            readonly property bool sel: backend.archiveHours === modelData.h
                            anchors.verticalCenter: parent.verticalCenter
                            height: 24; radius: 12; width: chipT.implicitWidth + 18
                            color: sel ? win.selBg : chipMa.containsMouse ? win.hl(0.14) : win.hl(0.07)
                            Text { id: chipT; anchors.centerIn: parent; text: modelData.l; color: parent.sel ? win.selFg : t.fgSoft; font.family: win.ui; font.pixelSize: 12; font.weight: Font.Medium }
                            MouseArea { id: chipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.setArchiveHours(modelData.h) }
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: win.hl(0.08) }
                Text {
                    visible: arch.list.length === 0
                    width: parent.width; height: 70
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    text: backend.archived.length ? "Nada encontrado" : "Nenhuma aba arquivada ainda"
                    color: t.fgFaint; font.family: win.ui; font.pixelSize: 13
                }
                ListView {
                    id: archList
                    visible: arch.list.length > 0
                    width: parent.width
                    height: Math.min(contentHeight + 16, arch.height * 0.76 - 60 - 34 - 1 - 44)
                    clip: true
                    topMargin: 8; bottomMargin: 8
                    model: arch.list
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    delegate: Rectangle {
                        id: arow
                        required property var modelData
                        x: 8; width: archList.width - 16; height: 44; radius: 10
                        color: aHover.hovered ? win.hl(0.09) : "transparent"
                        HoverHandler { id: aHover }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { win.restoreArchived(arow.modelData); toast.show("Aba restaurada" + (arow.modelData.space ? " em " + arow.modelData.space : "")) }
                        }
                        Image {
                            id: aIc
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            width: 16; height: 16
                            source: backend.icons[win.hostOf(arow.modelData.url)] || ""
                            sourceSize: Qt.size(32, 32)
                        }
                        Text {
                            anchors { left: aIc.right; leftMargin: 12; right: aMeta.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            textFormat: Text.StyledText
                            elide: Text.ElideRight
                            text: "<b>" + win.esc(arow.modelData.title) + "</b><font color='" + t.fgFaint + "'>&nbsp;&nbsp;" + win.esc(win.hostOf(arow.modelData.url)) + "</font>"
                            color: t.fg; font.family: win.ui; font.pixelSize: 13
                        }
                        Text {
                            id: aMeta
                            anchors { right: aDel.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            text: (arow.modelData.space ? arow.modelData.space + " · " : "") + arch.ago(arow.modelData.time)
                            color: t.fgFaint; font.family: win.ui; font.pixelSize: 11
                        }
                        IconBtn {
                            id: aDel
                            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            small: true; glyph: "×"; tip: "Apagar do arquivo"
                            visible: aHover.hovered
                            onClicked: backend.forgetArchived(arow.modelData.i)
                        }
                    }
                }
                Item {
                    width: parent.width; height: 44
                    visible: backend.archived.length > 0
                    Text {
                        anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                        text: backend.archived.length + (backend.archived.length === 1 ? " aba no arquivo · clique para reabrir" : " abas no arquivo · clique para reabrir")
                        color: t.fgFaint; font.family: win.ui; font.pixelSize: 12
                    }
                    Btn {
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        property bool armed: false
                        text: armed ? "Clique de novo para apagar tudo" : "Esvaziar"
                        onClicked: { if (!armed) { armed = true; disarm.restart(); return } armed = false; backend.clearArchive() }
                        Timer { id: disarm; interval: 3000; onTriggered: parent.armed = false }
                    }
                }
            }
        }
    }

    // ================================================================ CAPTURAR ÁREA (Ctrl+Shift+S)
    Item {
        id: capture
        property bool active: false
        property real ax: 0
        property real ay: 0
        property rect r: Qt.rect(0, 0, 0, 0)
        anchors.fill: pageArea
        z: 37
        visible: active
        function start() { r = Qt.rect(0, 0, 0, 0); active = true }
        Shortcut { sequence: "Esc"; enabled: capture.active; onActivated: capture.active = false }
        // escurece tudo menos a área escolhida
        Rectangle { color: Qt.rgba(0, 0, 0, 0.45); x: 0; y: 0; width: parent.width; height: capture.r.y }
        Rectangle { color: Qt.rgba(0, 0, 0, 0.45); x: 0; y: capture.r.y + capture.r.height; width: parent.width; height: parent.height - y }
        Rectangle { color: Qt.rgba(0, 0, 0, 0.45); x: 0; y: capture.r.y; width: capture.r.x; height: capture.r.height }
        Rectangle { color: Qt.rgba(0, 0, 0, 0.45); x: capture.r.x + capture.r.width; y: capture.r.y; width: parent.width - x; height: capture.r.height }
        Rectangle {
            x: capture.r.x; y: capture.r.y; width: capture.r.width; height: capture.r.height
            color: "transparent"; border.width: 2; border.color: "#ffffff"
            visible: capture.r.width > 0
        }
        Rectangle {
            visible: capture.r.width === 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: 24
            width: capHint.implicitWidth + 32; height: 38; radius: 19
            color: win.card
            Text { id: capHint; anchors.centerIn: parent; text: "Arraste para capturar uma área  ·  Esc cancela"; color: t.fg; font.family: win.ui; font.pixelSize: 13 }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.CrossCursor
            preventStealing: true
            onPressed: m => { capture.ax = m.x; capture.ay = m.y; capture.r = Qt.rect(m.x, m.y, 0, 0) }
            onPositionChanged: m => {
                capture.r = Qt.rect(Math.min(capture.ax, m.x), Math.min(capture.ay, m.y), Math.abs(m.x - capture.ax), Math.abs(m.y - capture.ay))
            }
            onReleased: {
                const r = capture.r
                capture.active = false
                if (r.width > 8 && r.height > 8) win.doCapture(r)
            }
        }
    }
    // cópia da página só da área escolhida (fora da tela; serve para gerar a imagem)
    ShaderEffectSource {
        id: capSrc
        x: -20000; y: 0
        live: false
        hideSource: false
    }
    function doCapture(r) {
        const v = curView
        const vx = v && v.parent === pageArea ? v.x : 0
        const meta = { url: curItem ? curItem.url : "", title: curItem ? curItem.title : "", r: r, vx: vx }
        const go = sc => {
            capSrc.sourceItem = pageArea
            capSrc.sourceRect = Qt.rect(r.x, r.y, r.width, r.height)
            capSrc.width = r.width; capSrc.height = r.height
            capSrc.scheduleUpdate()
            capTimer.meta = Object.assign(meta, { sc: sc })
            capTimer.restart()
        }
        if (v) v.runJavaScript("[scrollX, scrollY, innerWidth, innerHeight]", sc => go(sc || null))
        else go(null)
    }
    Timer {
        id: capTimer
        property var meta: null
        interval: 80
        onTriggered: capSrc.grabToImage(res => {
            const p = backend.newCapturePath()
            if (!res.saveToFile(p)) { toast.show("Não deu para salvar a captura"); return }
            backend.captureSaved(p)
            capSrc.sourceItem = null
            capResult.showFor(p, meta)
        })
    }
    // resultado: já copiada; salvar, pôr num quadro (imagem ou ao vivo), apagar
    Rectangle {
        id: capResult
        property string path: ""
        property var meta: null
        z: 38
        visible: path !== ""
        anchors { right: pageArea.right; bottom: pageArea.bottom; margins: 18 }
        width: 320; height: capCol.implicitHeight + 24
        radius: 16
        color: win.card
        border.width: 1; border.color: win.hl(0.14)
        function showFor(p, m) { path = p; meta = m || null; capHide.restart() }
        HoverHandler { id: capHover; onHoveredChanged: hovered ? capHide.stop() : capHide.restart() }
        Timer { id: capHide; interval: 9000; onTriggered: capResult.path = "" }
        Column {
            id: capCol
            x: 12; y: 12; width: parent.width - 24
            spacing: 10
            Image {
                width: parent.width; height: Math.min(170, width * (sourceSize.height / Math.max(1, sourceSize.width)))
                fillMode: Image.PreserveAspectFit
                source: capResult.path ? "file://" + capResult.path : ""
                cache: false
            }
            Text { text: "Captura copiada ✓"; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
            Flow {
                width: parent.width; spacing: 6
                Btn { text: "Salvar em Imagens"; onClicked: backend.saveCaptureToPictures(capResult.path) }
                Btn { text: "Pôr num quadro"; onClicked: win.pickEasel(this, false) }
                Btn {
                    text: "Ao vivo no quadro"
                    visible: capResult.meta !== null && capResult.meta.sc !== null && capResult.meta.sc !== undefined && /^https?:/.test(capResult.meta.url)
                    onClicked: win.pickEasel(this, true)
                }
                Btn { text: "Apagar"; onClicked: { backend.deleteCapture(capResult.path); capResult.path = "" } }
                IconBtn { glyph: "×"; onClicked: capResult.path = "" }
            }
        }
    }
    function captureItem(live) {
        const m = capResult.meta, p = capResult.path
        const w = Math.min(520, m && m.r ? m.r.width : 400)
        const h = m && m.r ? Math.round(w * m.r.height / m.r.width) : 300
        if (!live) return { kind: "image", src: "file://" + p, w: w, h: h }
        return { kind: "clip", url: m.url, title: m.title, sx: m.sc[0], sy: m.sc[1], vw: m.sc[2], vh: m.sc[3],
                 cx: m.r.x - m.vx, cy: m.r.y, cw: m.r.width, ch: m.r.height, w: w, h: h }
    }
    function pickEasel(anchorItem, live) {
        const items = backend.easels.slice(0, 6).map(e => ({ label: "Quadro: " + e.name, act: () => win.addToEasel(e.id, live) }))
        items.push({ label: "Novo quadro", act: () => win.addToEasel("", live) })
        ctx.renaming = false
        ctx.items = items
        ctx.place(anchorItem, 0, anchorItem.height + 4)
        ctx.open()
    }
    function addToEasel(eid, live) {
        const id = backend.addEaselItem(eid, JSON.stringify(captureItem(live)))
        capResult.path = ""
        openEasel(id)
    }

    // ================================================================ BOOST (ajustes por site)
    Rectangle {
        id: boostPanel
        property bool open: false
        property string host: ""
        property var b: ({})
        property bool zapping: false
        z: 33
        visible: open
        anchors { right: pageArea.right; top: pageArea.top; bottom: pageArea.bottom; margins: 12 }
        width: 330
        radius: 16
        color: win.card
        border.width: 1; border.color: win.hl(0.14)
        function show() {
            const it = win.curItem
            if (!it || !/^https?:/.test(it.url)) { toast.show("Abra um site para criar um Boost"); return }
            host = win.hostOf(it.url)
            b = Object.assign({ on: true, font: "", hue: 0, dark: false, css: "", js: "", zap: [] }, backend.boosts[host] || {})
            cssField.text = b.css || ""
            jsField.text = b.js || ""
            open = true
        }
        function save(runJs) {
            b = Object.assign({}, b)
            backend.setBoost(host, JSON.stringify(b))
            win.applyBoost(win.curView, !!runJs)
        }
        function stopZap() {
            if (!zapping) return
            zapping = false
            const v = win.curView
            if (v) v.runJavaScript("window.__orbeZapStop ? window.__orbeZapStop() : []", list => {
                const add = (list || []).filter(x => x && (boostPanel.b.zap || []).indexOf(x) < 0)
                boostPanel.b.zap = (boostPanel.b.zap || []).concat(add)
                boostPanel.save(false)
            })
        }
        onOpenChanged: if (!open) stopZap()
        Flickable {
            anchors { fill: parent; margins: 16 }
            contentHeight: boostCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: boostCol
                width: parent.width
                spacing: 12
                Item {
                    width: parent.width; height: 28
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Boost · " + boostPanel.host; color: t.fg; font.family: win.ui; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight; width: parent.width - 70 }
                    Rectangle {
                        id: bSw
                        anchors { right: bClose.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        width: 38; height: 22; radius: 11
                        color: boostPanel.b.on ? "#30d158" : win.hl(0.18)
                        Rectangle { width: 18; height: 18; radius: 9; color: "#ffffff"; y: 2; x: boostPanel.b.on ? 18 : 2; Behavior on x { NumberAnimation { duration: 140 } } }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { boostPanel.b.on = !boostPanel.b.on; boostPanel.save(false) } }
                    }
                    IconBtn {
                        id: bClose
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        small: true; glyph: "×"; onClicked: boostPanel.open = false
                    }
                }
                Text { text: "Só neste computador, só para você. Vale para todo o " + boostPanel.host + "."; width: parent.width; wrapMode: Text.WordWrap; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                // Zap
                Rectangle {
                    width: parent.width; height: 48; radius: 12
                    color: boostPanel.zapping ? Qt.rgba(1, 0.27, 0.23, 0.30) : zapMa.containsMouse ? win.hl(0.12) : win.hl(0.07)
                    border.width: boostPanel.zapping ? 1 : 0; border.color: "#ff6b61"
                    Column {
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        Text { text: boostPanel.zapping ? "⚡ Zap ligado: clique no que quer apagar" : "⚡ Zap: apagar partes do site"; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Text { text: boostPanel.zapping ? "clique aqui de novo para terminar" : ((boostPanel.b.zap || []).length + " parte(s) apagada(s)"); color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                    }
                    MouseArea {
                        id: zapMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (boostPanel.zapping) { boostPanel.stopZap(); return }
                            if (!win.curView) return
                            boostPanel.zapping = true
                            win.curView.runJavaScript(win.jsZap)
                        }
                    }
                }
                Btn {
                    text: "Trazer de volta as partes apagadas"
                    visible: (boostPanel.b.zap || []).length > 0
                    onClicked: { boostPanel.b.zap = []; boostPanel.save(false); win.curView && win.curView.reload() }
                }
                Text { text: "FONTE"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                Flow {
                    width: parent.width; spacing: 6
                    Repeater {
                        model: [{ l: "Do site", f: "" }, { l: "Inter", f: "Inter" }, { l: "Geist", f: "Geist" }, { l: "Serifada", f: "Georgia, serif" }, { l: "Mono", f: "JetBrains Mono, monospace" }]
                        Rectangle {
                            required property var modelData
                            readonly property bool sel: (boostPanel.b.font || "") === modelData.f
                            height: 28; radius: 14; width: fT.implicitWidth + 20
                            color: sel ? win.selBg : fMa.containsMouse ? win.hl(0.14) : win.hl(0.07)
                            Text { id: fT; anchors.centerIn: parent; text: modelData.l; color: parent.sel ? win.selFg : t.fgSoft; font.family: modelData.f ? modelData.f.split(",")[0] : win.ui; font.pixelSize: 12 }
                            MouseArea { id: fMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { boostPanel.b.font = modelData.f; boostPanel.save(false) } }
                        }
                    }
                }
                Text { text: "CORES"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                Item {
                    width: parent.width; height: 26
                    Rectangle {
                        id: hueBar
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        height: 10; radius: 5
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "#ff0000" }
                            GradientStop { position: 0.17; color: "#ffff00" }
                            GradientStop { position: 0.33; color: "#00ff00" }
                            GradientStop { position: 0.5; color: "#00ffff" }
                            GradientStop { position: 0.67; color: "#0000ff" }
                            GradientStop { position: 0.83; color: "#ff00ff" }
                            GradientStop { position: 1.0; color: "#ff0000" }
                        }
                    }
                    Rectangle {
                        width: 18; height: 18; radius: 9; color: "#ffffff"; border.width: 2; border.color: "#000000"
                        anchors.verticalCenter: parent.verticalCenter
                        x: (boostPanel.b.hue || 0) / 360 * (parent.width - width)
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
                        function set(mx) { boostPanel.b.hue = Math.round(Math.max(0, Math.min(1, mx / width)) * 360); boostPanel.b = Object.assign({}, boostPanel.b) }
                        onPressed: m => set(m.x)
                        onPositionChanged: m => { if (pressed) set(m.x) }
                        onReleased: boostPanel.save(false)
                    }
                }
                Row {
                    spacing: 8
                    Btn { text: boostPanel.b.dark ? "✓ Modo escuro" : "Modo escuro"; primary: !!boostPanel.b.dark; onClicked: { boostPanel.b.dark = !boostPanel.b.dark; boostPanel.save(false) } }
                    Btn { text: "Cores originais"; onClicked: { boostPanel.b.hue = 0; boostPanel.b.dark = false; boostPanel.save(false) } }
                }
                Text { text: "CSS"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                TextArea {
                    id: cssField
                    width: parent.width; height: 110
                    wrapMode: TextArea.Wrap
                    color: t.fg; font.family: "JetBrains Mono"; font.pixelSize: 11
                    placeholderText: "body { max-width: 900px; margin: auto }"
                    placeholderTextColor: t.fgFaint
                    background: Rectangle { radius: 10; color: win.hl(0.06) }
                    onTextChanged: if (activeFocus) { boostPanel.b.css = text; cssSave.restart() }
                    Timer { id: cssSave; interval: 500; onTriggered: boostPanel.save(false) }
                }
                Text { text: "JAVASCRIPT (roda quando a página carrega)"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                TextArea {
                    id: jsField
                    width: parent.width; height: 90
                    wrapMode: TextArea.Wrap
                    color: t.fg; font.family: "JetBrains Mono"; font.pixelSize: 11
                    placeholderText: "document.title = 'Foco'"
                    placeholderTextColor: t.fgFaint
                    background: Rectangle { radius: 10; color: win.hl(0.06) }
                    onTextChanged: if (activeFocus) { boostPanel.b.js = text; jsSave.restart() }
                    Timer { id: jsSave; interval: 600; onTriggered: { backend.setBoost(boostPanel.host, JSON.stringify(boostPanel.b)) } }
                }
                Row {
                    spacing: 8
                    Btn { text: "Rodar agora"; onClicked: boostPanel.save(true) }
                    Btn { text: "Apagar Boost"; onClicked: { backend.removeBoost(boostPanel.host); boostPanel.open = false; win.curView && win.curView.reload() } }
                }
            }
        }
    }
    function boostJs(b, withJs) {
        return "(function(){var b=" + JSON.stringify(b || { on: false }) + ";"
            + "var o=document.getElementById('__orbeBoost');if(o)o.remove();if(!b.on)return;"
            + "var css='';"
            + "if(b.font)css+='body *:not(code):not(pre):not(kbd):not(samp):not(i):not([class*=icon]):not([class*=Icon]):not(.material-icons):not(.material-symbols-outlined){font-family:'+b.font+' !important}';"
            + "if(b.zap&&b.zap.length)css+=b.zap.join(',')+'{display:none !important}';"
            + "var f=[],g=[];if(b.dark){f.push('invert(1) hue-rotate(180deg)');g.push('invert(1) hue-rotate(180deg)')}"
            + "if(b.hue){f.push('hue-rotate('+b.hue+'deg)');g.unshift('hue-rotate('+(-b.hue)+'deg)')}"
            + "if(f.length)css+='html{filter:'+f.join(' ')+' !important}img,video,picture,canvas,iframe,svg image{filter:'+g.join(' ')+' !important}';"
            + "if(b.dark)css+='html{background:#fff !important}';"
            + "css+=b.css||'';"
            + "var s=document.createElement('style');s.id='__orbeBoost';s.textContent=css;(document.head||document.documentElement).appendChild(s);"
            + (withJs ? "if(b.js){try{(new Function(b.js))()}catch(e){console.error('Boost:',e)}}" : "")
            + "})()"
    }
    function adCosmetic(v) {
        if (!backend.adblock || !v) return
        const h = hostOf(v.url.toString())
        if (!h || backend.adblockAllowed(h)) return
        v.runJavaScript("(function(){if(document.getElementById('__orbeAds'))return;var s=document.createElement('style');s.id='__orbeAds';"
            + "s.textContent='.adsbygoogle,ins.adsbygoogle,[id^=\"google_ads\"],[id^=\"div-gpt-ad\"],iframe[src*=\"doubleclick\"],iframe[src*=\"googlesyndication\"],"
            + ".ad-container,.ad-slot,.advertisement,[data-ad-slot],[aria-label=\"Publicidade\"],[aria-label=\"Advertisement\"]{display:none !important}';"
            + "(document.head||document.documentElement).appendChild(s)})()")
    }
    function applyBoost(v, withJs) {
        if (!v || typeof v.tabUid === "undefined") return
        const h = hostOf(v.url.toString())
        if (!h) return
        const b = backend.boostsOn ? backend.boosts[h] : null
        if (b || boostPanel.open || !backend.boostsOn) v.runJavaScript(boostJs(b || { on: false }, withJs))
    }
    readonly property string jsZap: "(function(){if(window.__orbeZapOn)return;window.__orbeZapOn=true;window.__orbeZapped=[];"
        + "var hl=document.createElement('div');hl.style.cssText='position:fixed;pointer-events:none;z-index:2147483647;border:2px solid #ff3b30;background:rgba(255,59,48,.18);border-radius:4px';document.documentElement.appendChild(hl);"
        + "function sel(e){var p=[];while(e&&e.nodeType===1&&e!==document.body&&e!==document.documentElement&&p.length<7){"
        + "if(e.id&&!/\\d{3,}/.test(e.id)){p.unshift('#'+CSS.escape(e.id));break}"
        + "var s=e.tagName.toLowerCase();var c=[].slice.call(e.classList).filter(function(x){return !/\\d{3,}/.test(x)}).slice(0,2).map(function(x){return '.'+CSS.escape(x)}).join('');"
        + "var i=1,q=e;while((q=q.previousElementSibling))if(q.tagName===e.tagName)i++;p.unshift(s+c+':nth-of-type('+i+')');e=e.parentElement}return p.join(' > ')}"
        + "function mv(ev){var r=ev.target.getBoundingClientRect();hl.style.left=r.left+'px';hl.style.top=r.top+'px';hl.style.width=r.width+'px';hl.style.height=r.height+'px'}"
        + "function ck(ev){ev.preventDefault();ev.stopPropagation();var t=ev.target;window.__orbeZapped.push(sel(t));t.style.setProperty('display','none','important')}"
        + "window.__orbeZapStop=function(){document.removeEventListener('mousemove',mv,true);document.removeEventListener('click',ck,true);hl.remove();window.__orbeZapOn=false;return window.__orbeZapped};"
        + "document.addEventListener('mousemove',mv,true);document.addEventListener('click',ck,true)})()"

    // ================================================================ BIBLIOTECA (downloads, capturas, quadros, notas, boosts)
    property var dlLive: []          // downloads em andamento nesta sessão
    Item {
        id: lib
        property bool open: false
        property int tab: 0
        anchors.fill: parent
        z: 52
        visible: opacity > 0
        opacity: open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 130 } }
        function show(k) { tab = k === undefined ? tab : k; open = true }
        function hide() { open = false; win.curView && win.curView.forceActiveFocus() }
        function size(n) { return n > 1e9 ? (n / 1e9).toFixed(1) + " GB" : n > 1e6 ? (n / 1e6).toFixed(1) + " MB" : n > 1e3 ? Math.round(n / 1e3) + " KB" : n + " B" }
        Shortcut { sequence: "Esc"; enabled: lib.open; onActivated: lib.hide() }
        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.35); MouseArea { anchors.fill: parent; onClicked: lib.hide() } }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.1)
            width: Math.min(760, parent.width - 60)
            height: parent.height * 0.78
            radius: 18
            color: win.card
            border.width: 1; border.color: win.hl(0.12)
            clip: true
            scale: lib.open ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }
            Row {
                id: libTabs
                x: 18; y: 16
                spacing: 4
                Text { text: "Biblioteca"; color: t.fg; font.family: win.ui; font.pixelSize: 17; font.weight: Font.DemiBold; rightPadding: 14; anchors.verticalCenter: parent.verticalCenter }
                Repeater {
                    model: ["Downloads", "Capturas", "Quadros", "Notas", "Boosts", "Chats"]
                    Rectangle {
                        required property string modelData
                        required property int index
                        readonly property bool sel: lib.tab === index
                        anchors.verticalCenter: parent.verticalCenter
                        height: 30; radius: 15; width: ltT.implicitWidth + 22
                        color: sel ? win.selBg : ltMa.containsMouse ? win.hl(0.12) : "transparent"
                        Text { id: ltT; anchors.centerIn: parent; text: modelData; color: parent.sel ? win.selFg : t.fgSoft; font.family: win.ui; font.pixelSize: 13; font.weight: Font.Medium }
                        MouseArea { id: ltMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: lib.tab = index }
                    }
                }
            }
            IconBtn {
                anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 15 }
                glyph: "×"; onClicked: lib.hide()
            }
            Item {
                id: libBody
                anchors { left: parent.left; right: parent.right; top: libTabs.bottom; bottom: libFoot.top; margins: 14; topMargin: 14 }

                // ---- Downloads
                ListView {
                    anchors.fill: parent
                    visible: lib.tab === 0
                    clip: true; spacing: 2
                    model: win.dlLive.concat(backend.downloadsList.map((d, i) => Object.assign({ i: i }, d)))
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    delegate: Rectangle {
                        id: dRow
                        required property var modelData
                        readonly property bool live: !!modelData.req
                        readonly property bool exists: live || backend.fileExists(modelData.path)
                        width: ListView.view.width; height: 52; radius: 10
                        color: dHover.hovered ? win.hl(0.07) : "transparent"
                        HoverHandler { id: dHover }
                        Text {
                            id: dIc
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            text: "⤓"; color: dRow.live ? t.blue : t.fgDim; font.pixelSize: 18
                        }
                        Column {
                            anchors { left: dIc.right; leftMargin: 12; right: dBtns.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            spacing: 4
                            Text { width: parent.width; text: dRow.modelData.name; elide: Text.ElideMiddle; color: dRow.exists ? t.fg : t.fgFaint; font.family: win.ui; font.pixelSize: 13; font.weight: Font.Medium; font.strikeout: !dRow.exists }
                            Rectangle {
                                visible: dRow.live
                                width: parent.width; height: 4; radius: 2; color: win.hl(0.12)
                                Rectangle { height: parent.height; radius: 2; color: t.blue; width: dRow.live && dRow.modelData.req.totalBytes > 0 ? parent.width * dRow.modelData.req.receivedBytes / dRow.modelData.req.totalBytes : parent.width * 0.1 }
                            }
                            Text {
                                width: parent.width
                                text: dRow.live ? (lib.size(dRow.modelData.req.receivedBytes) + (dRow.modelData.req.totalBytes > 0 ? " de " + lib.size(dRow.modelData.req.totalBytes) : "") + " · baixando")
                                                : (dRow.exists ? lib.size(dRow.modelData.size) : "arquivo apagado ou movido") + " · " + arch.ago(dRow.modelData.time) + " · " + win.hostOf(dRow.modelData.url)
                                elide: Text.ElideRight; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11
                            }
                        }
                        Row {
                            id: dBtns
                            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            spacing: 4
                            Btn { text: "Abrir"; visible: !dRow.live && dRow.exists; onClicked: backend.openPath(dRow.modelData.path) }
                            Btn { text: "Mostrar na pasta"; visible: !dRow.live && dRow.exists; onClicked: backend.showInFolder(dRow.modelData.path) }
                            Btn { text: "Cancelar"; visible: dRow.live; onClicked: dRow.modelData.req.cancel() }
                            IconBtn { small: true; glyph: "×"; visible: !dRow.live; tip: "Tirar da lista"; onClicked: backend.forgetDownload(dRow.modelData.i) }
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: parent.count === 0
                        text: "Nenhum download ainda"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 13
                    }
                }

                // ---- Capturas
                GridView {
                    anchors.fill: parent
                    visible: lib.tab === 1
                    clip: true
                    cellWidth: Math.floor(width / Math.max(1, Math.floor(width / 176))); cellHeight: 130
                    model: backend.captures
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    delegate: Item {
                        required property var modelData
                        width: GridView.view.cellWidth; height: 130
                        Rectangle {
                            anchors { fill: parent; margins: 5 }
                            radius: 10; clip: true
                            color: win.hl(0.05)
                            border.width: cHover.hovered ? 1 : 0; border.color: win.hl(0.4)
                            HoverHandler { id: cHover }
                            Image {
                                anchors { fill: parent; margins: 6 }
                                fillMode: Image.PreserveAspectFit
                                source: modelData.url
                                sourceSize: Qt.size(320, 240)
                                asynchronous: true
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { capResult.showFor(modelData.path, null); lib.hide() } }
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: parent.count === 0
                        text: "Nenhuma captura ainda · Ctrl+Shift+S captura uma área da página"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 13
                    }
                }

                // ---- Quadros
                Column {
                    anchors.fill: parent
                    visible: lib.tab === 2
                    spacing: 8
                    Btn { text: "+ Novo quadro"; primary: true; onClicked: { lib.hide(); win.openEasel(backend.newEasel("Novo quadro")) } }
                    ListView {
                        width: parent.width; height: parent.height - 44
                        clip: true; spacing: 2
                        model: backend.easels
                        delegate: Rectangle {
                            required property var modelData
                            width: ListView.view.width; height: 46; radius: 10
                            color: eHover.hovered ? win.hl(0.07) : "transparent"
                            HoverHandler { id: eHover }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { lib.hide(); win.openEasel(modelData.id) } }
                            Text {
                                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                                textFormat: Text.StyledText
                                text: "<b>" + win.esc(modelData.name) + "</b>&nbsp;&nbsp;<font color='" + t.fgFaint + "'>" + modelData.items.length + " itens · " + arch.ago(modelData.updated) + "</font>"
                                color: t.fg; font.family: win.ui; font.pixelSize: 13
                            }
                            IconBtn {
                                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                small: true
                                glyph: "×"
                                visible: eHover.hovered
                                tip: "Apagar quadro"
                                onClicked: backend.deleteEasel(modelData.id)
                            }
                        }
                    }
                }

                // ---- Notas
                Column {
                    anchors.fill: parent
                    visible: lib.tab === 3
                    spacing: 8
                    Btn { text: "+ Nova nota"; primary: true; onClicked: { lib.hide(); win.openNote(backend.newNote()) } }
                    ListView {
                        width: parent.width; height: parent.height - 44
                        clip: true; spacing: 2
                        model: backend.notes
                        delegate: Rectangle {
                            required property var modelData
                            width: ListView.view.width; height: 52; radius: 10
                            color: nHover.hovered ? win.hl(0.07) : "transparent"
                            HoverHandler { id: nHover }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { lib.hide(); win.openNote(modelData.id) } }
                            Column {
                                anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 44; verticalCenter: parent.verticalCenter }
                                Text { width: parent.width; text: modelData.title || (modelData.text.split("\n")[0] || "Nota sem título"); elide: Text.ElideRight; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
                                Text { width: parent.width; text: arch.ago(modelData.updated) + " · " + modelData.text.replace(/\s+/g, " ").slice(0, 120); elide: Text.ElideRight; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                            }
                            IconBtn {
                                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                small: true
                                glyph: "×"
                                visible: nHover.hovered
                                tip: "Apagar nota"
                                onClicked: backend.deleteNote(modelData.id)
                            }
                        }
                    }
                }

                // ---- Chats (com busca nas conversas)
                Column {
                    anchors.fill: parent
                    visible: lib.tab === 5
                    spacing: 8
                    Row {
                        spacing: 8
                        Btn { text: "+ Nova conversa"; primary: true; onClicked: { lib.hide(); win.openChatTab("") } }
                        TextField {
                            id: chatSearch
                            width: 300; height: 32
                            color: t.fg; font.family: win.ui; font.pixelSize: 12
                            leftPadding: 10
                            placeholderText: "Buscar nas conversas"
                            placeholderTextColor: t.fgFaint
                            background: Rectangle { radius: 9; color: win.hl(0.07) }
                        }
                    }
                    ListView {
                        width: parent.width; height: parent.height - 44
                        clip: true; spacing: 2
                        model: chatSearch.text.trim() ? JSON.parse(backend.chatSearch(chatSearch.text)) : backend.chats
                        delegate: Rectangle {
                            required property var modelData
                            width: ListView.view.width; height: 50; radius: 10
                            color: chHover.hovered ? win.hl(0.07) : "transparent"
                            HoverHandler { id: chHover }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { lib.hide(); win.openChatTab(modelData.id) } }
                            Column {
                                anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 44; verticalCenter: parent.verticalCenter }
                                Text { width: parent.width; text: "✦ " + modelData.title; elide: Text.ElideRight; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
                                Text { width: parent.width; text: arch.ago(modelData.updated) + (modelData.preview ? " · " + modelData.preview.replace(/\s+/g, " ") : ""); elide: Text.ElideRight; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                            }
                            IconBtn {
                                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                small: true; glyph: "×"; visible: chHover.hovered; tip: "Apagar conversa"
                                onClicked: backend.chatDelete(modelData.id)
                            }
                        }
                    }
                }

                // ---- Boosts
                ListView {
                    anchors.fill: parent
                    visible: lib.tab === 4
                    clip: true; spacing: 2
                    model: Object.keys(backend.boosts)
                    delegate: Rectangle {
                        required property string modelData
                        readonly property var bb: backend.boosts[modelData] || {}
                        width: ListView.view.width; height: 46; radius: 10
                        color: bHover.hovered ? win.hl(0.07) : "transparent"
                        HoverHandler { id: bHover }
                        Image {
                            id: bIc
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            width: 16
                            height: 16
                            sourceSize: Qt.size(32, 32)
                            source: backend.icons[modelData] || ""
                        }
                        Text {
                            anchors { left: bIc.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            textFormat: Text.StyledText
                            text: "<b>" + win.esc(modelData) + "</b>&nbsp;&nbsp;<font color='" + t.fgFaint + "'>"
                                  + [bb.font ? "fonte" : "", bb.hue ? "cor" : "", bb.dark ? "escuro" : "", bb.css ? "CSS" : "", bb.js ? "JS" : "", (bb.zap || []).length ? (bb.zap.length + " zaps") : ""].filter(x => x).join(" · ") + "</font>"
                            color: t.fg; font.family: win.ui; font.pixelSize: 13
                        }
                        Row {
                            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            spacing: 6
                            Btn { text: bb.on ? "Ligado" : "Desligado"; primary: !!bb.on; onClicked: backend.setBoost(modelData, JSON.stringify(Object.assign({}, bb, { on: !bb.on }))) }
                            IconBtn { small: true; glyph: "×"; tip: "Apagar Boost"; onClicked: backend.removeBoost(modelData) }
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: parent.count === 0
                        text: "Nenhum Boost · Ctrl+Shift+B num site para mudar cores, fonte ou apagar partes"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 13
                    }
                }
            }
            Item {
                id: libFoot
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 48
                Rectangle {
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    height: 1
                    color: win.hl(0.08)
                }
                Btn {
                    anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    text: "Abas arquivadas →"
                    onClicked: { lib.hide()
                    arch.show() }
                }
                Btn {
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    visible: lib.tab === 0 && backend.downloadsList.length > 0
                    text: "Limpar lista"; onClicked: backend.clearDownloads()
                }
            }
        }
    }

    // ================================================================ PRÉVIA DO GMAIL E DA AGENDA (mouse no atalho)
    Rectangle {
        id: preview
        property string kind: ""          // "mail" | "cal"
        property var pin: null
        property var mail: null
        property var cal: []
        property real anchorY: 0
        z: 85
        visible: kind !== ""
        x: sidebar.x + sidebar.width + 8
        y: Math.max(8, Math.min(win.height - height - 8, anchorY - 20))
        width: 360
        height: prevCol.implicitHeight + 24
        radius: 16
        color: win.card
        border.width: 1; border.color: win.hl(0.14)
        function want(p, item) {
            const h = win.hostOf(p.url)
            const k = h === "mail.google.com" ? "mail" : h === "calendar.google.com" ? "cal" : ""
            if (!k) return
            pendingPin = p; pendingKind = k
            pendingY = item.mapToItem(win.contentItem, 0, 0).y
            prevShow.restart(); prevHide.stop()
        }
        property var pendingPin: null
        property string pendingKind: ""
        property real pendingY: 0
        function leave() { prevShow.stop(); prevHide.restart() }
        Timer {
            id: prevShow; interval: 550
            onTriggered: {
                preview.pin = preview.pendingPin; preview.anchorY = preview.pendingY; preview.kind = preview.pendingKind
                if (preview.kind === "mail") backend.requestMailPreview()
                else preview.cal = JSON.parse(backend.calendarPreview())
            }
        }
        Timer { id: prevHide; interval: 300; onTriggered: if (!prevHover.hovered) preview.kind = "" }
        HoverHandler { id: prevHover; onHoveredChanged: hovered ? prevHide.stop() : prevHide.restart() }
        Connections {
            target: backend
            function onMailPreviewReady(text) { try { preview.mail = JSON.parse(text) } catch (e) {} }
        }
        function hhmm(ms) { const d = new Date(ms); return ("0" + d.getHours()).slice(-2) + ":" + ("0" + d.getMinutes()).slice(-2) }
        function when(ms) {
            const d = new Date(ms), n = new Date()
            if (d.toDateString() === n.toDateString()) return hhmm(ms)
            const tm = new Date(n.getTime() + 86400000)
            if (d.toDateString() === tm.toDateString()) return "amanhã " + hhmm(ms)
            return d.getDate() + "/" + (d.getMonth() + 1)
        }
        function openThread(id) {
            const p = pin
            kind = ""
            win.openPin(p)
            const v = win.views["pin:" + p.url]
            if (v) v.url = "https://mail.google.com/mail/u/0/#inbox/" + id
        }
        Column {
            id: prevCol
            x: 12; y: 12; width: parent.width - 24
            spacing: 4
            Item {
                width: parent.width; height: 28
                Text {
                    anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
                    text: preview.kind === "mail" ? "Gmail" + (preview.mail && preview.mail.ok ? "  ·  " + preview.mail.unread + " não lidas" : "") : "Agenda · próximos"
                    color: t.fg; font.family: win.ui; font.pixelSize: 14; font.weight: Font.DemiBold
                }
                Btn {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: "Abrir"; onClicked: { const p = preview.pin; preview.kind = ""; win.openPin(p) }
                }
            }
            // e-mails
            Text {
                visible: preview.kind === "mail" && (!preview.mail || !preview.mail.ok)
                width: parent.width; leftPadding: 4; topPadding: 6; bottomPadding: 6; wrapMode: Text.WordWrap
                text: !preview.mail ? "Carregando…" : (preview.mail.error || "")
                color: t.fgFaint; font.family: win.ui; font.pixelSize: 12
            }
            Text {
                visible: preview.kind === "mail" && preview.mail !== null && preview.mail.ok && preview.mail.threads.length === 0
                leftPadding: 4; topPadding: 6; bottomPadding: 6
                text: "Nada novo na caixa principal ✓"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 12
            }
            Repeater {
                model: preview.kind === "mail" && preview.mail && preview.mail.ok ? preview.mail.threads : []
                Rectangle {
                    required property var modelData
                    width: prevCol.width; height: 58; radius: 10
                    color: tmHover.hovered ? win.hl(0.08) : "transparent"
                    HoverHandler { id: tmHover }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: preview.openThread(modelData.id) }
                    Column {
                        anchors { left: parent.left; leftMargin: 8; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        spacing: 1
                        Item {
                            width: parent.width; height: 17
                            Text { anchors.left: parent.left; width: parent.width - 50; text: modelData.from; elide: Text.ElideRight; color: t.fg; font.family: win.ui; font.pixelSize: 12; font.weight: Font.DemiBold }
                            Text { anchors.right: parent.right; text: preview.when(modelData.time * 1000); color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                        }
                        Text { width: parent.width; text: modelData.subject; elide: Text.ElideRight; color: t.fgSoft; font.family: win.ui; font.pixelSize: 12 }
                        Text { width: parent.width; text: modelData.snippet; elide: Text.ElideRight; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                    }
                }
            }
            // agenda
            Text {
                visible: preview.kind === "cal" && preview.cal.length === 0
                leftPadding: 4; topPadding: 6; bottomPadding: 6
                text: "Nada mais na agenda"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 12
            }
            Repeater {
                model: preview.kind === "cal" ? preview.cal : []
                Rectangle {
                    required property var modelData
                    readonly property bool now: modelData.start <= Date.now() && Date.now() < modelData.end
                    width: prevCol.width; height: 48; radius: 10
                    color: now ? Qt.rgba(0.04, 0.52, 1, 0.16) : "transparent"
                    Rectangle { x: 6; anchors.verticalCenter: parent.verticalCenter; width: 3; height: 30; radius: 1.5; color: t.blue }
                    Column {
                        anchors { left: parent.left; leftMargin: 18; right: joinBtn.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        Text { width: parent.width; text: modelData.title; elide: Text.ElideRight; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Text { width: parent.width; text: (parent.parent.now ? "agora · até " + preview.hhmm(modelData.end) : preview.when(modelData.start) + "–" + preview.hhmm(modelData.end)) + (modelData.location ? " · " + modelData.location : ""); elide: Text.ElideRight; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                    }
                    Btn {
                        id: joinBtn
                        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        visible: modelData.link !== ""
                        primary: parent.now
                        text: "Entrar"
                        onClicked: { preview.kind = ""; win.newTab(modelData.link) }
                    }
                }
            }
        }
    }

    // ================================================================ RESUMO DO LINK (Shift + mouse no link)
    Rectangle {
        id: linkSum
        property string url: ""
        property var info: null
        property string pending: ""
        z: 39
        visible: url !== ""
        anchors { horizontalCenter: pageArea.horizontalCenter; bottom: pageArea.bottom; bottomMargin: 44 }
        width: Math.min(520, pageArea.width - 40)
        height: lsCol.implicitHeight + 28
        radius: 16
        color: win.card
        border.width: 1; border.color: win.hl(0.16)
        function hovered(u) {
            if (!u) { if (url) lsHide.restart(); lsAsk.stop(); return }
            if (u === url) { lsHide.stop(); return }
            if (!/^https?:/.test(u) || !backend.hasAI || !backend.shiftDown()) return
            pending = u
            lsAsk.restart()
        }
        Timer {
            id: lsAsk; interval: 300
            onTriggered: { linkSum.url = linkSum.pending; linkSum.info = null; lsHide.stop(); backend.summarizeLink(linkSum.url) }
        }
        Timer { id: lsHide; interval: 1400; onTriggered: if (!lsHover.hovered) linkSum.url = "" }
        HoverHandler { id: lsHover; onHoveredChanged: hovered ? lsHide.stop() : lsHide.restart() }
        Connections {
            target: backend
            function onLinkSummaryReady(u, text) { if (u === linkSum.url) { try { linkSum.info = JSON.parse(text) } catch (e) {} } }
        }
        Column {
            id: lsCol
            x: 14; y: 14; width: parent.width - 28
            spacing: 8
            Row {
                spacing: 8
                Image { width: 16; height: 16; sourceSize: Qt.size(32, 32); source: backend.icons[win.hostOf(linkSum.url)] || ""; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    width: lsCol.width - 24
                    text: linkSum.info && linkSum.info.title ? linkSum.info.title : win.hostOf(linkSum.url)
                    elide: Text.ElideRight; color: t.fg; font.family: win.ui; font.pixelSize: 14; font.weight: Font.DemiBold
                }
            }
            Text {
                width: parent.width; wrapMode: Text.WordWrap
                text: !linkSum.info ? "✦ Lendo a página…" : (linkSum.info.text || ("Não deu para resumir: " + (linkSum.info.error || "")))
                color: linkSum.info && linkSum.info.text ? t.fgSoft : t.fgFaint; font.family: win.ui; font.pixelSize: 13; lineHeight: 1.25
            }
            Row {
                spacing: 6
                Btn { text: "Abrir"; onClicked: { const u = linkSum.url; linkSum.url = ""; win.navigate(u, false) } }
                Btn { text: "Abrir por cima"; onClicked: { const u = linkSum.url; linkSum.url = ""; win.openPeek(u, win.curView ? win.curView.profile : null) } }
                Btn { text: "Nova aba"; onClicked: { const u = linkSum.url; linkSum.url = ""; win.newTab(u, true) } }
            }
        }
    }

    // ================================================================ PERGUNTAR À PÁGINA
    Rectangle {
        id: askPanel
        property bool open: false
        z: 33
        visible: open
        anchors { right: pageArea.right; top: pageArea.top; bottom: pageArea.bottom; margins: 12 }
        width: 400
        radius: 16
        color: win.card
        border.width: 1; border.color: win.hl(0.14)
        function show(q) {
            if (!backend.hasAI) { toast.show("Falta a chave da IA (~/.config/orbe/anthropic.key)"); return }
            boostPanel.open = false
            open = true
            sidePane.focusInput()
            if (q) sidePane.ask(q)
        }
        ChatPane {
            id: sidePane
            anchors.fill: parent
            onCloseRequested: askPanel.open = false
            onOpenAsTab: id => { askPanel.open = false; win.openChatTab(id) }
        }
    }

    // ================================================================ JANELINHA DE EXTENSÃO
    Popup {
        id: extPop
        property string url: ""
        z: 86
        padding: 0
        width: 400; height: 580
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onClosed: url = ""
        background: Rectangle { radius: 14; color: "#ffffff"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.2) }
        contentItem: Item {
            clip: true
            WebEngineView {
                anchors.fill: parent
                profile: win.profile
                url: extPop.url
                visible: extPop.url !== ""
                onNewWindowRequested: r => { const x = win.newTab("about:blank", false, true); r.openIn(win.views[x.uid]); extPop.close() }
            }
        }
        function show(u, item) {
            url = u
            const p = (item || sidebar).mapToItem(Overlay.overlay, 0, 0)
            x = Math.min(p.x, win.width - width - 8)
            y = Math.min(p.y + (item ? item.height + 6 : 60), win.height - height - 8)
            open()
        }
    }
    function openExtensionMenu(item) {
        const ex = backend.extensions.filter(e => e.enabled)
        const items = ex.map(e => ({ label: e.name + (e.popup ? "" : "  (sem janelinha)"), off: !e.popup, act: () => extPop.show(e.popup, item) }))
        items.push({ label: "Gerenciar extensões…", act: () => settings.show("ext") })
        ctx.renaming = false
        ctx.items = items
        ctx.place(item, 0, item.height + 4)
        ctx.open()
    }

    // ================================================================ AJUSTES
    Item {
        id: settings
        property bool open: false
        property var importResult: null
        anchors.fill: parent
        z: 53
        visible: opacity > 0
        opacity: open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 130 } }
        property string cat: "geral"
        property int editSpace: 0
        readonly property var cats: [
            { id: "geral", l: "Geral", ic: "⚙" }, { id: "abas", l: "Abas", ic: "▢" }, { id: "privacidade", l: "Privacidade", ic: "✋" },
            { id: "espacos", l: "Espaços", ic: "◐" }, { id: "apps", l: "Apps", ic: "▣" }, { id: "skills", l: "Skills", ic: "✦" },
            { id: "atalhos", l: "Atalhos", ic: "⌨" }, { id: "avancado", l: "Avançado", ic: "⚗" }]
        function show(section) {
            if (section === "ext") section = "apps"
            if (section) cat = section
            if (cat === "espacos" && section) editSpace = Math.max(0, Math.min(editSpace, win.spaces.length - 1))
            open = true
            setFlick.contentY = 0
        }
        function hide() { open = false; win.curView && win.curView.forceActiveFocus() }
        Shortcut { sequence: "Esc"; enabled: settings.open; onActivated: settings.hide() }
        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.35); MouseArea { anchors.fill: parent; onClicked: settings.hide() } }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.08)
            width: Math.min(940, parent.width - 60)
            height: Math.min(parent.height * 0.86, 720)
            radius: 22
            color: win.card
            border.width: 1; border.color: win.hl(0.12)
            clip: true
            scale: settings.open ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }
            // menu à esquerda
            Rectangle {
                id: setNav
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 8 }
                width: 220; radius: 16
                color: win.hl(0.04)
                Column {
                    x: 10; y: 44; width: parent.width - 20
                    spacing: 2
                    Repeater {
                        model: settings.cats
                        Rectangle {
                            required property var modelData
                            readonly property bool sel: settings.cat === modelData.id
                            width: parent.width; height: 36; radius: 10
                            color: sel ? win.hl(0.12) : navMa.containsMouse ? win.hl(0.06) : "transparent"
                            Text { id: navIc; x: 12; anchors.verticalCenter: parent.verticalCenter; width: 20; text: modelData.ic; color: parent.sel ? t.blue : t.fgDim; font.pixelSize: 14 }
                            Text {
                                anchors { left: navIc.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                text: modelData.l
                                color: parent.sel ? t.blue : t.fg
                                font.family: win.ui
                                font.pixelSize: 14
                                font.weight: parent.sel ? Font.DemiBold : Font.Normal
                            }
                            MouseArea { id: navMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { settings.cat = modelData.id; setFlick.contentY = 0 } }
                        }
                    }
                }
                Text {
                    anchors { left: parent.left; bottom: parent.bottom; margins: 16 }
                    width: parent.width - 32; wrapMode: Text.WordWrap
                    text: "Orbe Navegador · motor Chromium " + backend.chromeVersion.split(".")[0]
                    color: t.fgFaint; font.family: win.ui; font.pixelSize: 11
                }
            }
            Item {
                id: setHead
                anchors { left: setNav.right; right: parent.right; top: parent.top; margins: 18; leftMargin: 22 }
                height: 36
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    IconBtn {
                        visible: settings.cat === "espacos"; glyph: "‹"; big: true; enabled: settings.editSpace > 0
                        onClicked: settings.editSpace--
                    }
                    IconBtn {
                        visible: settings.cat === "espacos"; glyph: "›"; big: true; enabled: settings.editSpace < win.spaces.length - 1
                        onClicked: settings.editSpace++
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: settings.cat === "espacos" ? 6 : 0
                        text: settings.cat === "espacos" ? "Editar espaço" + (win.spaces[settings.editSpace] ? " · " + win.spaces[settings.editSpace].name : "")
                              : (settings.cats.find(c => c.id === settings.cat) || { l: "Ajustes" }).l
                        color: t.fg; font.family: win.ui; font.pixelSize: 18; font.weight: Font.DemiBold
                    }
                }
                IconBtn {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    glyph: "×"; onClicked: settings.hide()
                }
            }
            Flickable {
                id: setFlick
                anchors { left: setNav.right; right: parent.right; top: setHead.bottom; bottom: parent.bottom; margins: 18; leftMargin: 22; topMargin: 14 }
                contentHeight: setCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Column {
                    id: setCol
                    width: parent.width
                    spacing: 10

                    // ---- espaço (como "Edit Profile" do Dia)
                    Column {
                        id: spEdit
                        width: parent.width
                        spacing: 14
                        visible: settings.cat === "espacos"
                        readonly property var sp: win.spaces[settings.editSpace] || null
                        property bool confirmDel: false
                        Rectangle {
                            width: parent.width; height: spRows.implicitHeight + 8; radius: 14
                            color: win.hl(0.04); border.width: 1; border.color: win.hl(0.08)
                            Column {
                                id: spRows
                                x: 14; y: 4; width: parent.width - 28
                                Item {
                                    width: parent.width; height: 48
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Nome do espaço"; color: t.fg; font.family: win.ui; font.pixelSize: 13 }
                                    TextField {
                                        id: spName
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        width: 200; height: 32
                                        text: spEdit.sp ? spEdit.sp.name : ""
                                        color: t.fg; font.family: win.ui; font.pixelSize: 13; leftPadding: 10
                                        background: Rectangle { radius: 8; color: win.light ? "#ffffff" : win.hl(0.08); border.width: 1; border.color: win.hl(0.10) }
                                        onTextEdited: if (text.trim()) win.setSpace(settings.editSpace, "name", text.trim().slice(0, 24))
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: win.hl(0.08) }
                                Item {
                                    width: parent.width; height: 52
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Cor do tema"; color: t.fg; font.family: win.ui; font.pixelSize: 13 }
                                    Row {
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        spacing: 7
                                        Repeater {
                                            model: ["", "lima", "mar", "ceu", "indigo", "uva", "ambar", "rosa", "coral", "noite", "grafite"]
                                            Rectangle {
                                                id: swt
                                                required property string modelData
                                                readonly property var c: win.spaceColors[modelData] || null
                                                readonly property bool sel: spEdit.sp !== null && (spEdit.sp.color || "") === modelData
                                                width: 24; height: 24; radius: 12
                                                color: c ? c[0] : (win.light ? "#eeeeee" : win.hl(0.15))
                                                border.width: sel ? 2 : (c ? 0 : 1); border.color: sel ? t.fg : win.hl(0.2)
                                                Text { anchors.centerIn: parent; visible: swt.sel && swt.c !== null; text: "⟋"; color: "#ffffff"; font.pixelSize: 12; font.weight: Font.Bold }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: { if (swt.sel && swt.c) dialPop.openAt(swt); else win.setSpace(settings.editSpace, "color", swt.modelData) }
                                                }
                                            }
                                        }
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: win.hl(0.08) }
                                Item {
                                    width: parent.width; height: spIcons.height + 20
                                    Text { y: 14; text: "Ícone"; color: t.fg; font.family: win.ui; font.pixelSize: 13 }
                                    Flow {
                                        id: spIcons
                                        anchors { right: parent.right; top: parent.top; topMargin: 10 }
                                        width: Math.min(parent.width - 120, 12 * 32)
                                        spacing: 4
                                        Repeater {
                                            model: ["", "💼", "🏠", "📚", "🎓", "🇬🇧", "💬", "🎨", "🎵", "🎮", "💡", "⭐", "🔥", "🌿", "☕", "🧪", "📈", "🛒", "✈️", "🏋️", "❤️", "🐾", "🚀", "📝"]
                                            Rectangle {
                                                required property string modelData
                                                readonly property bool sel: spEdit.sp !== null && (spEdit.sp.icon || "") === modelData
                                                width: 28; height: 28; radius: 8
                                                color: sel ? win.hl(0.20) : spiMa.containsMouse ? win.hl(0.10) : "transparent"
                                                Text { anchors.centerIn: parent; text: modelData || "∅"; color: t.fgDim; font.pixelSize: modelData ? 15 : 12 }
                                                MouseArea { id: spiMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.setSpace(settings.editSpace, "icon", modelData) }
                                            }
                                        }
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: win.hl(0.08) }
                                Item {
                                    width: parent.width; height: 52
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        Text { text: "Contas separadas"; color: t.fg; font.family: win.ui; font.pixelSize: 13 }
                                        Text { text: "logins e cookies só deste espaço"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                                    }
                                    Rectangle {
                                        id: sepSw
                                        readonly property bool on: spEdit.sp !== null && !!spEdit.sp.separate
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        width: 38; height: 22; radius: 11
                                        color: on ? "#30d158" : win.hl(0.18)
                                        Rectangle { width: 18; height: 18; radius: 9; color: "#ffffff"; y: 2; x: sepSw.on ? 18 : 2; Behavior on x { NumberAnimation { duration: 160 } } }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.toggleSeparate(settings.editSpace) }
                                    }
                                }
                            }
                        }
                        Text { text: "Dados"; color: t.fg; font.family: win.ui; font.pixelSize: 14; font.weight: Font.DemiBold; topPadding: 4 }
                        Rectangle {
                            width: parent.width; height: dataRows.implicitHeight + 8; radius: 14
                            color: win.hl(0.04); border.width: 1; border.color: win.hl(0.08)
                            Column {
                                id: dataRows
                                x: 14; y: 4; width: parent.width - 28
                                Repeater {
                                    model: [
                                        { ic: "🔒", bg: "#3478f6", l: "Privacidade e bloqueio de anúncios", act: "priv" },
                                        { ic: "🔑", bg: "#34c759", l: "Senhas (o Orbe não guarda senhas)", act: "" },
                                        { ic: "🗄", bg: "#f2c230", l: "Abas arquivadas", act: "arch" },
                                        { ic: "🔔", bg: "#ff9f43", l: "Notificações dos sites (pedidas na hora)", act: "" }
                                    ]
                                    Item {
                                        required property var modelData
                                        required property int index
                                        width: dataRows.width; height: 46
                                        Rectangle { visible: index > 0; width: parent.width; height: 1; color: win.hl(0.08) }
                                        Rectangle {
                                            id: dIc2
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 22; height: 22; radius: 6; color: modelData.bg
                                            Text { anchors.centerIn: parent; text: modelData.ic; font.pixelSize: 11 }
                                        }
                                        Text {
                                            anchors { left: dIc2.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                            text: modelData.l
                                            color: t.fg
                                            font.family: win.ui
                                            font.pixelSize: 13
                                        }
                                        Text {
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            visible: modelData.act !== ""
                                            text: "›"
                                            color: t.fgFaint
                                            font.pixelSize: 16
                                        }
                                        MouseArea {
                                            anchors.fill: parent; enabled: modelData.act !== ""; cursorShape: Qt.PointingHandCursor
                                            onClicked: { if (modelData.act === "priv") settings.cat = "privacidade"; else if (modelData.act === "arch") { settings.hide(); arch.show() } }
                                        }
                                    }
                                }
                            }
                        }
                        Item {
                            width: parent.width; height: 40
                            Row {
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                spacing: 10
                                Btn {
                                    text: "Limpar dados…"
                                    onClicked: { const sp = spEdit.sp; if (sp) backend.clearProfileData(win.profileOfSpace(sp)) }
                                }
                                Rectangle {
                                    visible: win.spaces.length > 1
                                    height: 32; radius: 16; width: delT.implicitWidth + 28
                                    color: delMa.containsMouse ? Qt.rgba(1, 0.27, 0.23, 0.18) : win.hl(0.06)
                                    Text { id: delT; anchors.centerIn: parent; text: spEdit.confirmDel ? "Clique de novo para apagar" : "Apagar espaço…"; color: "#ff453a"; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
                                    MouseArea {
                                        id: delMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: { if (!spEdit.confirmDel) { spEdit.confirmDel = true; return } spEdit.confirmDel = false; const k = settings.editSpace; settings.editSpace = 0; win.deleteSpace(k) }
                                        onExited: spEdit.confirmDel = false
                                    }
                                }
                            }
                        }
                    }
                    Column {
                        width: parent.width
                        spacing: 10
                        visible: settings.cat === "geral"
                        // ---- conta Google
                        Text { text: "CONTA GOOGLE"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                        Text {
                            width: parent.width; wrapMode: Text.WordWrap
                            text: "Entre uma vez e o Gmail, a Agenda, o Drive e o YouTube ficam logados. Vale para o espaço “" + win.space.name + "”"
                                  + (win.space.separate ? " (que tem contas separadas)." : " e para todos os espaços sem contas separadas.")
                            color: t.fgDim; font.family: win.ui; font.pixelSize: 12
                        }
                        Row {
                            spacing: 8
                            Btn { text: "Entrar com o Google"; primary: true; onClicked: { settings.hide(); win.newTab("https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmyaccount.google.com%2F") } }
                            Btn { text: "Adicionar outra conta"; onClicked: { settings.hide(); win.newTab("https://accounts.google.com/AddSession?continue=https%3A%2F%2Fmyaccount.google.com%2F") } }
                            Btn { text: "Ver minha conta"; onClicked: { settings.hide(); win.newTab("https://myaccount.google.com/") } }
                            Btn { text: "Sair"; onClicked: { settings.hide(); win.newTab("https://accounts.google.com/Logout") } }
                        }

                        // ---- aparência
                        Text { text: "APARÊNCIA"; topPadding: 10; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                        Row {
                            spacing: 8
                            Text { anchors.verticalCenter: parent.verticalCenter; width: 70; text: "Modo"; color: t.fgDim; font.family: win.ui; font.pixelSize: 12 }
                            Repeater {
                                model: [{ v: "orbe", l: "☾  Escuro" }, { v: "dia", l: "☀  Claro" }]
                                Rectangle {
                                    required property var modelData
                                    readonly property bool sel: backend.look === modelData.v
                                    height: 30; radius: 15; width: lkT.implicitWidth + 24
                                    color: sel ? win.selBg : lkMa.containsMouse ? win.hl(0.12) : win.hl(0.06)
                                    Text { id: lkT; anchors.centerIn: parent; text: modelData.l; color: parent.sel ? win.selFg : t.fgSoft; font.family: win.ui; font.pixelSize: 12; font.weight: Font.Medium }
                                    MouseArea { id: lkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.setLook(modelData.v) }
                                }
                            }
                        }
                        Row {
                            spacing: 8
                            Text { anchors.verticalCenter: parent.verticalCenter; width: 70; text: "Abas"; color: t.fgDim; font.family: win.ui; font.pixelSize: 12 }
                            Repeater {
                                model: [{ v: false, l: "Na lateral" }, { v: true, l: "No topo" }]
                                Rectangle {
                                    required property var modelData
                                    readonly property bool sel: backend.tabsTop === modelData.v
                                    height: 30; radius: 15; width: tbT.implicitWidth + 24
                                    color: sel ? win.selBg : tbMa.containsMouse ? win.hl(0.12) : win.hl(0.06)
                                    Text { id: tbT; anchors.centerIn: parent; text: modelData.l; color: parent.sel ? win.selFg : t.fgSoft; font.family: win.ui; font.pixelSize: 12; font.weight: Font.Medium }
                                    MouseArea { id: tbMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.setTabsTop(modelData.v) }
                                }
                            }
                        }
                        SetRow {
                            title: "Abrir o Brief da manhã sozinho"
                            sub: "uma vez por dia, na primeira vez que você abrir o navegador depois das 5h (usa a IA: centavos por dia)"
                            on: backend.briefAuto
                            onToggled: backend.setBriefAuto(!backend.briefAuto)
                        }
                        Text { width: parent.width; wrapMode: Text.WordWrap; text: "Modo foco (só a página): Ctrl+Shift+F. A cor e a intensidade de cada espaço ficam no botão direito do espaço."; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                    }
                    Column {
                        width: parent.width
                        spacing: 10
                        visible: settings.cat === "abas"
                        SetRow {
                            title: "Abrir novas abas no topo da lista"
                            sub: "como no Arc/Dia (desligado: abre logo abaixo da aba atual)"
                            on: backend.newTop
                            onToggled: backend.setNewTop(!backend.newTop)
                        }

                        Text { text: "GUARDAR ABAS SOLTAS SEM USO HÁ"; topPadding: 6; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                        Row {
                            spacing: 6
                            Repeater {
                                model: [{ h: 12, l: "12 h" }, { h: 24, l: "1 dia" }, { h: 168, l: "7 dias" }, { h: 720, l: "30 dias" }, { h: 0, l: "nunca" }]
                                Rectangle {
                                    required property var modelData
                                    readonly property bool sel: backend.archiveHours === modelData.h
                                    height: 28; radius: 14; width: arT.implicitWidth + 20
                                    color: sel ? win.selBg : arMa.containsMouse ? win.hl(0.12) : win.hl(0.06)
                                    Text { id: arT; anchors.centerIn: parent; text: modelData.l; color: parent.sel ? win.selFg : t.fgSoft; font.family: win.ui; font.pixelSize: 12 }
                                    MouseArea { id: arMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.setArchiveHours(modelData.h) }
                                }
                            }
                        }
                        Text { text: "ABAS DORMEM (liberam memória) DEPOIS DE"; topPadding: 6; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                        Row {
                            spacing: 6
                            Repeater {
                                model: [{ m: 15, l: "15 min" }, { m: 30, l: "30 min" }, { m: 60, l: "1 h" }, { m: 180, l: "3 h" }, { m: 0, l: "nunca" }]
                                Rectangle {
                                    required property var modelData
                                    readonly property bool sel: backend.sleepMinutes === modelData.m
                                    height: 28; radius: 14; width: slT.implicitWidth + 20
                                    color: sel ? win.selBg : slMa.containsMouse ? win.hl(0.12) : win.hl(0.06)
                                    Text { id: slT; anchors.centerIn: parent; text: modelData.l; color: parent.sel ? win.selFg : t.fgSoft; font.family: win.ui; font.pixelSize: 12 }
                                    MouseArea { id: slMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.setSleepMinutes(modelData.m) }
                                }
                            }
                        }
                        Text { width: parent.width; wrapMode: Text.WordWrap; text: "Abas dormindo aparecem mais apagadas e voltam como estavam ao clicar. As que tocam som e as da tela dividida não dormem."; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                        Row {
                            spacing: 8
                            Btn { text: "Abas arquivadas…"; onClicked: { settings.hide(); arch.show() } }
                            Btn { text: "✦ Dar nomes curtos às abas (IA)"; onClicked: win.renameAllAI() }
                        }
                    }
                    Column {
                        width: parent.width
                        spacing: 10
                        visible: settings.cat === "atalhos"
                        // ---- atalhos de teclado
                        Text { text: "ATALHOS DE TECLADO (clique e aperte a nova combinação)"; topPadding: 10; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                        Grid {
                            columns: 2; columnSpacing: 10; rowSpacing: 4
                            width: parent.width
                            Repeater {
                                model: win.keyActions
                                Rectangle {
                                    required property var modelData
                                    width: (setCol.width - 10) / 2; height: 32; radius: 9
                                    color: win.recordingKey === modelData.id ? win.hl(0.16) : kMa.containsMouse ? win.hl(0.08) : win.hl(0.04)
                                    border.width: win.recordingKey === modelData.id ? 1 : 0; border.color: t.blue
                                    Text { x: 10; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 120; text: modelData.label; elide: Text.ElideRight; color: t.fgSoft; font.family: win.ui; font.pixelSize: 12 }
                                    Text {
                                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                        text: win.recordingKey === modelData.id ? "aperte…" : win.keyOf(modelData.id)
                                        color: backend.keys[modelData.id] ? t.blue : t.fgDim; font.family: win.ui; font.pixelSize: 11; font.weight: Font.DemiBold
                                    }
                                    MouseArea { id: kMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.recordingKey = modelData.id; keyGrab.forceActiveFocus() } }
                                }
                            }
                        }
                        Item {
                            id: keyGrab
                            width: 1; height: 1
                            Keys.onPressed: e => {
                                if (!win.recordingKey) return
                                e.accepted = true
                                if (e.key === Qt.Key_Escape) { win.recordingKey = ""; return }
                                const n = win.keyName(e)
                                if (!n) return
                                const clash = win.keyActions.find(k => k.id !== win.recordingKey && win.keyOf(k.id) === n)
                                if (clash) { toast.show(n + " já é de “" + clash.label + "”"); return }
                                backend.setKey(win.recordingKey, n)
                                toast.show("Atalho salvo: " + n)
                                win.recordingKey = ""
                            }
                        }
                        Btn { text: "Restaurar atalhos padrão"; visible: Object.keys(backend.keys).length > 0; onClicked: backend.resetKeys() }
                    }
                    Column {
                        width: parent.width
                        spacing: 10
                        visible: settings.cat === "skills"
                        // ---- skills do Chat
                        Text { text: "SKILLS DO CHAT (use com / no Chat)"; topPadding: 10; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                        Flow {
                            width: parent.width; spacing: 6
                            Repeater {
                                model: backend.skills
                                Rectangle {
                                    required property var modelData
                                    readonly property bool mine: index >= 7
                                    required property int index
                                    height: 28; radius: 14; width: skn.implicitWidth + (mine ? 34 : 20)
                                    color: win.hl(0.07)
                                    Text { id: skn; x: 10; anchors.verticalCenter: parent.verticalCenter; text: "/" + modelData.name; color: t.fgSoft; font.family: win.ui; font.pixelSize: 12 }
                                    Text {
                                        visible: parent.mine
                                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                        text: "×"; color: t.fgDim; font.pixelSize: 12
                                        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: backend.removeSkill(modelData.name) }
                                    }
                                    ToolTip.visible: skMa.containsMouse; ToolTip.text: modelData.prompt; ToolTip.delay: 400
                                    MouseArea { id: skMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                                }
                            }
                        }
                        Row {
                            spacing: 8
                            TextField {
                                id: skName
                                width: 130; height: 32
                                color: t.fg; font.family: win.ui; font.pixelSize: 12; leftPadding: 10
                                placeholderText: "nome (ex.: feedback)"; placeholderTextColor: t.fgFaint
                                background: Rectangle { radius: 9; color: win.hl(0.07) }
                            }
                            TextField {
                                id: skPrompt
                                width: setCol.width - 130 - 90 - 16; height: 32
                                color: t.fg; font.family: win.ui; font.pixelSize: 12; leftPadding: 10
                                placeholderText: "o que a skill faz (ex.: dê feedback sobre a redação do aluno…)"; placeholderTextColor: t.fgFaint
                                background: Rectangle { radius: 9; color: win.hl(0.07) }
                                onAccepted: if (skName.text.trim()) { backend.addSkill(skName.text, text); skName.text = ""; text = "" }
                            }
                            Btn { text: "Criar"; onClicked: if (skName.text.trim()) { backend.addSkill(skName.text, skPrompt.text); skName.text = ""; skPrompt.text = "" } }
                        }
                    }
                    Column {
                        width: parent.width
                        spacing: 10
                        visible: settings.cat === "privacidade"
                        // ---- bloqueio de anúncios
                        Text { text: "BLOQUEIO DE ANÚNCIOS"; topPadding: 10; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                        SetRow {
                            title: "Bloquear anúncios e rastreadores"
                            sub: backend.adlistSize + " domínios na lista · bloqueia só pedidos de terceiros"
                            on: backend.adblock
                            onToggled: backend.setAdblock(!backend.adblock)
                        }
                        Row {
                            spacing: 8
                            Btn { text: "Atualizar lista (EasyList + EasyPrivacy)"; onClicked: backend.updateAdList() }
                        }
                    }
                    Column {
                        width: parent.width
                        spacing: 10
                        visible: settings.cat === "apps"
                        // ---- celular
                        Text { text: "CELULAR"; topPadding: 10; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                        Text { width: parent.width; wrapMode: Text.WordWrap; text: "Pelo KDE Connect: botão direito numa aba → “Enviar para o celular” (ou > celular na barra de comando)."; color: t.fgDim; font.family: win.ui; font.pixelSize: 12 }
                        Btn { text: "Enviar a aba atual para o celular"; onClicked: win.curItem && /^https?:/.test(win.curItem.url) && backend.sendToPhone(win.curItem.url) }

                        // ---- extensões
                        Item { id: extSection; width: 1; height: 1 }
                        Text { text: "EXTENSÕES DO CHROME"; topPadding: 10; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                        Text {
                            width: parent.width; wrapMode: Text.WordWrap
                            text: backend.extensionsAvailable ? "Cole o link da extensão na Chrome Web Store. Este motor roda parte das extensões: as simples (estilo, leitura, tradução, bloqueio) costumam funcionar; as que dependem de recursos exclusivos do Chrome, não."
                                                              : "Extensões não estão disponíveis nesta versão do motor."
                            color: t.fgDim; font.family: win.ui; font.pixelSize: 12
                        }
                        Row {
                            visible: backend.extensionsAvailable
                            spacing: 8
                            TextField {
                                id: extField
                                width: setCol.width - 110; height: 34
                                color: t.fg; font.family: win.ui; font.pixelSize: 12
                                leftPadding: 10
                                placeholderText: "https://chromewebstore.google.com/detail/…"
                                placeholderTextColor: t.fgFaint
                                background: Rectangle { radius: 9; color: win.hl(0.07); border.width: 1; border.color: extField.activeFocus ? win.hl(0.3) : "transparent" }
                                onAccepted: if (text.trim()) { backend.installExtension(text); text = "" }
                            }
                            Btn { text: "Instalar"; primary: true; onClicked: if (extField.text.trim()) { backend.installExtension(extField.text); extField.text = "" } }
                        }
                        Repeater {
                            model: backend.extensions
                            Rectangle {
                                required property var modelData
                                width: setCol.width; height: 50; radius: 12
                                color: win.hl(0.05)
                                Column {
                                    anchors { left: parent.left; leftMargin: 12; right: extBtns.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    Text { width: parent.width; text: modelData.name; elide: Text.ElideRight; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
                                    Text { width: parent.width; text: modelData.error ? "⚠ " + modelData.error : (modelData.description || modelData.id); elide: Text.ElideRight; color: modelData.error ? "#ff6b61" : t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                                }
                                Row {
                                    id: extBtns
                                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    spacing: 6
                                    Btn { text: "Abrir"; visible: modelData.popup !== "" && modelData.enabled; onClicked: { settings.hide(); extPop.show(modelData.popup, null) } }
                                    Btn { text: modelData.enabled ? "Ligada" : "Desligada"; primary: modelData.enabled; onClicked: backend.setExtensionEnabled(modelData.id, !modelData.enabled) }
                                    IconBtn { small: true; glyph: "×"; tip: "Remover"; onClicked: backend.removeExtension(modelData.id) }
                                }
                            }
                        }
                    }
                    Column {
                        width: parent.width
                        spacing: 10
                        visible: settings.cat === "avancado"
                        // ---- sincronização
                        Text { text: "SINCRONIZAR ENTRE COMPUTADORES"; topPadding: 10; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                        SetRow {
                            title: "Sincronizar pelo Google Drive"
                            sub: "atalhos, abas fixas e pastas dos espaços, regras, Boosts, notas e quadros · em " + backend.syncTarget
                            on: backend.syncOn
                            onToggled: { backend.setSyncOn(!backend.syncOn); if (backend.syncOn) win.syncNow() }
                        }
                        Row {
                            spacing: 10
                            visible: backend.syncOn
                            Btn { text: "Sincronizar agora"; onClicked: win.syncNow() }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: backend.syncStatus; color: t.fgFaint; font.family: win.ui; font.pixelSize: 12 }
                        }

                        SetRow {
                        title: "Mini player"
                        sub: "ao sair de uma aba com vídeo tocando, o vídeo continua num quadro no canto"
                        on: backend.miniOn
                        onToggled: backend.setMiniOn(!backend.miniOn)
                    }
                    Text { text: "BUSCA POR SITE (na barra de comando: atalho + Tab)"; topPadding: 6; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                    Flow {
                        width: parent.width; spacing: 6
                        Repeater {
                            model: Object.keys(backend.siteSearch)
                            Rectangle {
                                required property string modelData
                                height: 28; radius: 14; width: ssT.implicitWidth + 34
                                color: win.hl(0.07)
                                Text { id: ssT; x: 10; anchors.verticalCenter: parent.verticalCenter; text: modelData + " → " + backend.siteSearch[modelData][0]; color: t.fgSoft; font.family: win.ui; font.pixelSize: 12 }
                                Text {
                                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                    text: "×"; color: t.fgDim; font.pixelSize: 12
                                    MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: backend.removeSiteSearch(modelData) }
                                }
                            }
                        }
                    }
                    Row {
                        spacing: 8
                        TextField { id: ssKey; width: 70; height: 32; color: t.fg; font.family: win.ui; font.pixelSize: 12; leftPadding: 8; placeholderText: "atalho"; placeholderTextColor: t.fgFaint; background: Rectangle { radius: 9; color: win.hl(0.07) } }
                        TextField { id: ssName; width: 120; height: 32; color: t.fg; font.family: win.ui; font.pixelSize: 12; leftPadding: 8; placeholderText: "nome"; placeholderTextColor: t.fgFaint; background: Rectangle { radius: 9; color: win.hl(0.07) } }
                        TextField { id: ssUrl; width: setCol.width - 70 - 120 - 90 - 24; height: 32; color: t.fg; font.family: win.ui; font.pixelSize: 12; leftPadding: 8; placeholderText: "https://site.com/busca?q=%s"; placeholderTextColor: t.fgFaint; background: Rectangle { radius: 9; color: win.hl(0.07) } }
                        Btn { text: "Criar"; onClicked: { backend.addSiteSearch(ssKey.text, ssName.text, ssUrl.text); ssKey.text = ""; ssName.text = ""; ssUrl.text = "" } }
                    }
                    SetRow {
                        title: "Boosts ligados"
                        sub: "desligue para tirar todos os Boosts de todos os sites de uma vez"
                        on: backend.boostsOn
                        onToggled: { backend.setBoostsOn(!backend.boostsOn); win.curView && win.curView.reload() }
                    }
                    // ---- importar do Chrome
                        Text { text: "IMPORTAR DO CHROME"; topPadding: 10; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                        Text {
                            width: parent.width; wrapMode: Text.WordWrap
                            text: "Traz o histórico (para a barra de comando sugerir) e os favoritos (viram uma pasta fixa no espaço atual). Senhas não: o Orbe Navegador não guarda senhas."
                            color: t.fgDim; font.family: win.ui; font.pixelSize: 12
                        }
                        Row {
                            spacing: 10
                            Btn { text: "Importar do Chrome"; onClicked: settings.importResult = win.importChrome() }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: settings.importResult !== null
                                text: settings.importResult ? (settings.importResult.error ? "⚠ " + settings.importResult.error
                                       : settings.importResult.history + " páginas do histórico · " + settings.importResult.nb + " favoritos") : ""
                                color: t.fgFaint; font.family: win.ui; font.pixelSize: 12
                            }
                        }
                    }
                    Item { width: 1; height: 10 }
                }
            }
        }
    }
    component SetRow: Rectangle {
        id: sr
        property string title
        property string sub
        property bool on: false
        signal toggled()
        width: parent ? parent.width : 300
        height: 56; radius: 12
        color: srMa.containsMouse ? win.hl(0.09) : win.hl(0.05)
        Column {
            anchors { left: parent.left; leftMargin: 14; right: srSw.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            Text { width: parent.width; text: sr.title; elide: Text.ElideRight; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
            Text { width: parent.width; text: sr.sub; elide: Text.ElideRight; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
        }
        Rectangle {
            id: srSw
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            width: 38; height: 22; radius: 11
            color: sr.on ? "#30d158" : win.hl(0.18)
            Behavior on color { ColorAnimation { duration: 150 } }
            Rectangle { width: 18; height: 18; radius: 9; color: "#ffffff"; y: 2; x: sr.on ? 18 : 2; Behavior on x { NumberAnimation { duration: 160 } } }
        }
        MouseArea { id: srMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sr.toggled() }
    }

    // ================================================================ CHAT (painel lateral e aba de conversa)
    component ChatPane: Item {
        id: cp
        property string cid: ""
        property var chat: ({ id: "", title: "", msgs: [] })
        property bool busy: false
        property bool useCurrent: true
        property var mentions: []        // [{ kind: "tab"|"gmail"|"agenda", uid, title, url }]
        property var files: []
        property var skill: null
        property bool wide: false        // na aba: coluna central larga
        property string pendingQ: ""
        signal closeRequested()
        signal openAsTab(string id)
        function load() {
            try { chat = JSON.parse(backend.chatGet(cid)) } catch (e) { chat = { id: "", title: "", msgs: [] } }
            busy = false
            Qt.callLater(() => msgList.positionViewAtEnd())
        }
        function reset() { cid = ""; chat = { id: "", title: "", msgs: [] }; mentions = []; files = []; skill = null; busy = false }
        onCidChanged: if (cid !== chat.id) load()
        Component.onCompleted: if (cid) load()
        Connections {
            target: backend
            function onChatUpdated(id, text) {
                if (id !== cp.cid && !(cp.waitingNew && cp.cid === "")) return
                cp.waitingNew = false
                cp.chat = JSON.parse(text)
                cp.cid = id
                const last = cp.chat.msgs[cp.chat.msgs.length - 1]
                cp.busy = !last || last.role === "user"
                Qt.callLater(() => msgList.positionViewAtEnd())
            }
        }
        property bool waitingNew: false
        // junta o texto das abas (a atual e as mencionadas) e manda para o Chat
        function send(q) {
            q = q.trim()
            if (!q || busy) return
            let skillText = skill ? skill.prompt : ""
            const m = q.match(/^\/([\w-]+)\s*/)
            if (m) { const sk = backend.skills.find(x => x.name === m[1]); if (sk) { skillText = sk.prompt; q = q.slice(m[0].length) || ("/" + sk.name) } }
            const ctx = []
            const jobs = []
            const addTab = (x, v) => {
                const c = { kind: "tab", title: win.displayTitle(x), url: x.url, text: "" }
                ctx.push(c)
                if (v) jobs.push(new Promise(res => v.runJavaScript("(document.body ? document.body.innerText : '').slice(0, 60000)", t => { c.text = t || ""; res() })))
            }
            const it = win.curItem
            if (useCurrent && it && /^https?:/.test(it.url)) addTab(it, win.curView)
            for (const mm of mentions) {
                if (mm.kind !== "tab") { ctx.push({ kind: mm.kind, title: mm.title, url: "" }); continue }
                const x = win.tabOf(mm.uid)
                if (x && (!it || x.uid !== it.uid || !useCurrent)) addTab(x, win.views[mm.uid] || null)
            }
            busy = true
            if (!cid) waitingNew = true
            const filesJson = JSON.stringify(files), myCid = cid
            const go = () => backend.chatSend(myCid, q, JSON.stringify(ctx), filesJson, skillText)
            if (jobs.length) Promise.all(jobs).then(go)
            else go()
            input.text = ""
            files = []; skill = null; mentions = mentions.filter(x => x.kind !== "file")
        }
        // ---- cabeçalho
        Item {
            id: cpHead
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            height: 30
            Text {
                anchors { left: parent.left; right: cpBtns.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: cp.chat.title ? cp.chat.title : "✦ Chat"
                elide: Text.ElideRight
                color: t.fg; font.family: win.ui; font.pixelSize: cp.wide ? 17 : 15; font.weight: Font.DemiBold
            }
            Row {
                id: cpBtns
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                IconBtn { small: true; glyph: "+"; tip: "Nova conversa"; onClicked: cp.reset() }
                IconBtn { small: true; glyph: "⤢"; visible: !cp.wide; tip: "Abrir a conversa numa aba"; onClicked: cp.openAsTab(cp.cid) }
                IconBtn { small: true; glyph: "×"; visible: !cp.wide; onClicked: cp.closeRequested() }
            }
        }
        // ---- mensagens
        ListView {
            id: msgList
            anchors { top: cpHead.bottom; bottom: composer.top; topMargin: 10; bottomMargin: 10 }
            width: cp.wide ? Math.min(760, parent.width - 60) : parent.width - 28
            anchors.horizontalCenter: parent.horizontalCenter
            clip: true; spacing: 14
            model: cp.chat.msgs
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Column {
                id: mrow
                required property var modelData
                readonly property bool me: modelData.role === "user"
                width: msgList.width
                spacing: 6
                // fontes usadas (abas, Gmail, Agenda, arquivos)
                Flow {
                    visible: mrow.me && (mrow.modelData.sources || []).length > 0
                    width: parent.width
                    layoutDirection: Qt.RightToLeft
                    spacing: 6
                    Repeater {
                        model: mrow.modelData.sources || []
                        Rectangle {
                            required property var modelData
                            height: 26; radius: 8; width: Math.min(220, srcRow.implicitWidth + 16)
                            color: win.hl(0.06); border.width: 1; border.color: win.hl(0.10)
                            Row {
                                id: srcRow
                                anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                                spacing: 6
                                Image {
                                    visible: modelData.kind === "tab"
                                    width: 14; height: 14; sourceSize: Qt.size(28, 28)
                                    source: modelData.kind === "tab" ? (backend.icons[win.hostOf(modelData.url)] || "") : ""
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: (modelData.kind === "gmail" ? "✉ " : modelData.kind === "agenda" ? "📅 " : modelData.kind === "file" ? "📎 " : "") + modelData.title
                                    width: Math.min(implicitWidth, 186); elide: Text.ElideRight
                                    color: t.fgDim; font.family: win.ui; font.pixelSize: 11
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                    }
                }
                Rectangle {
                    x: mrow.me ? parent.width - width : 0
                    width: mrow.me ? Math.min(parent.width * 0.86, umsg.implicitWidth + 28) : parent.width
                    height: (mrow.me ? umsg.implicitHeight : amsg.implicitHeight) + (mrow.me ? 18 : 4)
                    radius: 16
                    color: mrow.me ? (win.light ? Qt.tint(win.paper, Qt.rgba(0.85, 0.65, 0.35, 0.35)) : win.hl(0.14)) : "transparent"
                    Text {
                        id: umsg
                        visible: mrow.me
                        x: 14; y: 9
                        width: Math.min(msgList.width * 0.86 - 28, implicitWidth)
                        wrapMode: Text.Wrap
                        text: (mrow.modelData.skill ? "✦ " : "") + mrow.modelData.text
                        color: t.fg; font.family: win.ui; font.pixelSize: cp.wide ? 15 : 13
                    }
                    TextEdit {
                        id: amsg
                        visible: !mrow.me
                        width: parent.width
                        readOnly: true; selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.MarkdownText
                        text: mrow.me ? "" : mrow.modelData.text
                        color: t.fgSoft; font.family: win.ui; font.pixelSize: cp.wide ? 15 : 13
                        onLinkActivated: l => win.newTab(l)
                    }
                }
                Row {
                    visible: !mrow.me
                    spacing: 4
                    IconBtn { small: true; glyph: "⧉"; tip: "Copiar"; onClicked: { clip.text = mrow.modelData.text; clip.selectAll(); clip.copy(); toast.show("Resposta copiada") } }
                    IconBtn { small: true; glyph: "✎"; tip: "Virar nota"; onClicked: { const id = backend.newNote(); backend.saveNote(id, cp.chat.title || "Do Chat", mrow.modelData.text); win.openNote(id) } }
                }
            }
            footer: Item {
                width: msgList.width; height: cp.busy ? 90 : 0
                visible: cp.busy
                // "Gerando…" com faixas pulsando (estilo Dia)
                Column {
                    y: 10; spacing: 8; width: parent.width
                    Text { text: "Gerando"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 12 }
                    Repeater {
                        model: [0.9, 0.7, 0.5]
                        Rectangle {
                            required property real modelData
                            width: parent.width * modelData; height: 10; radius: 5
                            color: win.light ? Qt.rgba(0.95, 0.55, 0.65, 0.35) : win.hl(0.10)
                            SequentialAnimation on opacity { running: cp.busy; loops: Animation.Infinite; NumberAnimation { to: 0.35; duration: 700 } NumberAnimation { to: 1; duration: 700 } }
                        }
                    }
                }
            }
            Column {
                anchors.centerIn: parent
                visible: cp.chat.msgs.length === 0 && !cp.busy
                width: parent.width - 20
                spacing: 10
                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "✦"; color: t.fgFaint; font.pixelSize: 26 }
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                    text: "Pergunte sobre a página, mencione outras abas com @, o Gmail (@gmail) ou a Agenda (@agenda), anexe arquivos 📎 ou use uma skill com /."
                    color: t.fgFaint; font.family: win.ui; font.pixelSize: 12
                }
                Flow {
                    width: parent.width; spacing: 6
                    Repeater {
                        model: ["Resuma esta página", "O que tenho hoje? @agenda", "Algum e-mail importante? @gmail", "/plano-de-aula"]
                        Rectangle {
                            required property string modelData
                            height: 28; radius: 14; width: sugT.implicitWidth + 20
                            color: sugMa.containsMouse ? win.hl(0.12) : win.hl(0.06)
                            Text { id: sugT; anchors.centerIn: parent; text: modelData; color: t.fgSoft; font.family: win.ui; font.pixelSize: 12 }
                            MouseArea { id: sugMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { input.text = modelData; input.forceActiveFocus(); input.cursorPosition = input.text.length; cp.parseInput() } }
                        }
                    }
                }
            }
        }
        // @ e / enquanto digita: menu de abas/fontes ou de skills
        property var suggest: []
        property int sugIdx: 0
        function parseInput() {
            const txt = input.text
            const at = txt.match(/(^|\s)@([\wÀ-ú.-]*)$/)
            const sl = txt.match(/^\/([\w-]*)$/)
            if (at) {
                const q = at[2].toLowerCase()
                const out = [{ kind: "gmail", title: "Gmail", url: "" }, { kind: "agenda", title: "Agenda", url: "" }]
                for (const x of win.flatTabs(win.rows).map(r => r.x)) if (/^https?:/.test(x.url)) out.push({ kind: "tab", uid: x.uid, title: win.displayTitle(x), url: x.url })
                for (const k in win.pinTabs) out.push({ kind: "tab", uid: win.pinTabs[k].uid, title: win.pinTabs[k].title, url: win.pinTabs[k].url })
                suggest = out.filter(o => !q || o.title.toLowerCase().indexOf(q) >= 0).slice(0, 7)
            } else if (sl) {
                suggest = backend.skills.filter(s => s.name.indexOf(sl[1]) === 0).map(s => ({ kind: "skill", title: "/" + s.name, prompt: s.prompt, name: s.name })).slice(0, 8)
            } else suggest = []
            sugIdx = 0
        }
        function pickSuggest(o) {
            if (o.kind === "skill") { skill = { name: o.name, prompt: o.prompt }; input.text = "" }
            else {
                if (!mentions.some(m => m.kind === o.kind && m.uid === o.uid)) mentions = mentions.concat([o])
                input.text = input.text.replace(/(^|\s)@[\wÀ-ú.-]*$/, "$1")
            }
            suggest = []
            input.forceActiveFocus()
        }
        FileDialog {
            id: fileDlg
            title: "Anexar ao Chat"
            fileMode: FileDialog.OpenFiles
            nameFilters: ["Documentos e imagens (*.pdf *.png *.jpg *.jpeg *.webp *.gif *.docx *.xlsx *.pptx *.txt *.md *.csv)", "Todos os arquivos (*)"]
            onAccepted: cp.files = cp.files.concat(selectedFiles.map(u => decodeURIComponent(u.toString().replace(/^file:\/\//, ""))))
        }
        Rectangle {
            id: sugBox
            visible: cp.suggest.length > 0
            anchors { left: composer.left; right: composer.right; bottom: composer.top; bottomMargin: 6 }
            height: sugCol.implicitHeight + 10; radius: 12
            color: win.card; border.width: 1; border.color: win.hl(0.14)
            Column {
                id: sugCol
                x: 5; y: 5; width: parent.width - 10
                Repeater {
                    model: cp.suggest
                    Rectangle {
                        required property var modelData
                        required property int index
                        width: sugCol.width; height: 30; radius: 8
                        color: index === cp.sugIdx ? win.hl(0.10) : "transparent"
                        Text {
                            anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            text: (modelData.kind === "gmail" ? "✉  " : modelData.kind === "agenda" ? "📅  " : modelData.kind === "skill" ? "✦  " : "▢  ") + modelData.title
                                  + (modelData.kind === "skill" ? "   —  " + modelData.prompt : "")
                            elide: Text.ElideRight; color: t.fg; font.family: win.ui; font.pixelSize: 12
                        }
                        MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: cp.sugIdx = index; onClicked: cp.pickSuggest(modelData) }
                    }
                }
            }
        }
        // ---- caixa de escrever
        Rectangle {
            id: composer
            anchors { bottom: parent.bottom; bottomMargin: 14; horizontalCenter: parent.horizontalCenter }
            width: cp.wide ? Math.min(760, parent.width - 60) : parent.width - 28
            height: chipsRow.height + Math.min(140, Math.max(44, input.implicitHeight + 16)) + 8
            radius: 16
            color: win.light ? "#ffffff" : win.hl(0.07)
            border.width: 1; border.color: input.activeFocus ? win.hl(0.30) : win.hl(0.12)
            Flow {
                id: chipsRow
                x: 10; y: 8; width: parent.width - 20
                spacing: 6
                height: visible ? implicitHeight : 0
                visible: (win.curItem !== null && /^https?:/.test(win.curItem.url)) || cp.mentions.length > 0 || cp.files.length > 0 || cp.skill !== null
                Rectangle {
                    id: cpCur
                    visible: win.curItem !== null && /^https?:/.test(win.curItem.url)
                    height: 24; radius: 7; width: curT.implicitWidth + 18
                    color: cp.useCurrent ? win.hl(0.12) : "transparent"
                    border.width: 1; border.color: win.hl(cp.useCurrent ? 0.18 : 0.10)
                    Text { id: curT; anchors.centerIn: parent; text: (cp.useCurrent ? "✓ " : "+ ") + "esta aba: " + (win.curItem ? win.displayTitle(win.curItem).slice(0, 28) : ""); color: cp.useCurrent ? t.fgSoft : t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cp.useCurrent = !cp.useCurrent }
                }
                Repeater {
                    model: cp.mentions
                    Rectangle {
                        required property var modelData
                        required property int index
                        height: 24; radius: 7; width: mT.implicitWidth + 28
                        color: win.hl(0.12)
                        Text { id: mT; x: 8; anchors.verticalCenter: parent.verticalCenter; text: (modelData.kind === "gmail" ? "✉ " : modelData.kind === "agenda" ? "📅 " : "@ ") + modelData.title.slice(0, 28); color: t.fgSoft; font.family: win.ui; font.pixelSize: 11 }
                        Text {
                            anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
                            text: "×"
                            color: t.fgDim
                            font.pixelSize: 12
                            MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: cp.mentions = cp.mentions.filter((x, i) => i !== index) }
                        }
                    }
                }
                Repeater {
                    model: cp.files
                    Rectangle {
                        required property string modelData
                        required property int index
                        height: 24; radius: 7; width: fT2.implicitWidth + 28
                        color: win.hl(0.12)
                        Text { id: fT2; x: 8; anchors.verticalCenter: parent.verticalCenter; text: "📎 " + modelData.split("/").pop().slice(0, 30); color: t.fgSoft; font.family: win.ui; font.pixelSize: 11 }
                        Text {
                            anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
                            text: "×"
                            color: t.fgDim
                            font.pixelSize: 12
                            MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: cp.files = cp.files.filter((x, i) => i !== index) }
                        }
                    }
                }
                Rectangle {
                    visible: cp.skill !== null
                    height: 24; radius: 7; width: skT.implicitWidth + 28
                    color: win.light ? Qt.rgba(0.95, 0.55, 0.65, 0.25) : win.hl(0.16)
                    Text { id: skT; x: 8; anchors.verticalCenter: parent.verticalCenter; text: "✦ /" + (cp.skill ? cp.skill.name : ""); color: t.fg; font.family: win.ui; font.pixelSize: 11; font.weight: Font.DemiBold }
                    Text {
                        anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
                        text: "×"
                        color: t.fgDim
                        font.pixelSize: 12
                        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: cp.skill = null }
                    }
                }
            }
            Flickable {
                id: inFlick
                anchors { left: parent.left; right: cpSend.left; top: chipsRow.bottom; bottom: parent.bottom; leftMargin: 40; rightMargin: 4; topMargin: 2; bottomMargin: 4 }
                contentHeight: input.implicitHeight
                clip: true
                TextArea.flickable: TextArea {
                    id: input
                    background: null
                    wrapMode: TextArea.Wrap
                    color: t.fg; font.family: win.ui; font.pixelSize: cp.wide ? 15 : 13
                    placeholderText: cp.busy ? "Esperando a resposta…" : "Pergunte, @ para abas/Gmail/Agenda, / para skills"
                    placeholderTextColor: t.fgFaint
                    onTextChanged: cp.parseInput()
                    Keys.onPressed: e => {
                        if (cp.suggest.length && (e.key === Qt.Key_Down || e.key === Qt.Key_Up)) { cp.sugIdx = (cp.sugIdx + (e.key === Qt.Key_Down ? 1 : -1) + cp.suggest.length) % cp.suggest.length; e.accepted = true; return }
                        if (cp.suggest.length && (e.key === Qt.Key_Tab || e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) { cp.pickSuggest(cp.suggest[cp.sugIdx]); e.accepted = true; return }
                        if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !(e.modifiers & Qt.ShiftModifier)) { cp.send(text); e.accepted = true }
                        if (e.key === Qt.Key_Escape) { if (cp.suggest.length) cp.suggest = []; else cp.closeRequested(); e.accepted = true }
                    }
                }
            }
            IconBtn {
                anchors { left: parent.left; leftMargin: 6; bottom: parent.bottom; bottomMargin: 8 }
                small: true; glyph: "📎"; tip: "Anexar PDF, imagem, Word, Excel, PowerPoint…"
                onClicked: fileDlg.open()
            }
            Rectangle {
                id: cpSend
                anchors { right: parent.right; rightMargin: 8; bottom: parent.bottom; bottomMargin: 8 }
                width: 30; height: 30; radius: 15
                color: input.text.trim() && !cp.busy ? win.selBg : win.hl(0.12)
                Text { anchors.centerIn: parent; text: "↑"; color: input.text.trim() && !cp.busy ? win.selFg : t.fgFaint; font.pixelSize: 15; font.weight: Font.Bold }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cp.send(input.text) }
            }
        }
        function focusInput() { input.forceActiveFocus() }
        function ask(q) { input.text = q; send(q) }
    }
    function openChatTab(id, q) {
        if (id) { openSpecial("orbe:chat:" + id); return }
        newTab("orbe:chat:novo")
        if (q) Qt.callLater(() => chatPage.pane.ask(q))
    }

    // ================================================================ PEEK
    Item {
        id: peek
        anchors.fill: pageArea
        z: 34
        visible: win.peekOn
        Shortcut { sequence: "Esc"; enabled: win.peekOn; onActivated: win.closePeek() }
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.45)
            MouseArea { anchors.fill: parent; onClicked: win.closePeek() }
        }
        Rectangle {
            id: peekCard
            anchors.centerIn: parent
            width: parent.width * 0.86; height: parent.height * 0.9
            radius: 16
            color: win.card
            border.width: 1; border.color: win.hl(0.16)
            scale: win.peekOn ? 1 : 0.96
            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Item {
                id: peekBar
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 42
                readonly property var v: win.views["peek"] || null
                Text {
                    anchors { left: parent.left; leftMargin: 16; right: peekBtns.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    text: peekBar.v ? ("<b>" + win.esc(win.hostOf(peekBar.v.url.toString())) + "</b>&nbsp;&nbsp;<font color='" + t.fgFaint + "'>" + win.esc(peekBar.v.title || "") + "</font>") : ""
                    textFormat: Text.StyledText; elide: Text.ElideRight
                    color: t.fg; font.family: win.ui; font.pixelSize: 13
                }
                Row {
                    id: peekBtns
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    Btn { text: "Abrir como aba"; onClicked: win.peekToTab() }
                    IconBtn { glyph: "×"; tip: "Fechar (Esc)"; onClicked: win.closePeek() }
                }
            }
            Item {
                id: peekContent
                anchors { left: parent.left; right: parent.right; top: peekBar.bottom; bottom: parent.bottom; margins: 6; topMargin: 0 }
                clip: true
            }
        }
    }

    // ================================================================ FERRAMENTAS DE DESENVOLVEDOR (F12)
    Component {
        id: devComp
        Window {
            id: dw
            property var target: null
            width: 1100; height: 760
            title: "Ferramentas de desenvolvedor — " + (target ? win.hostOf(target.url.toString()) : "")
            visible: true
            color: "#202124"
            onClosing: Qt.callLater(() => dw.destroy())
            WebEngineView {
                anchors.fill: parent
                profile: dw.target ? dw.target.profile : win.profile
                inspectedView: dw.target
            }
        }
    }

    // ================================================================ JANELA RÁPIDA (links de outros apps)
    Component {
        id: littleComp
        Window {
            id: lw
            property string startUrl: ""
            property var lprofile: null
            width: 1040; height: 720
            // título fixo: a regra do Hyprland faz esta janela flutuar no centro
            title: "Orbe · janela rápida"
            color: "#141418"
            visible: true
            property bool moved: false
            function toMain() {
                moved = true
                const u = lv.url.toString()
                win.openExternalAsTab(u)
                lw.close()
            }
            onClosing: {
                const u = lv.url.toString()
                if (!moved && /^https?:/.test(u)) backend.archiveTabs(JSON.stringify([{ url: u, title: lv.title || win.hostOf(u), space: "Janela rápida" }]))
                Qt.callLater(() => { win.littles = win.littles.filter(w => w !== lw); lw.destroy() })
            }
            Shortcut { sequences: ["Esc", "Ctrl+W"]; onActivated: lw.close() }
            Shortcut { sequence: "Ctrl+O"; onActivated: lw.toMain() }
            Rectangle {
                id: lbar
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 44
                color: "#1b1b20"
                Text {
                    anchors { left: parent.left; leftMargin: 16; right: lbtns.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    text: "<b>" + win.esc(win.hostOf(lv.url.toString())) + "</b>&nbsp;&nbsp;<font color='#a8a8a8'>" + win.esc(lv.title || "") + "</font>"
                    textFormat: Text.StyledText; elide: Text.ElideRight
                    color: t.fg; font.family: win.ui; font.pixelSize: 13
                }
                Row {
                    id: lbtns
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    Btn { text: "Abrir no navegador  Ctrl+O"; onClicked: lw.toMain() }
                    IconBtn { glyph: "×"; tip: "Fechar (Esc)"; onClicked: lw.close() }
                }
                Rectangle {
                    anchors { left: parent.left; bottom: parent.bottom }
                    height: 2; color: win.t.blue
                    visible: lv.loading
                    width: parent.width * lv.loadProgress / 100
                }
            }
            WebEngineView {
                id: lv
                anchors { left: parent.left; right: parent.right; top: lbar.bottom; bottom: parent.bottom }
                profile: lw.lprofile || win.profile
                url: lw.startUrl
                settings.fullScreenSupportEnabled: true
                settings.playbackRequiresUserGesture: false
                onNavigationRequested: r => {
                    if (!r.isMainFrame || !win.needsUA(r.url, lv.profile)) return
                    const u = r.url
                    r.reject()
                    Qt.callLater(() => { win.applyUA(u, lv.profile); lv.url = u })
                }
                onNewWindowRequested: r => {
                    const x = win.newTab("about:blank", false, true)
                    r.openIn(win.views[x.uid])
                    win.raiseMain()
                }
                onPermissionRequested: p => p.deny()
            }
        }
    }
    function openExternalAsTab(u) {
        const rule = backend.ruleFor(u)
        const k = rule ? spaces.findIndex(sp => sp.name === rule) : -1
        if (k >= 0 && k !== cur) switchSpace(k)
        newTab(u)
        raiseMain()
    }

    // ================================================================ LINKS E REGRAS DE DESTINO
    Item {
        id: rulesPanel
        property bool open: false
        property int pick: 0
        anchors.fill: parent
        z: 52
        visible: opacity > 0
        opacity: open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 130 } }
        function show() { open = true; pick = win.cur; hostField.text = win.curItem && !win.isNewTab(win.curItem.url) ? win.hostOf(win.curItem.url) : ""; hostField.forceActiveFocus(); hostField.selectAll() }
        function hide() { open = false; win.curView && win.curView.forceActiveFocus() }
        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.35); MouseArea { anchors.fill: parent; onClicked: rulesPanel.hide() } }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.14)
            width: Math.min(560, parent.width - 60)
            height: rulesCol.implicitHeight + 28
            radius: 18
            color: win.card
            border.width: 1; border.color: win.hl(0.12)
            scale: rulesPanel.open ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }
            Column {
                id: rulesCol
                x: 20; y: 16
                width: parent.width - 40
                spacing: 12
                Item {
                    width: parent.width; height: 30
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Links e regras"; color: t.fg; font.family: win.ui; font.pixelSize: 17; font.weight: Font.DemiBold }
                    IconBtn {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        glyph: "×"; onClicked: rulesPanel.hide()
                    }
                }
                // janela rápida
                Rectangle {
                    width: parent.width; height: 56; radius: 12
                    color: lwMa.containsMouse ? win.hl(0.09) : win.hl(0.05)
                    Column {
                        anchors { left: parent.left; leftMargin: 14; right: lwSw.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        Text { text: "Janela rápida para links de outros apps"; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Text { width: parent.width; text: "links do Correio, Conversas e outros abrem numa janela pequena (Ctrl+O passa para o navegador)"; elide: Text.ElideRight; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                    }
                    Rectangle {
                        id: lwSw
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        width: 38; height: 22; radius: 11
                        color: backend.littleWindow ? "#30d158" : win.hl(0.18)
                        Behavior on color { ColorAnimation { duration: 150 } }
                        Rectangle { width: 18; height: 18; radius: 9; color: "#ffffff"; y: 2; x: backend.littleWindow ? 18 : 2; Behavior on x { NumberAnimation { duration: 160 } } }
                    }
                    MouseArea { id: lwMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.setLittleWindow(!backend.littleWindow) }
                }
                Text { text: "SEMPRE ABRIR NUM ESPAÇO"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
                Text {
                    visible: backend.rules.length === 0
                    width: parent.width; wrapMode: Text.WordWrap
                    text: "Nenhuma regra. Ex.: github.com sempre no espaço Estudos. Vale para links de outros apps e para o que você digita em nova aba."
                    color: t.fgFaint; font.family: win.ui; font.pixelSize: 12
                }
                Repeater {
                    model: backend.rules
                    Rectangle {
                        required property var modelData
                        required property int index
                        width: rulesCol.width; height: 38; radius: 10
                        color: rHover.hovered ? win.hl(0.08) : win.hl(0.04)
                        HoverHandler { id: rHover }
                        Image {
                            id: rIc
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            width: 16; height: 16; sourceSize: Qt.size(32, 32)
                            source: backend.icons[modelData.host] || ""
                        }
                        Text {
                            anchors { left: rIc.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            textFormat: Text.StyledText
                            text: "<b>" + win.esc(modelData.host) + "</b>&nbsp;&nbsp;→&nbsp;&nbsp;" + win.esc(modelData.space)
                                  + (win.spaces.some(sp => sp.name === modelData.space) ? "" : "&nbsp;&nbsp;<font color='#ff6b61'>(espaço não existe)</font>")
                            color: t.fg; font.family: win.ui; font.pixelSize: 13
                        }
                        IconBtn {
                            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            small: true; glyph: "×"; tip: "Apagar regra"
                            onClicked: backend.removeRule(index)
                        }
                    }
                }
                // nova regra
                Row {
                    spacing: 8
                    TextField {
                        id: hostField
                        width: 190; height: 34
                        color: t.fg; font.family: win.ui; font.pixelSize: 13
                        leftPadding: 10
                        placeholderText: "site.com"
                        placeholderTextColor: t.fgFaint
                        background: Rectangle { radius: 9; color: win.hl(0.07); border.width: 1; border.color: hostField.activeFocus ? win.hl(0.3) : "transparent" }
                        onAccepted: if (text.trim()) { backend.addRule(text.trim(), win.spaces[rulesPanel.pick].name); text = "" }
                        Keys.onEscapePressed: rulesPanel.hide()
                    }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "em"; color: t.fgDim; font.family: win.ui; font.pixelSize: 13 }
                    Repeater {
                        model: win.spaces
                        Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool sel: rulesPanel.pick === index
                            anchors.verticalCenter: parent.verticalCenter
                            height: 28; radius: 14; width: spT.implicitWidth + 18
                            color: sel ? win.selBg : spPickMa.containsMouse ? win.hl(0.14) : win.hl(0.07)
                            Text { id: spT; anchors.centerIn: parent; text: (modelData.icon ? modelData.icon + " " : "") + modelData.name; color: parent.sel ? win.selFg : t.fgSoft; font.family: win.ui; font.pixelSize: 12; font.weight: Font.Medium }
                            MouseArea { id: spPickMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: rulesPanel.pick = index }
                        }
                    }
                }
                Btn { text: "Adicionar regra"; primary: true; onClicked: if (hostField.text.trim()) { backend.addRule(hostField.text.trim(), win.spaces[rulesPanel.pick].name); hostField.text = "" } }
            }
        }
    }

    // ================================================================ BOTÃO GIRATÓRIO DA INTENSIDADE DA COR (como no Dia)
    Popup {
        id: dialPop
        z: 88
        padding: 14
        width: 220; height: 230
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        readonly property var sp: win.spaces[settings.editSpace] || null
        readonly property real val: sp && sp.intensity !== undefined ? sp.intensity : 1
        readonly property color tint: sp && win.spaceColors[sp.color] ? win.spaceColors[sp.color][0] : "#ff6fae"
        function openAt(item) {
            const p = item.mapToItem(Overlay.overlay, 0, item.height + 8)
            x = Math.min(p.x - width / 2, win.width - width - 8); y = Math.min(p.y, win.height - height - 8)
            open()
        }
        background: Rectangle { radius: 18; color: Qt.tint(win.card, Qt.alpha(dialPop.tint, 0.12)); border.width: 1; border.color: win.hl(0.12) }
        contentItem: Item {
            Canvas {
                id: dialTicks
                anchors.centerIn: parent; anchors.verticalCenterOffset: -12
                width: 170; height: 170
                property real v: dialPop.val
                onVChanged: requestPaint()
                onPaint: {
                    const g = getContext("2d"); g.reset()
                    const c = width / 2
                    for (let i = 0; i <= 12; i++) {
                        const a = (-225 + i * 22.5) * Math.PI / 180
                        g.strokeStyle = i / 12 <= v / 1.5 ? dialPop.tint : "rgba(128,128,128,0.35)"
                        g.lineWidth = 2
                        g.beginPath(); g.moveTo(c + Math.cos(a) * 72, c + Math.sin(a) * 72); g.lineTo(c + Math.cos(a) * 80, c + Math.sin(a) * 80); g.stroke()
                    }
                }
            }
            Rectangle {
                id: knob
                anchors.centerIn: dialTicks
                width: 112; height: 112; radius: 56
                gradient: Gradient { GradientStop { position: 0; color: "#ffffff" } GradientStop { position: 1; color: "#e9e6ee" } }
                border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.10)
                rotation: -135 + dialPop.val / 1.5 * 270
                Rectangle { width: 10; height: 10; radius: 5; color: dialPop.tint; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 12 } }
            }
            MouseArea {
                anchors.fill: dialTicks
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                function set(mx, my) {
                    let a = Math.atan2(my - height / 2, mx - width / 2) * 180 / Math.PI + 90   // 0 = em cima
                    if (a > 180) a -= 360
                    a = Math.max(-135, Math.min(135, a))
                    win.setSpace(settings.editSpace, "intensity", Math.round((a + 135) / 270 * 150) / 100)
                }
                onPressed: m => set(m.x, m.y)
                onPositionChanged: m => { if (pressed) set(m.x, m.y) }
            }
            Rectangle {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                width: lvl.implicitWidth + 16; height: 22; radius: 6
                color: win.hl(0.10)
                Text { id: lvl; anchors.centerIn: parent; text: dialPop.val < 0.5 ? "S" : dialPop.val < 1.1 ? "M" : "L"; color: t.fgDim; font.family: win.ui; font.pixelSize: 11; font.weight: Font.Bold }
            }
        }
    }

    // ================================================================ DICAS SUSPENSAS (estilo único para todas as ToolTip do app)
    // Muda a dica compartilhada do Qt uma vez: cartão arredondado com setinha, nome em destaque
    // e, numa 2ª linha mais clara, o atalho/explicação ("Voltar (Alt+←)" → "Voltar" + "Alt+←").
    Component {
        id: tipBgComp
        Item {
            id: tbg
            property var tt: null
            // setinha mira o centro do botão de verdade (o cartão pode ter sido empurrado para dentro da janela)
            property real ax: width / 2
            property bool above: true
            function aim() {
                const target = tt ? tt.parent : null
                if (!target || !tt.visible || width <= 0) return
                const p = tbg.mapFromItem(target, target.width / 2, target.height / 2)
                ax = Math.max(14, Math.min(width - 14, p.x))
                above = p.y > height / 2
            }
            onWidthChanged: Qt.callLater(aim)
            onHeightChanged: Qt.callLater(aim)
            Connections {
                target: tbg.tt
                function onVisibleChanged() { Qt.callLater(tbg.aim) }
                function onXChanged() { Qt.callLater(tbg.aim) }
                function onYChanged() { Qt.callLater(tbg.aim) }
                function onParentChanged() { Qt.callLater(tbg.aim) }
                function onTextChanged() { Qt.callLater(tbg.aim) }
            }
            Rectangle {
                id: tcard
                anchors.fill: parent
                radius: 12
                color: win.light ? "#ffffff" : Qt.rgba(0.13, 0.13, 0.16, 0.98)
                border.width: 1; border.color: win.spaceTint ? Qt.alpha(win.spaceTint[0], 0.45) : win.hl(0.14)
            }
            Rectangle {      // setinha
                width: 9; height: 9; rotation: 45; z: -1
                x: tbg.ax - 4.5
                y: tbg.above ? parent.height - 5 : -4
                color: tcard.color
                border.width: 1; border.color: tcard.border.color
            }
            Rectangle {
                x: tbg.ax - 6; y: tbg.above ? parent.height - 2 : 0
                width: 12; height: 2; color: tcard.color
            }
        }
    }
    Component {
        id: tipContentComp
        Column {
            id: tcol
            property var tt: null
            readonly property string raw: tt ? (tt.text || "") : ""
            // separa "Título (atalho)" ou "Título · resto" em duas linhas
            readonly property var parts: {
                let a = raw, b = ""
                let m = raw.match(/^(.*?)\s*\(([^)]*)\)\s*(·\s*(.*))?$/)
                if (m && m[1]) { a = m[1]; b = m[2] + (m[4] ? "  ·  " + m[4] : "") }
                else {
                    const i = raw.indexOf("·")
                    if (i > 0) { a = raw.slice(0, i).trim(); b = raw.slice(i + 1).trim() }
                }
                return [a, b]
            }
            spacing: 1
            Text { text: tcol.parts[0]; color: t.fg; font.family: win.ui; font.pixelSize: 12; font.weight: Font.DemiBold; width: Math.min(implicitWidth, 320); wrapMode: Text.Wrap }
            Text { visible: tcol.parts[1] !== ""; text: tcol.parts[1]; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; width: Math.min(implicitWidth, 320); wrapMode: Text.Wrap }
        }
    }
    Item {
        id: tipStyler
        Component.onCompleted: {
            const tt = ToolTip.toolTip
            tt.background = tipBgComp.createObject(tt, { tt: tt })
            tt.contentItem = tipContentComp.createObject(tt, { tt: tt })
            tt.leftPadding = 12; tt.rightPadding = 12; tt.topPadding = 8; tt.bottomPadding = 8
            tt.margins = 6
            tt.x = Qt.binding(() => tt.parent ? (tt.parent.width - tt.implicitWidth) / 2 : 0)
            tt.y = Qt.binding(() => {
                const p = tt.parent
                if (!p) return 0
                const top = p.mapToItem(win.contentItem, 0, 0).y
                return top - tt.implicitHeight - 10 < 6 ? p.height + 10 : -tt.implicitHeight - 10
            })
            tt.enter = Qt.createQmlObject('import QtQuick; Transition { ParallelAnimation { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140; easing.type: Easing.OutCubic } NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: 160; easing.type: Easing.OutCubic } } }', tt)
            tt.exit = Qt.createQmlObject('import QtQuick; Transition { NumberAnimation { property: "opacity"; to: 0; duration: 90 } }', tt)
        }
    }

    // ================================================================ NOME DO ESPAÇO (janelinha ao passar o mouse no ícone do rodapé)
    Item {
        id: spaceTip
        property int k: -1
        property bool shown: false
        property real ax: 0
        property real ay: 0
        readonly property var sp: win.spaces[k] || null
        readonly property var tint: sp ? (win.spaceColors[sp.color] || null) : null
        z: 92
        x: Math.max(8, Math.min(win.width - card.width - 8, ax - card.width / 2))
        y: ay - card.height - 12
        width: card.width; height: card.height + 8
        opacity: shown ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        transform: Translate { y: spaceTip.shown ? 0 : 6; Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } } }
        function showFor(i, item) {
            hideT.stop()
            const p = item.mapToItem(win.contentItem, item.width / 2, 0)
            ax = p.x; ay = p.y; k = i
            showT.restart()
        }
        function hideSoon() { showT.stop(); hideT.restart() }
        Timer { id: showT; interval: 220; onTriggered: spaceTip.shown = true }
        Timer { id: hideT; interval: 80; onTriggered: spaceTip.shown = false }
        Rectangle {
            id: card
            width: tipRow.implicitWidth + 24; height: 40; radius: 12
            color: win.light ? "#ffffff" : Qt.rgba(0.13, 0.13, 0.16, 0.98)
            border.width: 1; border.color: spaceTip.tint ? Qt.alpha(spaceTip.tint[0], 0.55) : win.hl(0.14)
            Row {
                id: tipRow
                anchors.centerIn: parent
                spacing: 10
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24; height: 24; radius: 7
                    gradient: Gradient {
                        GradientStop { position: 0; color: spaceTip.tint ? Qt.alpha(spaceTip.tint[0], 0.30) : win.hl(0.10) }
                        GradientStop { position: 1; color: spaceTip.tint ? Qt.alpha(spaceTip.tint[1], 0.30) : win.hl(0.06) }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: spaceTip.sp && spaceTip.sp.icon ? spaceTip.sp.icon : (spaceTip.sp ? spaceTip.sp.name.charAt(0).toUpperCase() : "")
                        color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.Bold
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Text { text: spaceTip.sp ? spaceTip.sp.name : ""; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
                    Text {
                        text: (spaceTip.k === win.cur ? "espaço atual" : "clique para abrir") + "  ·  Ctrl+Alt+" + (spaceTip.k + 1)
                        color: t.fgFaint; font.family: win.ui; font.pixelSize: 10
                    }
                }
            }
        }
        // setinha apontando para o ícone
        Rectangle {
            width: 10; height: 10; rotation: 45
            x: Math.max(10, Math.min(card.width - 20, spaceTip.ax - spaceTip.x - 5))
            y: card.height - 6
            color: card.color
            border.width: 1; border.color: card.border.color
            z: -1
        }
        Rectangle {      // tapa a borda de cima da setinha
            x: Math.max(8, Math.min(card.width - 22, spaceTip.ax - spaceTip.x - 7)); y: card.height - 2
            width: 14; height: 2; color: card.color
        }
    }

    // ================================================================ COR E ÍCONE DO GRUPO
    Popup {
        id: folderEd
        property var uid: null
        readonly property var f: uid !== null ? win.tabOf(uid) : null
        z: 83
        padding: 14
        width: 270
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        function edit(u, item, mx, my) {
            uid = u
            const p = item.mapToItem(Overlay.overlay, mx || 0, my || 0)
            x = Math.min(p.x, win.width - width - 8)
            y = Math.min(p.y, win.height - 260)
            open()
        }
        background: Rectangle { radius: 14; color: win.card; border.width: 1; border.color: win.hl(0.14) }
        contentItem: Column {
            spacing: 10
            Text { text: "COR DO GRUPO"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
            Row {
                spacing: 6
                Repeater {
                    model: win.groupColorIds
                    Rectangle {
                        required property string modelData
                        readonly property bool sel: folderEd.f !== null && folderEd.f.color === modelData
                        width: 24; height: 24; radius: 12
                        color: win.groupColor(modelData)
                        border.width: sel ? 3 : 0; border.color: t.fg
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.setFolder(folderEd.uid, "color", modelData) }
                    }
                }
            }
            Text { text: "ÍCONE"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
            Flow {
                width: parent.width; spacing: 4
                Repeater {
                    model: ["", "📚", "💼", "🛒", "✈️", "🎵", "🎬", "💰", "🎨", "💻", "🏋️", "📰", "🍳", "📅", "✉️", "🎮", "🏠", "🚀", "⭐", "🔥", "💡", "🧪", "❤️", "📝"]
                    Rectangle {
                        required property string modelData
                        readonly property bool sel: folderEd.f !== null && (folderEd.f.icon || "") === modelData
                        width: 28; height: 28; radius: 8
                        color: sel ? win.hl(0.22) : icMa2.containsMouse ? win.hl(0.10) : "transparent"
                        Text { anchors.centerIn: parent; text: modelData || "▤"; color: folderEd.f ? win.groupColor(folderEd.f.color) : t.fgDim; font.pixelSize: modelData ? 15 : 13 }
                        MouseArea { id: icMa2; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.setFolder(folderEd.uid, "icon", modelData) }
                    }
                }
            }
        }
    }

    // ================================================================ EDITAR ESPAÇO
    Popup {
        id: spaceEd
        property int k: -1
        readonly property var sp: win.spaces[k] || null
        z: 82
        padding: 14
        width: 284
        modal: false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        function edit(i, item) {
            k = i
            nameField.text = win.spaces[i].name
            const p = (item || sidebar).mapToItem(Overlay.overlay, 0, 0)
            x = Math.max(8, Math.min(p.x - 20, win.width - width - 8))
            open()
            y = Math.max(8, p.y - implicitHeight - 10)
            nameField.forceActiveFocus(); nameField.selectAll()
        }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 } NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: 150; easing.type: Easing.OutCubic } }
        exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 90 } }
        background: Rectangle { radius: 16; color: win.card; border.width: 1; border.color: win.hl(0.12) }
        contentItem: Column {
            spacing: 12
            TextField {
                id: nameField
                width: parent.width; height: 36
                color: t.fg; font.family: win.ui; font.pixelSize: 14; font.weight: Font.DemiBold
                leftPadding: 12
                background: Rectangle { radius: 10; color: win.hl(0.07); border.width: 1; border.color: nameField.activeFocus ? win.hl(0.3) : "transparent" }
                onTextEdited: if (text.trim()) win.setSpace(spaceEd.k, "name", text.trim().slice(0, 24))
                onAccepted: spaceEd.close()
            }
            Text { text: "ÍCONE"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
            Flow {
                width: parent.width
                spacing: 4
                Repeater {
                    model: ["", "💼", "🏠", "📚", "🎓", "🇬🇧", "💬", "🎨", "🎵", "🎮", "💡", "⭐", "🔥", "🌿", "☕", "🧪", "📈", "🛒", "✈️", "🏋️", "❤️", "🐾", "🚀", "📝"]
                    Rectangle {
                        required property string modelData
                        readonly property bool sel: spaceEd.sp !== null && (spaceEd.sp.icon || "") === modelData
                        width: 28; height: 28; radius: 8
                        color: sel ? win.hl(0.24) : icMa.containsMouse ? win.hl(0.12) : "transparent"
                        border.width: sel ? 1 : 0; border.color: win.hl(0.4)
                        Text { anchors.centerIn: parent; text: modelData || "∅"; color: t.fgDim; font.pixelSize: modelData ? 16 : 13 }
                        MouseArea { id: icMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.setSpace(spaceEd.k, "icon", modelData) }
                    }
                }
            }
            Text { text: "COR"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: ["", "coral", "ambar", "lima", "mar", "ceu", "indigo", "uva", "rosa", "noite", "grafite"]
                    Rectangle {
                        id: chip
                        required property string modelData
                        readonly property var c: win.spaceColors[modelData] || null
                        readonly property bool sel: spaceEd.sp !== null && (spaceEd.sp.color || "") === modelData
                        width: 22; height: 22; radius: 11
                        border.width: sel ? 2 : 1
                        border.color: sel ? win.selBg : win.hl(0.2)
                        gradient: Gradient {
                            GradientStop { position: 0; color: chip.c ? chip.c[0] : win.hl(0.06) }
                            GradientStop { position: 1; color: chip.c ? chip.c[1] : win.hl(0.06) }
                        }
                        Text { anchors.centerIn: parent; visible: !chip.c; text: "∅"; color: t.fgDim; font.pixelSize: 11 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.setSpace(spaceEd.k, "color", chip.modelData) }
                    }
                }
            }
            Text { text: "INTENSIDADE DA COR"; color: t.fgFaint; font.family: win.ui; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 1.4 }
            Item {
                width: parent.width; height: 22
                Rectangle {
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                    height: 6
                    radius: 3
                    color: win.hl(0.14)
                }
                Rectangle {
                    width: 16; height: 16; radius: 8; color: win.selBg
                    anchors.verticalCenter: parent.verticalCenter
                    x: ((spaceEd.sp && spaceEd.sp.intensity !== undefined ? spaceEd.sp.intensity : 1) / 1.5) * (parent.width - width)
                }
                MouseArea {
                    anchors.fill: parent; preventStealing: true; cursorShape: Qt.PointingHandCursor
                    function set(mx) { win.setSpace(spaceEd.k, "intensity", Math.round(Math.max(0, Math.min(1, mx / width)) * 150) / 100) }
                    onPressed: m => set(m.x)
                    onPositionChanged: m => { if (pressed) set(m.x) }
                }
            }
            // contas separadas (perfil próprio)
            Rectangle {
                width: parent.width; height: 54; radius: 12
                color: sepMa.containsMouse ? win.hl(0.09) : win.hl(0.05)
                Column {
                    anchors { left: parent.left; leftMargin: 12; right: sw.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    Text { text: "Contas separadas"; color: t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
                    Text { width: parent.width; text: "logins e cookies só deste espaço"; elide: Text.ElideRight; color: t.fgFaint; font.family: win.ui; font.pixelSize: 11 }
                }
                Rectangle {
                    id: sw
                    readonly property bool on: spaceEd.sp !== null && !!spaceEd.sp.separate
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    width: 38; height: 22; radius: 11
                    color: on ? "#30d158" : win.hl(0.18)
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Rectangle {
                        width: 18; height: 18; radius: 9; color: "#ffffff"
                        y: 2; x: sw.on ? 18 : 2
                        Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    }
                }
                MouseArea { id: sepMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.toggleSeparate(spaceEd.k) }
            }
            Row {
                spacing: 8
                Btn { text: "Novo espaço"; onClicked: { spaceEd.close(); const k = win.addSpace(); Qt.callLater(() => spaceEd.edit(k, spaceRep.itemAt(k))) } }
                Btn {
                    text: "Apagar"
                    visible: win.spaces.length > 1
                    onClicked: { const k = spaceEd.k; spaceEd.close(); win.deleteSpace(k) }
                }
            }
        }
    }

    // ================================================================ MENU DO BOTÃO DIREITO
    Popup {
        id: ctx
        property var items: []           // [{ label, act, danger, off, keep }]
        property bool renaming: false
        property var renameDone: null
        z: 80
        padding: 6
        modal: false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onClosed: renaming = false
        function place(item, mx, my) {
            const p = item.mapToItem(Overlay.overlay, mx, my)
            x = Math.max(8, Math.min(p.x, win.width - 230))
            y = Math.max(8, Math.min(p.y, win.height - (renaming ? 50 : items.length * 34 + 16) - 8))
        }
        function startRename(text, done) {
            renameDone = done
            renaming = true
            renameField.text = text
            renameField.selectAll()
            renameField.forceActiveFocus()
        }
        function openTab(uid, item, mx, my) {
            const s = win.space
            const i = s.tabs.findIndex(t => t.uid === uid)
            const x = s.tabs[i]
            if (!x) return
            const pinned = win.zoneOf(x) === "pin"
            const blank = win.isNewTab(x.url)
            const out = []
            if (!blank) out.push(pinned ? { label: "Desafixar deste espaço", act: () => win.unpinFromSpace(uid) }
                                        : { label: "Fixar neste espaço", act: () => win.pinToSpace(uid) })
            if (pinned && x.home && x.url !== x.home) out.push({ label: "Voltar ao endereço fixado", act: () => win.resetPinned(uid) })
            out.push({ label: "Fixar nos atalhos do topo", act: () => win.favFromTab(uid), off: blank || backend.isPinned(x.url) })
            if (win.curTab && win.curTab.uid !== uid && !(x.grp && x.grp === win.curTab.grp))
                out.push({ label: "Dividir a tela com a aba atual", act: () => win.splitWith(uid, win.curTab.uid) })
            if (x.grp) out.push({ label: "Tirar da tela dividida", act: () => win.unsplit(uid) })
            out.push({ label: "Renomear aba", keep: true, act: () => ctx.startRename(win.displayTitle(x), n => win.renameTab(uid, n)) })
            if (/^https?:/.test(x.url)) out.push({ label: "Enviar para o celular", act: () => backend.sendToPhone(x.url) })
            if (/^https?:/.test(x.url)) out.push({ label: "Boost deste site…", act: () => { win.activate(win.space.tabs.findIndex(t => t.uid === uid)); boostPanel.show() } })
            if (!blank && win.hostOf(x.url)) out.push({ label: "Sempre abrir " + win.hostOf(x.url) + " em " + win.space.name, act: () => backend.addRule(win.hostOf(x.url), win.space.name) })
            out.push({ label: "Novo grupo com esta aba", keep: true, act: () => { const f = win.newFolder(win.zoneOf(x), x.folder, uid); ctx.startRename(f.name, n => win.renameFolder(f.uid, n)) } })
            win.spaces.forEach((sp, k) => { if (k !== win.cur) out.push({ label: "Mover para " + sp.name, act: () => win.moveToSpace(uid, k) }) })
            if (win.views[uid]) out.push({ label: x.muted ? "Ativar o som" : "Silenciar aba", act: () => win.toggleMute(uid) })
            if (win.zoneOf(x) === "open") out.push({ label: "Guardar as abas abaixo no arquivo", act: () => win.archiveBelow(uid) })
            if (pinned) out.push({ label: "Editar endereço fixado…", keep: true, act: () => ctx.startRename(x.home || x.url, n => win.setPinnedHome(uid, n)) })
            if (pinned && x.home && x.url !== x.home) out.push({ label: "Usar o endereço atual como fixado", act: () => win.setPinnedHome(uid, x.url) })
            if (/^https?:/.test(x.url)) out.push({ label: "Traduzir a página", act: () => { win.activate(win.space.tabs.findIndex(t => t.uid === uid)); win.translatePage() } })
            out.push({ label: "Duplicar aba", act: () => win.newTab(x.url, true), off: blank })
            out.push(pinned ? { label: "Remover aba fixa", danger: true, act: () => { const k = win.space.tabs.findIndex(t => t.uid === uid); if (k >= 0) win.closeTab(k, true) } }
                            : { label: "Fechar aba", danger: true, act: () => { const k = win.space.tabs.findIndex(t => t.uid === uid); if (k >= 0) win.closeTab(k) } })
            renaming = false
            items = out
            place(item, mx, my); open()
        }
        function openSelection(item, mx, my) {
            const n = win.selected.length
            renaming = false
            items = [
                { label: "Novo grupo com " + n + " abas", keep: true, act: () => win.groupSelected() },
                { label: "Copiar " + n + " links", act: () => win.copySelected() },
                { label: "Guardar " + n + " abas no arquivo", act: () => win.archiveSelected() }
            ].concat(win.spaces.map((sp, k) => k === win.cur ? null : { label: "Mover " + n + " abas para " + sp.name, act: () => win.moveSelected(k) }).filter(o => o))
             .concat([{ label: "Fechar " + n + " abas", danger: true, act: () => win.closeSelected() }, { label: "Tirar a seleção", act: () => win.clearSelection() }])
            place(item, mx, my); open()
        }
        function openFolder(uid, item, mx, my) {
            const f = win.tabOf(uid)
            if (!f) return
            renaming = false
            items = [
                { label: "Renomear", keep: true, act: () => ctx.startRename(f.name, n => win.renameFolder(uid, n)) },
                { label: "Cor e ícone…", act: () => folderEd.edit(uid, item, mx, my) },
                { label: "Copiar todos os links", act: () => win.copyFolderLinks(uid) },
                { label: "Colar link aqui", act: () => win.pasteIntoFolder(uid) },
                { label: "Duplicar grupo", act: () => win.duplicateFolder(uid) },
                { label: "Novo grupo dentro", keep: true, act: () => { const g = win.newFolder(f.zone, uid); f.open = true; ctx.startRename(g.name, n => win.renameFolder(g.uid, n)) } },
                { label: f.zone === "pin" ? "Mover para as abas soltas" : "Fixar o grupo neste espaço",
                  act: () => win.moveItem(uid, f.zone === "pin" ? "open" : "pin", "", null) },
                { label: "Desfazer o grupo (as abas ficam)", danger: true, act: () => win.deleteFolder(uid) }
            ]
            place(item, mx, my); open()
        }
        function openDivider(item, mx, my) {
            renaming = false
            items = [
                { label: "Novo grupo fixo", keep: true, act: () => { const f = win.newFolder("pin", ""); ctx.startRename(f.name, n => win.renameFolder(f.uid, n)) } },
                { label: "Arrumar abas soltas em pastas", act: () => win.tidy(), off: win.tidying },
                { label: "Dar nomes curtos às abas (IA)", act: () => win.renameAllAI(), off: win.renamingAI },
                { label: "Limpar abas soltas", act: () => win.clearOpen() },
                { label: "Abas arquivadas…", act: () => arch.show() }
            ]
            place(item, mx, my); open()
        }
        function openPin(i, item) {
            const p = backend.pins[i]
            renaming = false
            items = [
                { label: "Abrir em nova aba", act: () => win.newTab(p.url) },
                { label: "Renomear", act: () => ctx.startRename(p.name, n => backend.renamePin(i, n)), keep: true },
                { label: "Mover para a esquerda", act: () => backend.movePin(i, i - 1), off: i === 0 },
                { label: "Mover para a direita", act: () => backend.movePin(i, i + 1), off: i === backend.pins.length - 1 },
                { label: "Tirar dos atalhos", act: () => backend.removePin(i), danger: true }
            ]
            place(item, item.width / 2, item.height + 4); open()
        }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 110 } NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: 140; easing.type: Easing.OutCubic } }
        exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 90 } }
        background: Rectangle {
            radius: 12
            color: win.card
            border.width: 1; border.color: win.hl(0.12)
        }
        contentItem: Column {
            width: 210
            spacing: 2
            TextField {
                id: renameField
                visible: ctx.renaming
                width: parent.width; height: 34
                color: t.fg; font.family: win.ui; font.pixelSize: 13
                leftPadding: 10
                background: Rectangle { radius: 8; color: win.hl(0.08); border.width: 1; border.color: win.hl(0.25) }
                onAccepted: { if (ctx.renameDone) ctx.renameDone(text); ctx.close() }
                Keys.onEscapePressed: ctx.close()
            }
            Repeater {
                model: ctx.renaming ? [] : ctx.items
                Rectangle {
                    required property var modelData
                    width: 210; height: 32; radius: 8
                    readonly property bool off: !!modelData.off
                    color: rowMa.containsMouse && !off ? (modelData.danger ? Qt.rgba(1, 0.27, 0.23, 0.22) : win.hl(0.12)) : "transparent"
                    Text {
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        text: modelData.label
                        color: parent.off ? t.fgDim : modelData.danger ? "#ff6b61" : t.fg
                        opacity: parent.off ? 0.5 : 1
                        font.family: win.ui; font.pixelSize: 13
                    }
                    MouseArea {
                        id: rowMa
                        anchors.fill: parent; hoverEnabled: true
                        cursorShape: parent.off ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onClicked: { if (parent.off) return; const d = modelData; if (!d.keep) ctx.close(); d.act() }
                    }
                }
            }
        }
    }

    // ================================================================ COMPONENTES
    component IconBtn: Rectangle {
        id: ib
        property string glyph
        property string tip: ""
        property bool small: false
        property bool big: false
        property string fx: ""          // "spin" (↻ gira) ou "left"/"right" (seta dá um toque)
        signal clicked()
        signal rightClicked()
        width: small ? 24 : 32; height: width; radius: small ? 7 : 9
        color: ima.containsMouse && ib.enabled ? win.hl(0.14) : "transparent"
        opacity: enabled ? 1 : 0.35
        Text {
            id: ibT
            anchors.centerIn: parent; anchors.verticalCenterOffset: ib.big ? -2 : 0
            text: ib.glyph; color: t.fgSoft; font.family: win.ui; font.pixelSize: ib.big ? 22 : ib.small ? 14 : 16
            transform: Translate { id: ibNudge }
        }
        RotationAnimation { id: ibSpin; target: ibT; from: 0; to: 360; duration: 520; easing.type: Easing.OutCubic }
        SequentialAnimation {
            id: ibPush
            NumberAnimation { target: ibNudge; property: "x"; to: ib.fx === "left" ? -4 : 4; duration: 90; easing.type: Easing.OutQuad }
            NumberAnimation { target: ibNudge; property: "x"; to: 0; duration: 220; easing.type: Easing.OutBack }
        }
        MouseArea {
            id: ima; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            pressAndHoldInterval: 450
            onPressAndHold: ib.rightClicked()
            onClicked: m => {
                if (!ib.enabled) return
                if (m.button === Qt.RightButton) { ib.rightClicked(); return }
                if (ib.fx === "spin") ibSpin.restart(); else if (ib.fx) ibPush.restart()
                ib.clicked()
            }
        }
        ToolTip.visible: tip !== "" && ima.containsMouse
        ToolTip.delay: 500
        ToolTip.text: tip
    }
    component Btn: Rectangle {
        id: b
        property string text
        property bool primary: false
        signal clicked()
        height: 32; radius: 16
        width: bl.implicitWidth + 28
        color: primary ? win.selBg : (bma.containsMouse ? win.hl(0.18) : win.hl(0.1))
        Text { id: bl; anchors.centerIn: parent; text: b.text; color: b.primary ? win.selFg : t.fg; font.family: win.ui; font.pixelSize: 13; font.weight: Font.DemiBold }
        MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }

    Item {
        id: toast
        z: 60
        anchors { horizontalCenter: pageArea.horizontalCenter; bottom: pageArea.bottom; bottomMargin: 22 }
        width: 1; height: 1
        property var items: []
        property int seq: 0
        function show(text) {
            const it = { id: ++seq, text: text, t: Date.now() }
            items = items.filter(x => x.text !== text).concat([it]).slice(-3)
        }
        Timer {
            interval: 300; repeat: true; running: toast.items.length > 0
            onTriggered: { const now = Date.now(); const keep = toast.items.filter(x => now - x.t < 3600); if (keep.length !== toast.items.length) toast.items = keep }
        }
        Repeater {
            model: toast.items
            Rectangle {
                id: tn
                required property var modelData
                required property int index
                readonly property int fromTop: toast.items.length - 1 - index
                anchors.horizontalCenter: parent.horizontalCenter
                y: -height - fromTop * 10
                scale: 1 - fromTop * 0.05
                opacity: fromTop > 2 ? 0 : 1 - fromTop * 0.25
                z: 10 - fromTop
                Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                width: tnT.implicitWidth + 34; height: 40; radius: 20
                color: win.light ? "#1c1c1e" : "#ffffff"
                Text { id: tnT; anchors.centerIn: parent; text: tn.modelData.text; color: win.light ? "#ffffff" : "#000000"; font.family: win.ui; font.pixelSize: 13; font.weight: Font.Medium }
                Component.onCompleted: enter.start()
                ParallelAnimation {
                    id: enter
                    NumberAnimation { target: tn; property: "anchors.verticalCenterOffset"; from: 0; to: 0; duration: 1 }
                    NumberAnimation { target: tn; property: "opacity"; from: 0; to: 1; duration: 180 }
                }
            }
        }
    }
}
