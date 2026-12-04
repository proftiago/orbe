// Estado compartilhado entre barra, notificações e OSD, e a cor de destaque
// do sistema (estilo Android/Material You): monocromático, uma cor básica ou
// uma cor extraída do wallpaper. A escolha fica salva em
// ~/.local/state/quickshell/.../theme.json.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool dnd: false          // Não perturbe: notificações vão direto para a central
    property bool caffeine: false     // Impede a tela de bloquear/apagar
    property bool quickSettingsOpen: false
    property bool locked: false       // tela de bloqueio ativa (lock/Lock.qml)

    // ---------- Preferências ----------
    property bool clock24: true        // relógio de 24 h (ilha e calendário)
    property string uiFont: "Rubik"    // fonte de toda a interface (Configurações › Fontes)
    property bool sounds: false        // sons sutis do sistema (botão "Sons do sistema" no menu rápido)
    property var soundsOff: ({})       // eventos com o som desligado, um a um (Configurações › Som): { message: true… }
    property bool contrast: false      // mais contraste: textos secundários mais claros (Aparência)
    property bool dock: false          // barra de apps embaixo (dock/Dock.qml), ligada na Aparência
    property string barLayout: "island" // "island" (ilha + bolinhas), "pill" (tudo numa pill só) ou "tab" (lingueta presa à borda), na Aparência
    property string launcherStyle: "classic" // Super+Espaço: "classic" | "spotlight" | "launchpad" | "vicinae" (Aparência › Launcher)
    property bool widgets: true        // widgets na área de trabalho (today/Widgets.qml)
    property bool autoLight: false     // tema claro de dia e escuro à noite (o "par" do tema em themes.json)
    property string dayTheme: ""       // último tema claro/escuro escolhido, para o automático voltar a ele
    property string nightTheme: ""
    property real glassAlpha: 0.40     // estilo Vidro: 0.32 (transparente) a 0.90 (fosco); abaixo de 0.3 o Hyprland não desfoca
    function savePrefs() { prefsFile.setText(JSON.stringify({ clock24: clock24, uiFont: uiFont, sounds: sounds, soundsOff: soundsOff, style: style, contrast: contrast, dock: dock, widgets: widgets, theme: theme, autoLight: autoLight,
                                                              dayTheme: dayTheme, nightTheme: nightTheme, glassAlpha: glassAlpha, barLayout: barLayout, launcherStyle: launcherStyle, reduceMotion: reduceMotion })) }

    // ---------- Tema (services/themes.json) ----------
    // Cores de toda a interface. Níveis: bg (fundo das janelas), s0..s5
    // (superfícies: cartões, botões, hover, bordas), fg..fgFaint (textos) e as
    // cores de status. "noir" é o visual original do Orbe (preto puro).
    property string theme: "noir"
    property var themes: ({})              // { id: { name, bg, s0… } }
    property var themeOrder: []
    FileView {
        id: themesFile
        path: Qt.resolvedUrl("themes.json").toString().replace("file://", "")
        blockLoading: true
        printErrors: false
        onLoaded: { try { const d = JSON.parse(text()); root.themes = d.themes; root.themeOrder = d.order } catch (e) {} }
    }
    readonly property var t: themes[theme] ?? themes.noir ?? ({ bg: "#000000", s0: "#0d0d0d", s1: "#121212", s2: "#1c1c1e", s3: "#262626", s4: "#2c2c2e", s5: "#3a3a3c",
        fg: "#ffffff", fgSoft: "#c7c7c7", fgDim: "#8a8a8a", fgFaint: "#6b6b6b", accent: "#ffffff", accent2: "#8a8a8a", accent3: "#3a3a3c",
        red: "#ff453a", orange: "#ff9f0a", yellow: "#ffd60a", green: "#30d158", blue: "#0a84ff", magenta: "#bf5af2", cyan: "#64d2ff" })
    readonly property color bg: t.bg
    readonly property color s0: t.s0
    readonly property color s1: t.s1
    readonly property color s2: t.s2
    readonly property color s3: t.s3
    readonly property color s4: t.s4
    readonly property color s5: t.s5
    readonly property color fg: t.fg
    readonly property color fgSoft: contrast ? t.fg : t.fgSoft
    readonly property color red: t.red
    readonly property color orange: t.orange
    readonly property color yellow: t.yellow
    readonly property color green: t.green
    readonly property color blue: t.blue
    readonly property color magenta: t.magenta
    readonly property color cyan: t.cyan
    // ---------- Claro de dia, escuro à noite ----------
    readonly property bool light: t.light ?? false
    function setAutoLight(on) { autoLight = on; savePrefs(); autoLightTick() }
    function autoLightTick() {
        if (!autoLight || !themes[theme]) return
        const now = new Date(), sun = Night.sunTimes(now)
        const day = now >= sun.rise && now < sun.set
        if (day === light) return
        // Volta ao tema que a pessoa usava nesse período (Kanagawa → Papel → Kanagawa, não Noir)
        const back = day ? dayTheme : nightTheme
        const next = back && themes[back] && (themes[back].light ?? false) === day ? back : themes[theme].pair
        if (next && themes[next]) setTheme(next)
    }
    // Horários de hoje, para mostrar na Aparência
    function sunText() {
        const s = Night.sunTimes(new Date())
        return I18n.t("Hoje: claro às %1, escuro às %2").arg(Night.hm(s.rise)).arg(Night.hm(s.set))
    }
    Timer { interval: 60000; repeat: true; running: root.autoLight; triggeredOnStart: true; onTriggered: root.autoLightTick() }

    function setTheme(id) {
        if (!(id in themes)) return
        theme = id
        if (themes[id].light ?? false) dayTheme = id
        else nightTheme = id
        savePrefs()
        choose("theme", 0)                 // o destaque volta ao do tema (dá para trocar depois)
        themeSync.restart()
        // Wallpaper do tema na hora (um já fica baixado esperando; hypr/scripts/orbe-theme-wall)
        Quickshell.execDetached(["sh", "-c", '"$1" apply "$2" >"${XDG_RUNTIME_DIR:-/tmp}/orbe-theme-wall.log" 2>&1', "sh", Paths.lib + "/orbe-theme-wall", id])
    }

    // Cinzas dos textos secundários (todas as telas usam estes dois)
    readonly property color textDim: contrast ? Qt.tint(t.fgDim, Qt.alpha(t.fg, 0.55)) : t.fgDim      // legendas, detalhes
    readonly property color textFaint: contrast ? Qt.tint(t.fgFaint, Qt.alpha(t.fg, 0.5)) : t.fgFaint  // dicas, textos de fundo
    function setContrast(on) { contrast = on; savePrefs() }
    function setDock(on) { dock = on; savePrefs() }
    function setBarLayout(l) { barLayout = ["pill", "tab"].includes(l) ? l : "island"; savePrefs() }
    // O Vicinae é um programa à parte: o serviço dele só fica ligado quando escolhido
    function setLauncherStyle(l) {
        launcherStyle = ["classic", "spotlight", "launchpad", "vicinae"].includes(l) ? l : "classic"
        savePrefs()
        Quickshell.execDetached(["systemctl", "--user", launcherStyle === "vicinae" ? "enable" : "disable", "--now", "vicinae.service"])
    }
    function setWidgets(on) { widgets = on; savePrefs() }

    // Tamanho da interface (Aparência): o orbe-shell lê ~/.config/orbe/ui.json e
    // abre o Quickshell com essa escala; trocar reinicia a interface
    property real uiScale: 1.0
    FileView {
        id: uiFile
        path: Quickshell.env("HOME") + "/.config/orbe/ui.json"
        blockLoading: true
        printErrors: false
    }
    // Abre um app sem herdar a escala da interface (só o Orbe cresce, os apps não)
    function launch(cmd, cwd) {
        const ctx = { command: cmd, environment: { QT_SCALE_FACTOR: null } }
        if (cwd) ctx.workingDirectory = cwd
        Quickshell.execDetached(ctx)
    }
    function setUiScale(v) {
        if (Math.abs(v - uiScale) < 0.01) return
        uiScale = v
        uiFile.setText(JSON.stringify({ scale: v }))
        // O orbe-shell reabre a ilha com o tamanho novo
        Quickshell.execDetached(["sh", "-c", "sleep 0.4; exec \"$1/orbe-shell\" --restart", "sh", Paths.lib])
    }

    // ---------- Estilos do Orbe (painel de estilo) ----------
    // Mudam de uma vez a ilha, os menus e as janelas (cantos, espaços, transparência)
    readonly property var styles: ({
        black: { name: I18n.t("Preto puro"), panel: "#000000", radius: 28, rounding: 20, gapsIn: 8,  gapsOut: 16, active: 1.0,  inactive: 0.95 },
        glass: { name: I18n.t("Vidro"),      panel: "#8c0b0b0f", radius: 28, rounding: 20, gapsIn: 8,  gapsOut: 16, active: 0.88, inactive: 0.8 },
        soft:  { name: I18n.t("Suave"),      panel: "#1d1d22", radius: 34, rounding: 28, gapsIn: 12, gapsOut: 24, active: 1.0,  inactive: 0.95 }
    })
    property string style: "black"
    readonly property var styleSpec: styles[style] ?? styles.black
    // fundo da ilha, bolinhas e menus: o fundo do tema (Vidro: translúcido; Suave: uma superfície)
    // Tema claro: o fundo fica mais claro que o do tema para os botões (s2/s3) se destacarem
    readonly property color panel: style === "glass" ? Qt.alpha(t.bg, glassAlpha) : style === "soft" ? t.s2
                                 : light ? Qt.tint(t.bg, "#8cffffff") : t.bg
    readonly property int panelRadius: styleSpec.radius     // cantos dos menus
    // Escala única de cantos do shell (botões, cartões, campos). Tudo usa estes
    // cinco tamanhos; o estilo Suave arredonda um pouco mais. Pílulas e círculos
    // continuam com radius = altura / 2.
    readonly property int rBump: style === "soft" ? 4 : 0
    readonly property int rXs: 6 + rBump / 2
    readonly property int rSm: 10 + rBump
    readonly property int rMd: 14 + rBump
    readonly property int rLg: 18 + rBump
    readonly property int rXl: 24 + rBump
    // Mola única do shell (ilha, barra, dock, notificações, workspaces): tudo se
    // move do mesmo jeito. Abrir: com um balanço; fechar: firme; Pop: toques e hover.
    // Menos movimento (Aparência › Leitura): as molas param sem balançar e
    // mais rápido; o que pisca ou pulsa fica parado.
    property bool reduceMotion: false
    function setReduceMotion(on) { reduceMotion = on; savePrefs() }
    readonly property real springOpen: reduceMotion ? 9 : 4
    readonly property real dampOpen: reduceMotion ? 1 : 0.3
    readonly property real springClose: reduceMotion ? 9 : 6
    readonly property real dampClose: reduceMotion ? 1 : 0.62
    readonly property real springPop: reduceMotion ? 9 : 5
    readonly property real dampPop: reduceMotion ? 1 : 0.25
    // Contorno da ilha e dos menus: no claro separa o menu do fundo (sem ele fica tudo chapado)
    readonly property int panelBorder: light && style !== "glass" ? 1 : 0
    readonly property color panelEdge: Qt.alpha(t.fg, 0.16)
    function setStyle(s) {
        if (!(s in styles)) return
        style = s
        savePrefs()
        const st = styles[s]
        // Desfoque na tomada, para o fundo do Zen. Na bateria, desliga.
        // As outras janelas têm no_blur (rules.lua) e não pagam o efeito.
        const blur = !(Laptop.autoPower && Laptop.onBattery)
        Quickshell.execDetached(["python3", Paths.lib + "/hyprsettings.py", "set-many",
            JSON.stringify({ "decoration:rounding": st.rounding, "general:gaps_in": st.gapsIn, "general:gaps_out": st.gapsOut,
                             "decoration:active_opacity": st.active, "decoration:inactive_opacity": st.inactive,
                             "decoration:blur:enabled": blur })])
    }
    function setGlassAlpha(v) { glassAlpha = Math.max(0.32, Math.min(0.9, v)); glassSave.restart() }
    Timer { id: glassSave; interval: 400; onTriggered: root.savePrefs() }   // arrastar o controle não grava a cada pixel
    function setSounds(on) { sounds = on; savePrefs() }
    function setSoundOff(kind, off) { const o = Object.assign({}, soundsOff); if (off) o[kind] = true; else delete o[kind]; soundsOff = o; savePrefs() }
    function setClock24(on) { clock24 = on; savePrefs() }
    function setUiFont(f) { uiFont = f; savePrefs() }
    FileView {
        id: prefsFile
        path: Quickshell.statePath("prefs.json")
        blockLoading: true
        printErrors: false
    }

    // ---------- Botões do menu rápido (editáveis com o lápis) ----------
    // Lista na ordem em que aparecem: { id, big } (big = 2 colunas com texto)
    readonly property var defaultTiles: [
        { id: "wifi", big: true }, { id: "bluetooth", big: true },
        { id: "dnd", big: true }, { id: "mic", big: true },
        { id: "power", big: true }, { id: "caffeine", big: true },
        { id: "night", big: true }
    ]
    property var qsTiles: defaultTiles
    function saveTiles(list) {
        qsTiles = list
        tilesFile.setText(JSON.stringify(list))
    }
    FileView {
        id: tilesFile
        path: Quickshell.statePath("quicksettings.json")
        blockLoading: true
        printErrors: false
    }

    // ---------- Cor de destaque ----------
    readonly property string wallpaperPath: Quickshell.env("HOME") + "/Pictures/wallpapers/current"

    // Cada opção: { primary, secondary, tertiary } (as três cores da bolinha)
    readonly property var basicPalettes: [
        { name: I18n.t("Monocromático"), primary: "#ffffff", secondary: "#8a8a8a", tertiary: "#3a3a3c" },
        tone(214, 0.90, I18n.t("Azul")),
        tone(142, 0.55, I18n.t("Verde")),
        tone(268, 0.70, I18n.t("Roxo")),
        tone(24,  0.90, I18n.t("Laranja"))
    ]
    property var wallpaperPalettes: []

    // Escolha atual: { mode: "basic" | "wallpaper", index }
    property var choice: ({ mode: "basic", index: 0 })
    readonly property var palette: (choice.mode === "theme" ? { name: t.name, primary: t.accent, secondary: t.accent2, tertiary: t.accent3 }
                                   : choice.mode === "wallpaper" ? wallpaperPalettes[choice.index] : basicPalettes[choice.index])
                                   ?? basicPalettes[0]
    readonly property color accent: palette.primary
    readonly property bool mono: (choice.mode === "basic" && choice.index === 0) || (choice.mode === "theme" && theme === "noir")
    // Texto/ícone sobre a cor de destaque: preto em cores claras, branco nas escuras
    readonly property color onAccent: luminance(accent) > 0.45 ? "#000000" : "#ffffff"

    // Leva a cor de destaque para o resto do sistema: apps GTK/Qt, kitty e a
    // cor das pastas (hypr/scripts/apply-theme; não faz nada se não mudou)
    onAccentChanged: themeSync.restart()
    Timer {
        id: themeSync
        interval: 800
        // Tema + destaque no terminal, GTK/Qt, bordas e ícones (hypr/scripts/orbe-theme)
        onTriggered: {
            // Os apps fora da casca (Correio, Conversas) leem tema, destaque e fonte daqui
            lookFile.setText(JSON.stringify({ theme: root.theme, accent: root.accent.toString().slice(0, 7),
                                              mono: root.mono, uiFont: root.uiFont }))
            themeApply.command = [Paths.lib + "/orbe-theme",
                                  root.theme, root.accent.toString().slice(0, 7)]
            themeApply.running = true
        }
    }
    // Sobe quando o orbe-theme termina: as pastas (MacTahoe-accent) foram recoloridas
    property int iconRev: 0
    FileView { id: lookFile; path: Quickshell.env("HOME") + "/.cache/orbe/look.json"; printErrors: false }
    onUiFontChanged: themeSync.restart()
    Process { id: themeApply; onExited: { folderList.reload(); root.iconRev++ } }
    readonly property string folderDir: Quickshell.env("HOME") + "/.local/share/icons/MacTahoe-accent/places/scalable/"
    property var folderNames: ({})
    FileView {
        id: folderList
        path: Quickshell.env("HOME") + "/.local/share/icons/MacTahoe-accent/folders.json"
        onLoaded: { try { const m = {}; for (const n of JSON.parse(text())) m[n] = true; root.folderNames = m } catch (e) {} }
    }
    // Apps que o pacote de ícones não tem: versões no mesmo formato do pacote
    // (hypr/scripts/orbe-uniform-icons gera; roda ao abrir o shell e ao trocar de tema)
    property var uniformIcons: ({})
    FileView {
        id: uniformFile
        path: Quickshell.env("HOME") + "/.cache/orbe/uniform-icons/current.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.uniformIcons = JSON.parse(text()).map ?? {}; root.iconRev++ } catch (e) {} }
    }
    Process { id: uniformJob; command: ["python3", "-I", Paths.lib + "/orbe-uniform-icons"]; running: true }
    function refreshUniformIcons() { uniformJob.running = false; uniformJob.running = true }
    // App novo instalado (ou removido): o Quickshell atualiza a lista de .desktop; gera os ícones de novo
    // depois de uns segundos (o pacman copia o ícone junto, e várias instalações seguidas viram uma só)
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { uniformDebounce.restart() }
    }
    Timer { id: uniformDebounce; interval: 4000; onTriggered: root.refreshUniformIcons() }

    // Ícone do tema; pastas vêm do SVG recolorido (muda na hora com o tema)
    function icon(name, fallback) {
        if (name && folderNames[name]) return "file://" + folderDir + name + ".svg?" + iconRev
        if (name && uniformIcons[name]) return "file://" + uniformIcons[name] + "?" + iconRev
        if (name && name.startsWith("/")) return "file://" + name
        return Quickshell.iconPath(name, fallback)
    }

    function choose(mode, index) {
        choice = { mode: mode, index: index }
        themeFile.setText(JSON.stringify(choice))
    }

    FileView {
        id: themeFile
        path: Quickshell.statePath("theme.json")
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        try { const c = JSON.parse(themeFile.text() || "{}"); if (c.mode) choice = c } catch (e) {}
        try { const t = JSON.parse(tilesFile.text() || "null"); if (Array.isArray(t)) qsTiles = t } catch (e) {}
        try {
            const pr = JSON.parse(prefsFile.text() || "{}")
            if (pr.clock24 !== undefined) clock24 = pr.clock24
            if (pr.uiFont) uiFont = pr.uiFont
            if (pr.sounds !== undefined) sounds = pr.sounds
            if (pr.style && pr.style in styles) style = pr.style
            if (pr.contrast !== undefined) contrast = pr.contrast
            if (pr.reduceMotion !== undefined) reduceMotion = pr.reduceMotion
            if (pr.dock !== undefined) dock = pr.dock
            if (pr.widgets !== undefined) widgets = pr.widgets
            if (pr.theme) theme = pr.theme
            if (pr.autoLight !== undefined) autoLight = pr.autoLight
            if (pr.dayTheme) dayTheme = pr.dayTheme
            if (pr.nightTheme) nightTheme = pr.nightTheme
            if (pr.glassAlpha !== undefined) glassAlpha = pr.glassAlpha
            if (pr.barLayout !== undefined) barLayout = pr.barLayout
            if (pr.launcherStyle) launcherStyle = pr.launcherStyle
            if (pr.soundsOff) soundsOff = pr.soundsOff
        } catch (e) {}
        try { uiScale = JSON.parse(uiFile.text() || "{}").scale ?? 1.0 } catch (e) {}
        refreshPalette()
        themeSync.restart()
        // O Preto puro e o Suave não pagam desfoque. O Vidro liga, se não estiver na bateria.
        Laptop.setBlur(!(Laptop.autoPower && Laptop.onBattery))
    }

    // ---------- Paleta do wallpaper ----------
    // `qs ipc call theme refresh` (o wallhaven.sh chama ao trocar o wallpaper)
    IpcHandler {
        target: "theme"
        function refresh(): void { root.refreshPalette() }
        // Prévia: só as cores do shell (não salva, não troca wallpaper nem GTK)
        function preview(id: string): void { if (id in root.themes) root.theme = id }
        function contrast(on: bool): void { root.setContrast(on) }
        function scale(v: real): void { root.setUiScale(v) }
        // qs ipc call theme setStyle black | glass | soft
        function setStyle(name: string): void { root.setStyle(name) }
        // qs ipc call theme barLayout island | pill | tab
        function barLayout(name: string): void { root.setBarLayout(name) }
        // qs ipc call theme launcher classic | spotlight | launchpad | vicinae
        function launcher(name: string): void { root.setLauncherStyle(name) }
        // qs ipc call theme set rose-pine | noir | catppuccin …
        function set(id: string): void { root.setTheme(id) }
        function current(): string { return root.theme }
        function list(): string { return root.themeOrder.join(" ") }
        // qs ipc call theme accent theme|basic|wallpaper N
        function accent(mode: string, index: int): void { root.choose(mode, index) }
    }
    property int wallpaperVersion: 0     // muda a cada wallpaper novo (recarrega a prévia)

    // ---------- Wallpaper animado (hypr/scripts/live-wallpaper) ----------
    readonly property string liveScript: Paths.lib + "/live-wallpaper"
    property var liveVideos: []          // [{ file, name, thumb }] de ~/Videos/Wallpapers
    property string liveFile: ""         // vídeo ligado agora ("" = imagem normal)
    readonly property bool liveActive: liveFile !== ""
    FileView {
        id: liveState
        path: Quickshell.env("HOME") + "/.config/orbe/live.json"
        watchChanges: true
        printErrors: false
        onLoaded: { try { root.liveFile = JSON.parse(text()).file ?? "" } catch (e) { root.liveFile = "" } }
        onFileChanged: reload()
        onLoadFailed: root.liveFile = ""
    }
    function refreshLive() { if (!liveLister.running) liveLister.running = true }
    Process {
        id: liveLister
        command: ["sh", "-c", `"$1" thumbs; d="$(xdg-user-dir VIDEOS)/Wallpapers"
            for v in "$d"/*.mp4 "$d"/*.webm "$d"/*.mkv "$d"/*.mov "$d"/*.gif; do [ -f "$v" ] && echo "$v"; done`, "sh", root.liveScript]
        stdout: StdioCollector {
            onStreamFinished: {
                const thumbs = Quickshell.env("HOME") + "/.cache/orbe/live-thumbs/"
                root.liveVideos = text.split("\n").filter(l => l).map(f => {
                    const base = f.split("/").pop().replace(/\.[^.]+$/, "")
                    return { file: f, name: base, thumb: thumbs + base + ".jpg" }
                })
            }
        }
    }
    function setLive(file) {
        liveFile = file
        Quickshell.execDetached([liveScript, file])
    }
    function stopLive() {
        liveFile = ""
        Quickshell.execDetached([liveScript, "off"])
    }
    function refreshPalette() {
        if (!extractor.running) extractor.running = true
        if (!recentLister.running) recentLister.running = true
    }

    // ---------- Wallpapers recentes (os 5 últimos baixados) ----------
    readonly property string wallhavenDir: Quickshell.env("HOME") + "/Pictures/wallpapers/wallhaven"
    property var recentWallpapers: []    // caminhos, do mais novo para o mais antigo
    property string currentWallpaper: "" // caminho real do wallpaper aplicado

    Process {
        id: recentLister
        command: ["sh", "-c", "readlink -f \"$1\"; ls -1t \"$2\"/wallhaven-* 2>/dev/null | head -5",
                  "sh", root.wallpaperPath, root.wallhavenDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n")
                root.currentWallpaper = l[0] || ""
                root.recentWallpapers = l.slice(1).filter(x => x !== "")
            }
        }
    }

    // Aplica um wallpaper já baixado (mesmo caminho que o wallhaven.sh usa)
    // Para qual monitor o próximo wallpaper vai ("" = todos) — painel de estilo
    property string wallTarget: ""
    function setWallpaper(path) {
        if (!path || applier.running) return
        currentWallpaper = path
        // Escolher uma imagem desliga o wallpaper animado; com um monitor
        // escolhido, só ele muda
        applier.command = ["sh", "-c", '"$1/live-wallpaper" off; "$1/set-wallpaper" "$2" "$3"',
                           "sh", Paths.lib, path, wallTarget]
        applier.running = true
    }
    // Wallpaper de cada monitor (vazio = o mesmo em todos, o "atual")
    property var wallpaperMap: ({})
    FileView {
        path: Quickshell.env("HOME") + "/.config/orbe/wallpapers.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.wallpaperMap = JSON.parse(text() || "{}") } catch (e) { root.wallpaperMap = {} } }
        onLoadFailed: root.wallpaperMap = {}
    }
    function wallpaperFor(output) { return wallpaperMap[output] || wallpaperPath }
    Process { id: applier; onExited: root.refreshPalette() }

    Process {
        id: extractor
        command: ["magick", root.wallpaperPath, "-resize", "96x96", "-colors", "16",
                  "-format", "%c", "histogram:info:-"]
        stdout: StdioCollector {
            onStreamFinished: {
                const cols = []
                for (const line of text.split("\n")) {
                    const m = line.match(/^\s*(\d+):.*?#([0-9A-Fa-f]{6})/)
                    if (m) cols.push({ count: parseInt(m[1]), c: Qt.color("#" + m[2]) })
                }
                root.wallpaperPalettes = root.buildPalettes(cols)
                root.wallpaperVersion++
            }
        }
    }

    // Escolhe até 4 matizes vivas e distintas (peso: quantidade × saturação) e
    // ajusta cada uma para ficar legível sobre o preto
    function buildPalettes(cols) {
        const cand = cols
            .map(x => ({ h: x.c.hslHue, s: x.c.hslSaturation, l: x.c.hslLightness, w: x.count }))
            .filter(x => x.h >= 0 && x.s > 0.15 && x.l > 0.12 && x.l < 0.92)
            .sort((a, b) => b.w * (0.3 + b.s) - a.w * (0.3 + a.s))
        const hues = []
        for (const c of cand) {
            if (hues.length >= 4) break
            if (hues.every(h => Math.min(Math.abs(h.h - c.h), 1 - Math.abs(h.h - c.h)) > 0.08)) hues.push(c)
        }
        // Wallpaper com poucas cores: completa com variações da principal
        const base = hues[0] ?? { h: 0.6, s: 0.5 }
        while (hues.length < 4) hues.push({ h: (base.h + 0.25 * hues.length) % 1, s: base.s })
        return hues.map(c => tone(c.h * 360, Math.max(0.45, Math.min(0.85, c.s)), ""))
    }

    // Cor de destaque + tons da bolinha a partir de matiz (graus) e saturação
    function tone(hueDeg, sat, name) {
        const h = ((hueDeg % 360) + 360) % 360 / 360
        return {
            name: name,
            primary:   Qt.hsla(h, sat, 0.70, 1).toString(),
            secondary: Qt.hsla(h, sat * 0.45, 0.50, 1).toString(),
            tertiary:  Qt.hsla((h + 0.17) % 1, sat * 0.7, 0.62, 1).toString()
        }
    }
    function luminance(c) { return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b }
}
