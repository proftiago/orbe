// Lançador e busca universal que nascem da ilha (SUPER + Space).
// Sem busca: os apps mais usados. Digitando, junta numa lista só:
//   - contas ("15% de 320", "(3+4)*2") e conversões ("10 km em mi", "30 c to f")
//     → Enter copia o resultado
//   - apps
//   - ações do sistema (bloquear, gravar tela, foco, emojis…) e páginas das
//     Configurações
//   - arquivos e pastas da pasta pessoal (fd)
//   - pesquisar na web (e, se for um endereço, criar web app)
//   - fusos ("hora em lisboa"), datas ("dias até 28/11"), unidades, emojis
//     ("emoji fogo"), atalhos da web ("yt …", "wiki …"), janelas abertas
//     ("w chrome"), fechar programa ("fechar chrome") e ações dos apps
//   - "?" lista tudo o que a busca sabe fazer, com exemplos (LauncherExtras.js)
// ↑/↓ escolhem, Enter abre, Esc fecha. O "+" abre o criador de web apps.
// Fechar sem escolher nada guarda o texto para a próxima vez.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"
import "../kit"
import Quickshell.Hyprland
import "LauncherExtras.js" as X

Item {
    id: root
    signal closeRequested()
    signal webAppRequested(string url)
    signal panelRequested(string name)     // abre outro painel da ilha (clipOpen, emojiOpen…)
    function looksLikeUrl(q) { return /^(https?:\/\/)?[^\s\/]+\.[a-z]{2,}(\/\S*)?$/i.test(q.trim()) }
    property bool active: false

    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string home: Quickshell.env("HOME")
    readonly property string scripts: Paths.lib + "/"
    readonly property int rowH: look === "spotlight" || look === "launchpad" ? 48 : 44
    // "grande": no meio da tela (barra pill única), com a grade de apps
    property bool grand: false
    // Sem busca: grade com os apps mais usados (no modo grande, todos)
    readonly property bool gridMode: query.trim() === ""
    // Visual (Aparência › Launcher): "classic" | "spotlight" (lista + prévia) |
    // "launchpad" (tela cheia; vira o Spotlight ao digitar)
    property string look: "classic"
    readonly property bool pad: look === "launchpad"
    readonly property bool spot: look === "spotlight"
    property real padWidth: 1200            // espaço da tela cheia (LaunchpadWindow)
    property real padHeight: 700
    // Launchpad do macOS: páginas de 7 × 5 ícones grandes, bolinhas embaixo
    readonly property int padCols: 7
    readonly property int padRows: Math.max(3, Math.min(5, Math.floor((padHeight - 110) / 150)))
    readonly property int padCellW: Math.floor(Math.min(padWidth, 1400) / padCols)
    readonly property int padCellH: Math.min(176, Math.floor((padHeight - 110) / padRows))
    readonly property int perPage: padCols * padRows
    property bool kbNav: false             // seleção só aparece andando pelo teclado (como no Mac)
    readonly property int cols: pad ? (gridMode ? padCols : Math.max(5, Math.min(8, Math.floor(padWidth / 160)))) : spot ? 6 : grand ? 6 : 5
    readonly property int gridRows: pad ? Math.max(2, Math.floor((padHeight - 120) / 150)) : grand ? 4 : 2
    readonly property int maxRows: spot ? 9 : grand ? 8 : 6
    readonly property color tint: ShellState.mono ? ShellState.fg : ShellState.accent
    readonly property var sel: items[current] ?? null
    // Launchpad buscando (como no macOS): os apps achados ficam na grade e o
    // resto (contas, arquivos, ações…) numa lista curta embaixo
    readonly property bool padSearch: pad && !gridMode
    readonly property int appCount: padSearch ? items.findIndex(i => i.kind !== "app") < 0 ? items.length : items.findIndex(i => i.kind !== "app") : 0
    readonly property var gridItems: padSearch ? items.slice(0, appCount) : items
    readonly property int listOffset: padSearch ? appCount : 0
    readonly property bool inGrid: gridMode || (padSearch && current < appCount)
    readonly property Item searchItem: searchBox    // o Launchpad põe o vidro atrás dela

    width: pad ? padWidth : spot ? 800 : grand ? 660 : 440
    implicitWidth: width
    implicitHeight: col.implicitHeight

    // ---------- Uso (ordena os mais abertos primeiro) ----------
    FileView {
        id: usageFile
        path: Quickshell.statePath("launcher-usage.json")
        blockLoading: true
        printErrors: false
    }
    property var usage: ({})
    Component.onCompleted: {
        try { usage = JSON.parse(usageFile.text() || "{}") } catch (e) { usage = {} }
        X.setTranslator(s => I18n.t(s), I18n.isPortuguese)
    }

    // Apps feitos para outro ambiente (OnlyShowIn=GNOME, NotShowIn=Hyprland…):
    // o Quickshell não filtra, então lemos dos .desktop
    property var hiddenIds: ({})
    Process {
        running: true
        command: ["sh", "-c", `
            for d in "$HOME/.local/share/applications" /usr/local/share/applications /usr/share/applications /var/lib/flatpak/exports/share/applications; do
                [ -d "$d" ] || continue
                grep -lE '^(OnlyShowIn|NotShowIn)=' "$d"/*.desktop 2>/dev/null | while read -r f; do
                    only=$(grep -m1 '^OnlyShowIn=' "$f" | cut -d= -f2); not=$(grep -m1 '^NotShowIn=' "$f" | cut -d= -f2)
                    if { [ -n "$only" ] && ! echo ";$only" | grep -qi ';hyprland;'; } || echo ";$not" | grep -qi ';hyprland;'; then
                        basename "$f" .desktop
                    fi
                done
            done`]
        stdout: StdioCollector {
            onStreamFinished: {
                const h = {}
                for (const id of text.split("\n")) if (id) h[id] = true
                root.hiddenIds = h
            }
        }
    }

    // ---------- Busca ----------
    property string query: ""
    property int current: 0

    property string pending: ""            // texto para já abrir buscando (qs ipc call island search …)
    property string lastQuery: ""          // fechou sem escolher nada: volta selecionado
    property bool acted: false
    onActiveChanged: {
        if (active) {
            const t = pending || lastQuery
            search.text = t
            query = t
            pending = ""
            acted = false
            files = []
            lastMouse = Qt.point(-1, -1)
            current = 0
            kbNav = false
            padGrid.reset()
            focusLater.restart()
            if (!ratesProc.running) ratesProc.running = true
            if (!tzProc.running) tzProc.running = true
            if (!winProc.running) winProc.running = true
            procs = []
        } else {
            lastQuery = acted ? "" : query
        }
    }
    Timer { id: focusLater; interval: 60; onTriggered: { search.forceActiveFocus(); search.selectAll() } }

    // ---------- Fusos, janelas, emojis e processos ----------
    property var tz: null
    Process {
        id: tzProc
        command: [root.scripts + "orbe-tz"]
        stdout: StdioCollector { onStreamFinished: { try { root.tz = JSON.parse(text) } catch (e) {} } }
    }
    property var windows: []
    Process {
        id: winProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.windows = JSON.parse(text).filter(c => c.mapped !== false && c.title && c.class !== "org.quickshell")
                        .sort((a, b) => a.focusHistoryID - b.focusHistoryID)
                        .map(c => ({ address: c.address, title: c.title, cls: c.class, ws: c.workspace.id }))
                } catch (e) {}
            }
        }
    }
    FileView { id: emojiFile; path: Quickshell.shellPath("services/emoji.json"); blockLoading: true; printErrors: false }
    property var emojis: null
    function loadEmojis() { if (!emojis) { try { emojis = JSON.parse(emojiFile.text()) } catch (e) { emojis = [] } } }
    // Fechar programa: só os seus processos, e nunca os que fazem o sistema funcionar
    readonly property var protectedProcs: ["Hyprland", "hyprland", "qs", "quickshell", "systemd", "dbus-broker", "dbus-daemon", "pipewire", "pipewire-pulse",
        "wireplumber", "xdg-desktop-portal", "xdg-desktop-por", "greetd", "gnome-keyring-d", "ssh-agent", "orbe-shell", "hyprpolkitagent", "ps", "sh", "bash", "zsh", "fish", "claude", "node"]
    property var procs: []
    Process {
        id: psProc
        command: ["ps", "-u", Quickshell.env("USER"), "-o", "pid=,rss=,comm="]
        stdout: StdioCollector {
            onStreamFinished: {
                const by = {}
                for (const l of text.split("\n")) {
                    const m = l.trim().match(/^(\d+)\s+(\d+)\s+(.+)$/)
                    if (!m || root.protectedProcs.includes(m[3])) continue
                    const b = by[m[3]] ?? (by[m[3]] = { name: m[3], pids: [], kb: 0 })
                    b.pids.push(m[1]); b.kb += parseInt(m[2])
                }
                root.procs = Object.values(by).sort((a, b) => b.kb - a.kb)
            }
        }
    }

    function score(name, extra, q) {
        name = (name || "").toLowerCase()
        if (q === "") return 0
        if (name.startsWith(q)) return 100
        if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q))) return 80
        if (name.includes(q)) return 60
        if ((extra || "").toLowerCase().includes(q)) return 40
        // Letras na ordem, não necessariamente juntas ("ff" → Firefox)
        let i = 0
        for (const c of name) if (c === q[i]) i++
        return i === q.length ? 20 : -1
    }

    // ---------- Apps ----------
    readonly property var apps: {
        const q = query.trim().toLowerCase()
        const out = []
        for (const e of DesktopEntries.applications.values) {
            if (e.noDisplay || hiddenIds[e.id]) continue
            const s = score(e.name, [e.genericName, e.comment, (e.keywords || []).join(" "), e.id].join(" "), q)
            if (s < 0) continue
            out.push({ e: e, s: s + Math.min(10, (usage[e.id] || 0)) })
        }
        out.sort((a, b) => (b.s - a.s) || a.e.name.localeCompare(b.e.name))
        return out.map(x => ({
            kind: "app", title: x.e.name, sub: x.e.genericName || x.e.comment || "",
            icon: x.e.icon, entry: x.e
        }))
    }

    // ---------- Contas e conversões ----------
    function fmtNum(n) {
        if (!isFinite(n)) return ""
        const r = Math.round(n * 1e6) / 1e6
        return r.toLocaleString(I18n.locale, "f", r % 1 === 0 ? 0 : Math.min(6, (String(r).split(".")[1] || "").length))
    }
    readonly property var units: ({
        // comprimento (base: metro), massa (grama), volume (litro)
        km: ["len", 1000], m: ["len", 1], cm: ["len", 0.01], mm: ["len", 0.001],
        mi: ["len", 1609.344], ft: ["len", 0.3048], "in": ["len", 0.0254], yd: ["len", 0.9144],
        kg: ["mass", 1000], g: ["mass", 1], mg: ["mass", 0.001], lb: ["mass", 453.59237], oz: ["mass", 28.349523125],
        l: ["vol", 1], ml: ["vol", 0.001], gal: ["vol", 3.785411784],
        c: ["temp"], f: ["temp"], k: ["temp"]
    })
    function convert(v, a, b) {
        const ua = units[a], ub = units[b]
        if (!ua || !ub || ua[0] !== ub[0]) return NaN
        if (ua[0] !== "temp") return v * ua[1] / ub[1]
        const c = a === "c" ? v : a === "f" ? (v - 32) * 5 / 9 : v - 273.15
        return b === "c" ? c : b === "f" ? c * 9 / 5 + 32 : c + 273.15
    }
    // ---------- Câmbio: "100 dólares", "50 usd em brl", "R$ 200 em euro" ----------
    property var rates: null               // { date, rates: { BRL: 5.2, ... } } (base dólar)
    Process {
        id: ratesProc
        command: [root.scripts + "orbe-info", "rates"]
        stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); if (r.rates) root.rates = r } catch (e) {} } }
    }
    readonly property var currencies: ({
        "usd": "USD", "dolar": "USD", "dolares": "USD", "dollar": "USD", "dollars": "USD", "us$": "USD", "$": "USD",
        "brl": "BRL", "real": "BRL", "reais": "BRL", "r$": "BRL",
        "eur": "EUR", "euro": "EUR", "euros": "EUR", "€": "EUR",
        "gbp": "GBP", "libra": "GBP", "libras": "GBP", "pound": "GBP", "pounds": "GBP", "£": "GBP",
        "jpy": "JPY", "iene": "JPY", "ienes": "JPY", "yen": "JPY",
        "cad": "CAD", "aud": "AUD", "chf": "CHF", "cny": "CNY", "yuan": "CNY", "mxn": "MXN", "ars": "ARS"
    })
    readonly property var symbols: ({ USD: "US$", BRL: "R$", EUR: "€", GBP: "£", JPY: "¥" })
    function money(v, cur) {
        return (symbols[cur] ? symbols[cur] + " " : "") + v.toLocaleString(I18n.locale, "f", 2) + (symbols[cur] ? "" : " " + cur)
    }
    function currencyOf(w) { return currencies[(w || "").normalize("NFD").replace(/[̀-ͯ]/g, "")] }
    readonly property var exchange: {
        const q = query.trim().toLowerCase()
        if (!rates || !/\d/.test(q)) return null
        // [símbolo] número [moeda] [em|para|to|in moeda]
        const m = q.match(/^(r\$|us\$|\$|€|£)?\s*(\d+(?:[.,]\d+)?)\s*([a-zà-ú$€£]+)?(?:\s+(?:em|para|to|in)\s+([a-zà-ú$€£]+))?$/)
        if (!m) return null
        const from = currencyOf(m[1]) ?? currencyOf(m[3])
        if (!from || (m[1] && m[3] && currencyOf(m[3]) !== from)) return null
        const to = m[4] ? currencyOf(m[4]) : (from === "BRL" ? "USD" : "BRL")
        const r = rates.rates
        if (!to || to === from || !r[from] || !r[to]) return null
        const v = parseFloat(m[2].replace(",", ".")) / r[from] * r[to]
        return { value: v.toFixed(2), text: money(v, to), sub: money(parseFloat(m[2].replace(",", ".")), from) + " · " + I18n.t("cotação de") + " " + rates.date }
    }

    readonly property var calc: {
        const q = query.trim()
        if (q === "" || !/\d|pi|π/i.test(q)) return null
        return X.units(q, fmtNum) ?? X.calc(q, fmtNum)
    }

    // ---------- Ações e páginas das Configurações ----------
    function ipc(args) { return () => Quickshell.execDetached(["qs", "ipc", "call"].concat(args)) }
    readonly property var actions: [
        { title: I18n.t("Bloquear a tela"), keys: "lock bloquear tela", glyph: "󰌾", run: () => Quickshell.execDetached([scripts + "lock-screen"]) },
        { title: I18n.t("Suspender"), keys: "sleep suspend suspender dormir", glyph: "󰒲", run: () => Quickshell.execDetached(["systemctl", "suspend"]) },
        { title: I18n.t("Menu de energia"), keys: "power shutdown restart logout desligar reiniciar sair energia", glyph: "󰐥", panel: "powerOpen" },
        { title: I18n.t("Captura de tela"), keys: "screenshot print captura tela", glyph: "󰹑", run: () => Quickshell.execDetached(["sh", "-c", "sleep 0.4; " + scripts + "screenshot.sh area"]) },
        { title: Recorder.recording ? I18n.t("Parar gravação") : I18n.t("Gravar a tela"), keys: "record gravar video tela screen", glyph: "󰑊", run: () => Recorder.toggle(false) },
        { title: I18n.t("Histórico da área de transferência"), keys: "clipboard copiar colar historico", glyph: "󰅌", panel: "clipOpen" },
        { title: I18n.t("Emojis"), keys: "emoji emojis", glyph: "󰞅", panel: "emojiOpen" },
        { title: I18n.t("Guia de atalhos"), keys: "shortcuts keybinds atalhos teclas teclado ajuda help", glyph: "󰌌", run: () => Quickshell.execDetached(["qs", "ipc", "call", "keybinds", "toggle"]) },
        { title: I18n.t("Monitor do sistema"), keys: "system monitor task manager cpu memoria processos travado encerrar", glyph: "󰍛", panel: "sysOpen" },
        { title: I18n.t("Timer e cronômetro"), keys: "timer cronometro stopwatch alarme", glyph: "󰔟", panel: "open" },
        { title: I18n.t("Estilo e cores"), keys: "style color cor cores tema wallpaper", glyph: "󰏘", panel: "styleOpen" },
        { title: I18n.t("Novo wallpaper"), keys: "wallpaper papel parede wallhaven", glyph: "󰋩", run: () => Quickshell.execDetached([scripts + "wallhaven.sh"]) },
        { title: I18n.t("Foco: ") + I18n.t("Trabalho"), keys: "focus foco trabalho work", glyph: "󰃖", run: () => Focus.set("work") },
        { title: I18n.t("Foco: ") + I18n.t("Pomodoro"), keys: "focus foco pomodoro tomate estudar", glyph: "󱎫", run: () => Focus.set("pomodoro") },
        { title: I18n.t("Voltar a um ponto de restauração"), keys: "restaurar restore ponto restauração timeshift voltar sistema quebrou", glyph: "󰁯", run: () => Quickshell.execDetached(["kitty", "--title", "Orbe · " + I18n.t("Pontos de restauração"), Paths.lib + "/orbe-restore"]) },
        { title: I18n.t("Adicionar impressora"), keys: "adicionar impressora instalar printer add", glyph: "󰐪", run: () => Quickshell.execDetached(["qs", "ipc", "call", "settings", "openPageAction", "printers", "add"]) },
        { title: I18n.t("Resumo do dia"), keys: "resumo dia hoje today agenda bom dia summary", glyph: "󰃭", run: () => Quickshell.execDetached(["qs", "ipc", "call", "today", "open"]) },
        { title: I18n.t("Foco: ") + I18n.t("Aula"), keys: "focus foco aula class", glyph: "󰑴", run: () => Focus.set("class") },
        { title: Focus.autoClass ? I18n.t("Desligar o modo Aula automático nas chamadas") : I18n.t("Ligar o modo Aula automático nas chamadas"), keys: "focus foco aula automatico automático chamada meet class auto", glyph: "󰑴", run: () => Focus.setAutoClass(!Focus.autoClass) },
        { title: I18n.t("Foco: ") + I18n.t("Dormir"), keys: "focus foco dormir sleep", glyph: "󰒲", run: () => Focus.set("sleep") },
        { title: I18n.t("Foco desligado"), keys: "focus foco desligar off", glyph: "󰂚", run: () => Focus.set("off") },
        { title: I18n.t("Luz noturna"), keys: "night light luz noturna", glyph: "󰖔", run: () => Night.cycle() },
        { title: I18n.t("Atualizar o sistema"), keys: "update atualizar sistema upgrade", glyph: "󰚰", run: () => Updates.run() }
    ]
    readonly property var settingsPages: [
        { id: "connections", title: I18n.t("Conexões"), keys: "wifi bluetooth internet rede impressora network", glyph: "󰌘" },
        { id: "look", title: I18n.t("Aparência"), keys: "appearance tema bordas sombra blur animacoes", glyph: "󰏘" },
        { id: "fonts", title: I18n.t("Fontes"), keys: "fonts fonte letra", glyph: "󰛖" },
        { id: "input", title: I18n.t("Teclado, mouse e touchpad"), keys: "keyboard mouse touchpad cursor layout", glyph: "󰌌" },
        { id: "monitors", title: I18n.t("Monitores"), keys: "displays monitor tela resolucao escala", glyph: "󰍹" },
        { id: "apps", title: "Apps", keys: "desinstalar uninstall aplicativos programas", glyph: "󰀻" },
        { id: "storage", title: I18n.t("Armazenamento"), keys: "storage disco espaço limpar", glyph: "󰋊" },
        { id: "language", title: I18n.t("Idioma e região"), keys: "language idioma regiao locale", glyph: "󰗊" },
        { id: "time", title: I18n.t("Data e hora"), keys: "date time data hora fuso", glyph: "󰥔" },
        { id: "binds", title: I18n.t("Atalhos de teclado"), keys: "shortcuts keybinds atalhos teclas", glyph: "󰌓" },
        { id: "printers", title: I18n.t("Impressoras"), keys: "impressora impressoras printer imprimir scanner tinta", glyph: "󰐪" },
        { id: "lockscreen", title: I18n.t("Tela de bloqueio"), keys: "lock tela bloqueio login relogio relógio fonte widgets", glyph: "󰌾" },
        { id: "screentime", title: I18n.t("Tempo de uso"), keys: "screen time tempo uso apps horas", glyph: "󱎫" },
        { id: "about", title: I18n.t("Sobre"), keys: "about sobre sistema orbe versao", glyph: "󰋼" }
    ]

    // ---------- Arquivos (fd, com um pequeno atraso enquanto digita) ----------
    property var files: []
    property var inside: []                 // achados dentro dos arquivos (orbe-find)
    onQueryChanged: {
        current = 0
        if (/^\s*emojis?\s/i.test(query)) loadEmojis()
        if (/^\s*(fechar|kill|encerrar|matar)\b/i.test(query) && !procs.length && !psProc.running) psProc.running = true
        files = []
        inside = []
        if (query.trim().length >= 2) fileDelay.restart()
        if (query.trim().length >= 3 && !/^[:=]/.test(query.trim())) insideDelay.restart()
    }
    Timer { id: insideDelay; interval: 450; onTriggered: { insider.running = false; insider.running = true } }
    Process {
        id: insider
        command: [Paths.lib + "/orbe-find", "search", root.query.trim()]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const known = new Set(root.files.map(f => f.path))
                    root.inside = JSON.parse(text).filter(r => !known.has(r.path)).slice(0, 5).map(r => ({
                        kind: "file", dir: false, path: r.path, title: r.title,
                        sub: ScreenShare.active ? r.sub : r.snippet, glyph: "󰈙"
                    }))
                } catch (e) {}
            }
        }
    }
    Timer { id: fileDelay; interval: 220; onTriggered: { finder.running = false; finder.running = true } }
    Process {
        id: finder
        command: ["fd", "--max-results", "6", "--ignore-case", "--max-depth", "6", "--", root.query.trim(), root.home]
        stdout: StdioCollector {
            onStreamFinished: {
                root.files = text.split("\n").filter(l => l).map(p => {
                    const dir = p.endsWith("/")
                    const clean = p.replace(/\/$/, "")
                    return {
                        kind: "file", dir: dir, path: clean,
                        title: clean.split("/").pop(),
                        sub: clean.slice(0, clean.lastIndexOf("/")).replace(root.home, "~"),
                        glyph: dir ? "󰉋" : "󰈔"
                    }
                })
            }
        }
    }

    // ---------- Lista final ----------
    readonly property var items: {
        const q = query.trim().toLowerCase()
        if (q === "") return apps
        // Textos rápidos: ":" + nome
        if (q.startsWith(":")) {
            const k = q.slice(1)
            return Snippets.list.filter(x => x.key.toLowerCase().includes(k))
                .sort((a, b) => a.key.toLowerCase().startsWith(k) === b.key.toLowerCase().startsWith(k) ? a.key.localeCompare(b.key)
                                : a.key.toLowerCase().startsWith(k) ? -1 : 1)
                .map(x => ({ kind: "snippet", title: ":" + x.key, sub: Snippets.expand(x.text).replace(/\n/g, " ↵ "), glyph: "󰅌", snip: x }))
                .concat([{ kind: "setting", title: I18n.t("Editar textos rápidos"), sub: I18n.t("Configurações"), glyph: "󰏫", page: "snippets" }])
        }
        // Lembrete: "lembrar em 20 min de …" vira um item; "lembretes" lista os marcados
        const rem = Reminders.parse(query)
        if (rem) return [{ kind: "reminder", title: rem.text, sub: I18n.t("Lembrar") + " " + Reminders.when(rem.at) + " · Enter", glyph: "󰀠", rem: rem }]
        if (/^(lembr|remind)/.test(q))
            return Reminders.list.map(r => ({ kind: "reminderOld", title: r.text, sub: Reminders.when(r.at) + " · " + I18n.t("Enter cancela"), glyph: "󰀠", rid: r.id }))
                .concat([{ kind: "hint", title: I18n.t("Ex.: lembrar em 20 min de ligar para o Leo"), sub: I18n.t("ou: lembrar às 15h buscar o material"), glyph: "󰋗" }])
        // Ajuda: "?" lista os recursos; "?dinheiro" procura na ajuda
        if (q.startsWith("?")) return X.help(q)
        // Janelas abertas: "w " lista todas, "w chrome" filtra
        if (q === "w" || q.startsWith("w ")) {
            const k = q.slice(1).trim()
            return windows.filter(w => !k || score(w.cls + " " + w.title, "", k) >= 0)
                .map(w => ({ kind: "window", title: w.title, sub: w.cls + "  ·  " + I18n.t("área") + " " + w.ws, glyph: "󰖯", address: w.address }))
        }
        // Fechar programa
        const km = q.match(/^(fechar|kill|encerrar|matar)(\s+-9)?\s*(.*)$/)
        if (km) {
            const k = km[3].trim()
            return procs.filter(p => !k || p.name.toLowerCase().includes(k))
                .slice(0, 8)
                .map(p => ({ kind: "kill", title: I18n.t("Fechar") + " " + p.name, glyph: "󰅙", name: p.name, force: !!km[2],
                             sub: p.pids.length + " " + (p.pids.length === 1 ? I18n.t("processo") : I18n.t("processos")) + "  ·  " + (p.kb > 1048576 ? (p.kb / 1048576).toFixed(1) + " GB" : Math.round(p.kb / 1024) + " MB") + (km[2] ? "  ·  " + I18n.t("forçado") : "") }))
        }
        // Emojis: "emoji fogo"
        if (/^emojis?\s+\S/.test(q)) return X.emoji(q, emojis ?? [])
        const out = []
        // Atalhos da web: "yt …", "wiki …"
        for (const w of X.web(query)) out.push(w)
        // Fusos e datas
        for (const t of X.time(query, tz, Date.now(), ShellState.clock24)) out.push(t)
        for (const d of X.dates(query, Date.now(), I18n.locale)) out.push(d)
        if (exchange) out.push({ kind: "calc", title: "= " + exchange.text, sub: exchange.sub, glyph: "󰁰", value: exchange.value })
        else if (calc) out.push({ kind: "calc", title: "= " + calc.text, sub: calc.sub ?? I18n.t("Enter copia o resultado"), glyph: "󰃬", value: calc.value })
        // Janela aberta com esse nome: trocar para ela vem antes de abrir outra
        const wins = windows.map(w => ({ w: w, s: Math.max(score(w.cls, "", q), score(w.title, "", q)) })).filter(x => x.s >= 80).slice(0, 2)
        for (const x of wins) out.push({ kind: "window", title: x.w.title, sub: I18n.t("Janela aberta") + "  ·  " + x.w.cls, glyph: "󰖯", address: x.w.address })
        // Ações dos apps ("chrome nova janela anônima"): o app pela 1ª palavra, a ação pelo resto
        const words = q.split(/\s+/)
        if (words.length > 1) {
            const rest = words.slice(1).join(" ")
            for (const e of DesktopEntries.applications.values) {
                if (e.noDisplay || hiddenIds[e.id] || !(e.actions?.length) || score(e.name, "", words[0]) < 80) continue
                for (const ac of e.actions.filter(x => X.actionMatch(x.name, rest)).slice(0, 3))
                    out.push({ kind: "appAction", title: e.name + ": " + ac.name, sub: "", icon: e.icon, entry: e, act: ac })
            }
        }
        for (const a of apps.slice(0, 6)) out.push(a)
        const acts = actions.map(a => ({ a: a, s: score(a.title, a.keys, q) })).filter(x => x.s >= 40)
        acts.sort((x, y) => y.s - x.s)
        for (const x of acts.slice(0, 4)) out.push(Object.assign({ kind: "action", sub: "" }, x.a))
        const pages = settingsPages.map(p => ({ p: p, s: score(p.title, p.keys, q) })).filter(x => x.s >= 40)
        pages.sort((x, y) => y.s - x.s)
        for (const x of pages.slice(0, 3)) out.push({ kind: "setting", title: x.p.title, sub: I18n.t("Configurações"), glyph: x.p.glyph, page: x.p.id })
        for (const f of files) out.push(f)
        for (const f of inside) out.push(f)
        if (looksLikeUrl(q)) out.push({ kind: "webapp", title: I18n.t("Criar web app: ") + query.trim(), sub: "", glyph: "󰖟" })
        out.push({ kind: "web", title: I18n.t("Pesquisar na web: ") + query.trim(), sub: "", glyph: "󰖟" })
        if (look === "launchpad") return apps.concat(out.filter(i => i.kind !== "app"))
        return out
    }
    onItemsChanged: current = Math.min(current, Math.max(0, items.length - 1))
    onCalcChanged: current = 0
    onExchangeChanged: current = 0

    function tag(it) {
        return ({ reminder: I18n.t("Lembrete"), reminderOld: I18n.t("Lembrete"), snippet: I18n.t("Texto"), calc: I18n.t("Conta"), action: I18n.t("Ação"), setting: I18n.t("Ajuste"),
                  file: it.dir ? I18n.t("Pasta") : I18n.t("Arquivo"), web: "Web", webapp: "Web app", window: I18n.t("Janela"), time: I18n.t("Hora"), date: I18n.t("Data"),
                  emoji: "Emoji", kill: I18n.t("Programa"), help: I18n.t("Ajuda"), appAction: "App" })[it.kind] ?? ""
    }
    // O que o Enter faz (rodapé)
    function verb(it) {
        if (!it) return ""
        return ({ app: I18n.t("abrir"), appAction: I18n.t("abrir"), window: I18n.t("trocar para a janela"), calc: I18n.t("copiar o resultado"), time: I18n.t("copiar a hora"),
                  date: I18n.t("copiar"), emoji: I18n.t("digitar no app"), kill: I18n.t("fechar o programa"), help: I18n.t("experimentar"), web: I18n.t("abrir no navegador"),
                  webapp: I18n.t("criar o web app"), file: I18n.t("abrir"), setting: I18n.t("abrir nas Configurações"), action: I18n.t("executar"), snippet: I18n.t("digitar o texto"),
                  reminder: I18n.t("criar o lembrete"), reminderOld: I18n.t("cancelar o lembrete") })[it.kind] ?? ""
    }

    // Posição do mouse relativa ao lançador: só seleciona pelo mouse quando
    // ele se move de verdade (a ilha crescendo passa as linhas por baixo de
    // um cursor parado, e isso não deve mudar a seleção)
    property point lastMouse: Qt.point(-1, -1)

    function enter() { if (pad && gridMode) padGrid.openSel(); else activate(items[current]) }
    readonly property bool padFolderOpen: padGrid.folderOpen
    function closePadFolder() { padGrid.closeFolder() }

    function activate(it) {
        if (!it) return
        switch (it.kind) {
        case "app": {
            const e = it.entry
            const u = Object.assign({}, usage); u[e.id] = (u[e.id] || 0) + 1; usage = u
            usageFile.setText(JSON.stringify(u))
            if (e.runInTerminal) ShellState.launch(["kitty", "-e"].concat(e.command))
            else ShellState.launch(e.command, e.workingDirectory)
            break
        }
        case "calc":
        case "time":
        case "date":
            Quickshell.execDetached(["wl-copy", "--", it.value])
            break
        case "help":
            search.text = it.fill
            search.cursorPosition = search.text.length
            return
        case "window":
            Hyprland.dispatch(`hl.dsp.focus({ window = "address:${it.address}" })`)
            break
        case "kill":
            Quickshell.execDetached(["pkill", it.force ? "-KILL" : "-TERM", "-u", Quickshell.env("USER"), "-x", it.name])
            break
        case "emoji":
            Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | wl-copy; sleep 0.35; wtype -- "$1"', "sh", it.value])
            break
        case "appAction":
            ShellState.launch(it.act.command)
            break
        case "snippet":
            Snippets.type(it.snip)
            break
        case "reminder":
            Reminders.add(it.rem.text, it.rem.at)
            break
        case "reminderOld":
            Reminders.remove(it.rid)
            return
        case "hint":
            return
        case "action":
            if (it.panel) { root.panelRequested(it.panel); return }
            it.run()
            break
        case "setting":
            Quickshell.execDetached(["qs", "ipc", "call", "settings", "openPage", it.page])
            break
        case "file":
            if (it.dir) Quickshell.execDetached(["qs", "ipc", "call", "files", "open", it.path])
            else ShellState.launch(["xdg-open", it.path])
            break
        case "webapp":
            root.webAppRequested(query.trim())
            return
        case "web":
            ShellState.launch(["xdg-open", it.url ?? "https://www.google.com/search?q=" + encodeURIComponent(query.trim())])
            break
        }
        acted = true
        closeRequested()
    }

    // ---------- Layout ----------
    ColumnLayout {
        id: col
        width: parent.width
        spacing: 10

        // Título do modo grande: saudação e quantos apps
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 6; Layout.rightMargin: 6
            visible: root.grand && !root.spot && !root.pad
            Text {
                Layout.fillWidth: true
                text: I18n.t("Apps")
                color: ShellState.fg
                font.family: root.font; font.pixelSize: 22; font.weight: Font.DemiBold
            }
            Text {
                text: root.gridMode ? root.apps.length + " " + I18n.t("apps") : root.items.length + " " + I18n.t("resultados")
                color: ShellState.textFaint
                font.family: root.font; font.pixelSize: 12
            }
        }

        // Campo de busca: sem caixa, só um fio fino embaixo que acende
        Item {
            id: searchBox
            Layout.fillWidth: !root.pad
            Layout.preferredWidth: root.pad ? (root.gridMode ? 260 : 460) : -1
            Behavior on Layout.preferredWidth { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Layout.alignment: Qt.AlignHCenter
            implicitHeight: root.pad ? (root.gridMode ? 36 : 52) : root.spot ? 52 : root.grand ? 50 : 42

            // Spotlight/Launchpad: pílula de vidro com um orbe aceso
            Rectangle {
                anchors.fill: parent
                visible: root.spot || root.pad
                radius: height / 2
                color: root.pad ? "transparent" : Qt.alpha(ShellState.fg, search.activeFocus ? 0.08 : 0.06)
                border.width: root.pad && search.text === "" ? 0 : 1
                border.color: Qt.alpha(search.text !== "" ? root.tint : ShellState.fg, search.text !== "" ? 0.45 : 0.12)
                Behavior on border.color { ColorAnimation { duration: Kit.durBase } }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                visible: !root.spot && !root.pad
                x: 8; width: parent.width - 16; height: 1
                color: Qt.alpha(ShellState.fg, 0.1)
            }
            Rectangle {
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !root.spot && !root.pad
                width: search.activeFocus ? parent.width - 16 : 0; height: 1
                Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.alpha(root.tint, 0) }
                    GradientStop { position: 0.5; color: Qt.alpha(root.tint, 0.8) }
                    GradientStop { position: 1; color: Qt.alpha(root.tint, 0) }
                }
            }

            OrbDot {
                visible: root.spot || root.pad
                x: 20; anchors.verticalCenter: parent.verticalCenter
                width: 14; height: 14
                color: root.tint
            }
            Text {
                id: glass
                x: root.spot || root.pad ? 26 : 12; anchors.verticalCenter: parent.verticalCenter
                opacity: root.spot || root.pad ? 0 : 1
                text: "󰍉"
                color: search.text !== "" ? root.tint : ShellState.textDim
                Behavior on color { ColorAnimation { duration: Kit.durBase } }
                font.family: root.iconFont; font.pixelSize: 17
            }
            TextInput {
                id: search
                anchors.left: glass.right; anchors.leftMargin: 10
                anchors.right: addBtn.left; anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                color: ShellState.fg
                selectionColor: ShellState.s5
                font.family: root.font; font.pixelSize: root.pad && root.gridMode ? 14 : root.spot || root.pad ? 17 : 15
                clip: true
                onTextChanged: root.query = text
                Keys.onPressed: ev => { if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Tab].includes(ev.key)) root.kbNav = true; ev.accepted = false }

                Keys.onDownPressed: {
                    if (root.pad && root.gridMode) { padGrid.moveSel(0, 1); return }
                    if (root.padSearch && root.inGrid && root.current + root.cols >= root.appCount)
                        root.current = root.appCount < root.items.length ? root.appCount : root.current
                    else root.current = Math.min(root.items.length - 1, root.current + (root.inGrid ? root.cols : 1))
                }
                Keys.onUpPressed: {
                    if (root.pad && root.gridMode) { padGrid.moveSel(0, -1); return }
                    if (root.padSearch && !root.inGrid && root.current === root.appCount && root.appCount > 0) root.current = root.appCount - 1
                    else root.current = Math.max(0, root.current - (root.inGrid ? root.cols : 1))
                }
                Keys.onRightPressed: ev => { if (root.pad && root.gridMode) padGrid.moveSel(1, 0); else if (root.inGrid) root.current = Math.min((root.padSearch ? root.appCount : root.items.length) - 1, root.current + 1); else ev.accepted = false }
                Keys.onLeftPressed: ev => { if (root.pad && root.gridMode) padGrid.moveSel(-1, 0); else if (root.inGrid) root.current = Math.max(0, root.current - 1); else ev.accepted = false }
                Keys.onTabPressed: root.current = (root.current + 1) % Math.max(1, root.items.length)
                Keys.onReturnPressed: root.enter()
                Keys.onEnterPressed: root.enter()
                Keys.onEscapePressed: { if (padGrid.folderOpen) padGrid.closeFolder(); else root.closeRequested() }

                Text {
                    visible: search.text === ""
                    text: root.pad && root.gridMode ? I18n.t("Buscar") : I18n.t("Buscar apps, arquivos, contas… (? ajuda)")
                    color: ShellState.textFaint
                    font: search.font
                }
            }

            // Criar web app
            Rectangle {
                id: addBtn
                visible: !(root.pad && root.gridMode)
                anchors.right: parent.right; anchors.rightMargin: root.spot || root.pad ? 12 : 6
                anchors.verticalCenter: parent.verticalCenter
                width: 30; height: 30; radius: 15
                color: addArea.containsMouse ? Qt.alpha(ShellState.fg, 0.08) : "transparent"
                Behavior on color { ColorAnimation { duration: Kit.durFast } }
                Text {
                    anchors.centerIn: parent
                    text: "󰐕"
                    color: addArea.containsMouse ? ShellState.fg : ShellState.textFaint
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                }
                MouseArea {
                    id: addArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.webAppRequested(root.query.trim())
                }
            }
        }

        // ---- Grade de apps (sem busca): os mais usados primeiro ----
        Text {
            Layout.leftMargin: 10
            visible: root.gridMode && !root.grand && !root.pad && root.items.length > 0
            text: I18n.t("Mais usados")
            color: ShellState.textFaint
            font.family: root.font; font.pixelSize: 12; font.letterSpacing: 0.4
        }
        GridView {
            id: grid
            // Launchpad buscando: poucos achados ficam centralizados
            Layout.fillWidth: !root.padSearch
            Layout.preferredWidth: root.padSearch ? Math.min(root.gridItems.length, root.cols) * cellWidth : -1
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredHeight: Math.min(root.gridRows - (root.padSearch && root.items.length > root.appCount ? 1 : 0), Math.ceil(root.gridItems.length / root.cols)) * cellHeight
            Layout.topMargin: root.pad ? 26 : 0
            visible: (root.gridMode || root.padSearch) && root.gridItems.length > 0 && !(root.pad && root.gridMode)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            cellWidth: root.pad ? Math.floor(root.padWidth / root.cols) : Math.floor(width / root.cols)
            cellHeight: root.pad ? 150 : root.grand ? 104 : 80
            // Launchpad: rola de "página" em "página" (linhas inteiras)
            snapMode: root.pad ? GridView.SnapToRow : GridView.NoSnap
            model: root.gridMode || root.padSearch ? root.gridItems : []
            currentIndex: root.current < root.gridItems.length ? root.current : -1
            highlightMoveDuration: 140
            highlightFollowsCurrentItem: true
            highlight: Rectangle {
                radius: root.pad ? 26 : ShellState.rMd
                color: root.pad ? Qt.alpha("#ffffff", 0.13) : Qt.alpha(ShellState.fg, 0.06)
                border.width: 1
                border.color: root.pad ? Qt.alpha("#ffffff", 0.3) : Qt.alpha(ShellState.fg, 0.08)
                // pontinho aceso embaixo do escolhido
                OrbDot {
                    width: 6; height: 6
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 5
                    color: root.tint
                }
            }
            delegate: Item {
                id: cell
                required property var modelData
                required property int index
                width: grid.cellWidth
                height: grid.cellHeight
                // Entra com um pequeno atraso por posição (efeito cascata)
                opacity: 0
                Component.onCompleted: appear.start()
                SequentialAnimation {
                    id: appear
                    PauseAnimation { duration: Math.min(cell.index, 18) * 8 }
                    NumberAnimation { target: cell; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
                }
                Image {
                    id: gicon
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: root.pad ? 18 : root.grand ? 14 : 10
                    width: root.pad ? 78 : root.grand ? 48 : 38; height: width
                    source: ShellState.icon(cell.modelData.icon, "application-x-executable")
                    sourceSize: Qt.size(root.pad ? 156 : 96, root.pad ? 156 : 96)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    scale: gArea.containsMouse ? 1.12 : 1
                    Behavior on scale { SpringAnimation { spring: 5; damping: ShellState.reduceMotion ? 1 : 0.3; epsilon: 0.01 } }
                }
                Text {
                    anchors.top: gicon.bottom; anchors.topMargin: 8
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - 12
                    horizontalAlignment: Text.AlignHCenter
                    text: cell.modelData.title
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: cell.index === root.current || root.pad ? ShellState.fg : ShellState.fgSoft
                    style: root.pad ? Text.Raised : Text.Normal
                    styleColor: Qt.alpha("#000000", 0.35)
                    font.family: root.font; font.pixelSize: root.pad ? 13 : root.grand ? 12 : 11
                }
                MouseArea {
                    id: gArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.current = cell.index
                    onClicked: root.activate(cell.modelData)
                }
            }
        }

        // ---- Launchpad (macOS): páginas, arrastar para reorganizar, pastas (LaunchpadGrid.qml) ----
        LaunchpadGrid {
            id: padGrid
            visible: root.pad && root.gridMode && root.gridItems.length > 0
            Layout.preferredWidth: implicitWidth
            Layout.preferredHeight: implicitHeight
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 28
            apps: root.pad ? root.apps : []
            cols: root.padCols; rows: root.padRows
            cellW: root.padCellW; cellH: root.padCellH
            kbNav: root.kbNav
            font: root.font
            onLaunch: app => root.activate(app)
            onCloseRequested: root.closeRequested()
            onKbNavOff: root.kbNav = false
            onRefocus: search.forceActiveFocus()
        }

        RowLayout {
        Layout.fillWidth: !root.pad
        Layout.preferredWidth: root.pad ? 640 : -1
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: root.pad ? 10 : 0
        spacing: 12
        visible: root.items.length > root.listOffset && !root.gridMode
        ListView {
            id: list
            Layout.fillWidth: !root.spot
            Layout.preferredWidth: root.spot ? 440 : -1
            Layout.alignment: Qt.AlignTop
            Layout.preferredHeight: Math.min(root.items.length - root.listOffset, root.pad ? 4 : root.maxRows) * root.rowH
            Behavior on Layout.preferredHeight { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            visible: root.items.length > 0 && !root.gridMode
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.padSearch ? root.items.slice(root.listOffset) : root.items
            currentIndex: root.current - root.listOffset
            highlightMoveDuration: 120
            highlightFollowsCurrentItem: true
            // Seleção: vidro suave e um pequeno orbe aceso à esquerda
            highlight: Rectangle {
                visible: root.current >= root.listOffset
                radius: ShellState.rSm
                color: Qt.alpha(ShellState.fg, 0.06)
                border.width: 1
                border.color: Qt.alpha(ShellState.fg, 0.07)
                OrbDot {
                    x: -3; anchors.verticalCenter: parent.verticalCenter
                    width: 7; height: 7
                    color: root.tint
                }
            }

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool sel: index + root.listOffset === root.current
                width: list.width
                height: root.rowH

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: m => {
                        const p = mapToItem(root, m.x, m.y)
                        if (p.x !== root.lastMouse.x || p.y !== root.lastMouse.y) {
                            if (root.lastMouse.x >= 0) root.current = row.index + root.listOffset
                            root.lastMouse = p
                        }
                    }
                    onClicked: root.activate(row.modelData)
                }
                // Ícone do app, ou símbolo num círculo para os outros tipos
                Item {
                    id: icon
                    x: 12; anchors.verticalCenter: parent.verticalCenter
                    width: 28; height: 28
                    Image {
                        anchors.fill: parent
                        visible: row.modelData.kind === "app" || row.modelData.kind === "appAction"
                        source: visible ? ShellState.icon(row.modelData.icon, "application-x-executable") : ""
                        sourceSize: Qt.size(56, 56)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: row.modelData.kind !== "app" && row.modelData.kind !== "appAction"
                        radius: ShellState.rMd
                        color: ["calc", "time", "date"].includes(row.modelData.kind) ? root.tint : Qt.alpha(ShellState.fg, 0.07)
                        Text {
                            anchors.centerIn: parent
                            text: row.modelData.glyph ?? ""
                            color: ["calc", "time", "date"].includes(row.modelData.kind) ? ShellState.onAccent : ShellState.textDim
                            font.family: root.iconFont; font.pixelSize: 15
                        }
                    }
                }
                Column {
                    anchors.left: icon.right; anchors.leftMargin: 12
                    anchors.right: tagText.left; anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: row.modelData.title
                        color: ShellState.fg
                        font.family: root.font
                        readonly property bool big: ["calc", "time", "date"].includes(row.modelData.kind)
                        font.pixelSize: big ? 16 : 13
                        font.weight: row.sel || big ? Font.DemiBold : Font.Normal
                    }
                    Text {
                        width: parent.width; elide: Text.ElideMiddle
                        visible: text !== "" && (row.sel || ["file", "time", "date", "help", "kill"].includes(row.modelData.kind))
                        text: row.modelData.sub ?? ""
                        color: ShellState.textDim
                        font.family: root.font; font.pixelSize: 12
                    }
                }
                // Tipo numa etiqueta discreta; na linha escolhida, a tecla ↵
                Rectangle {
                    id: tagText
                    anchors.right: parent.right; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property string label: row.sel ? "↵" : root.tag(row.modelData)
                    visible: label !== ""
                    width: tagLabel.implicitWidth + 14; height: 20; radius: 10
                    color: row.sel ? Qt.alpha(root.tint, 0.16) : Qt.alpha(ShellState.fg, 0.05)
                    border.width: row.sel ? 1 : 0
                    border.color: Qt.alpha(root.tint, 0.4)
                    Text {
                        id: tagLabel
                        anchors.centerIn: parent
                        text: tagText.label
                        color: row.sel ? root.tint : ShellState.textFaint
                        font.family: root.font; font.pixelSize: row.sel ? 12 : 10
                    }
                }
            }
        }
        // Spotlight: prévia do escolhido, com o que dá para fazer
        Rectangle {
            id: preview
            visible: root.spot
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: pcol.implicitHeight + 40
            radius: ShellState.rLg ?? 18
            color: Qt.alpha(ShellState.fg, 0.035)
            border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.06)
            readonly property var it: root.sel
            readonly property bool isApp: !!it && (it.kind === "app" || it.kind === "appAction")
            readonly property bool isValue: !!it && ["calc", "time", "date"].includes(it.kind)
            ColumnLayout {
                id: pcol
                anchors.fill: parent
                anchors.margins: 20
                spacing: 12
                Item {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 6
                    implicitWidth: 76; implicitHeight: 76
                    Image {
                        anchors.fill: parent
                        visible: preview.isApp
                        source: visible ? ShellState.icon(preview.it.icon, "application-x-executable") : ""
                        sourceSize: Qt.size(152, 152)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: !preview.isApp
                        radius: 22
                        color: preview.isValue ? root.tint : Qt.alpha(ShellState.fg, 0.08)
                        Text {
                            anchors.centerIn: parent
                            text: preview.it?.glyph ?? ""
                            color: preview.isValue ? ShellState.onAccent : ShellState.fg
                            font.family: root.iconFont; font.pixelSize: 32
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                    text: preview.it?.title ?? ""
                    color: ShellState.fg
                    font.family: root.font; font.weight: Font.DemiBold
                    font.pixelSize: preview.isValue ? 24 : 17
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    visible: text !== ""
                    wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight
                    text: preview.it ? (preview.it.kind === "file" ? preview.it.path.replace(root.home, "~") : (preview.it.sub ?? "")) : ""
                    color: ShellState.textDim
                    font.family: root.font; font.pixelSize: 12
                }
                Item { Layout.fillHeight: true }
                // Ações: o que o Enter faz e como andar pela lista
                Repeater {
                    model: preview.it ? [
                        [root.verb(preview.it) || I18n.t("abrir"), "↵"],
                        [I18n.t("Próximo resultado"), "Tab"],
                        [root.tag(preview.it) || I18n.t("App"), ""]
                    ].filter(a => a[0] !== "") : []
                    Rectangle {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: 34; radius: 10
                        color: index === 0 ? Qt.alpha(root.tint, 0.16) : Qt.alpha(ShellState.fg, 0.05)
                        border.width: index === 0 ? 1 : 0
                        border.color: Qt.alpha(root.tint, 0.4)
                        Text {
                            x: 12; anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 70; elide: Text.ElideRight
                            text: modelData[0].charAt(0).toUpperCase() + modelData[0].slice(1)
                            color: index === 0 ? ShellState.fg : ShellState.textDim
                            font.family: root.font; font.pixelSize: 12
                            font.weight: index === 0 ? Font.DemiBold : Font.Normal
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData[1]
                            color: index === 0 ? root.tint : ShellState.textFaint
                            font.family: root.font; font.pixelSize: 12
                        }
                    }
                }
            }
        }
        }
        // Rodapé: o que o Enter faz com a linha escolhida; dica do "?"
        component KeyHint: Row {
            property string key
            property string label
            spacing: 6
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(18, kt.implicitWidth + 10); height: 18; radius: ShellState.rXs
                color: Qt.alpha(ShellState.fg, 0.06)
                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.1)
                Text { id: kt; anchors.centerIn: parent; text: parent.parent.key; color: ShellState.textDim; font.family: root.font; font.pixelSize: 12 }
            }
            Text { anchors.verticalCenter: parent.verticalCenter; text: parent.label; color: ShellState.textFaint; font.family: root.font; font.pixelSize: 12 }
        }
        Item {
            Layout.fillWidth: true
            Layout.leftMargin: 10; Layout.rightMargin: 10
            implicitHeight: 22
            visible: root.items.length > 0 && !root.pad
            KeyHint {
                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                key: "↵"
                label: root.verb(root.items[root.current]) || I18n.t("abrir")
                width: Math.min(implicitWidth, parent.width - hintsRight.width - 12)
                clip: true
            }
            Row {
                id: hintsRight
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                spacing: 14
                KeyHint { key: root.inGrid ? "←↑↓→" : "↑↓"; label: I18n.t("escolher") }
                KeyHint { key: "?"; label: I18n.t("ajuda") }
            }
        }
    }
}
