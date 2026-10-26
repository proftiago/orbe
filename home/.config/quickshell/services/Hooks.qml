// Automações ("quando X acontecer, faça Y"), como os hooks do Noctalia.
// Regras em ~/.config/orbe/automacoes.json, editadas em Configurações ›
// Automações: [{ id, event, filter, action, arg, on }].
// - event: um dos `events` abaixo; `filter` restringe (ex.: o nome da rede Wi-Fi)
// - action: um dos `actions`; `arg` é o valor (brilho, texto do aviso, comando)
// Comando livre roda com `sh -c` e recebe ORBE_EVENT (e ORBE_WIFI no Wi-Fi).
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris

Singleton {
    id: root

    // ---------- O que pode disparar ----------
    readonly property var events: [
        { id: "startup",     label: I18n.t("Ao ligar o computador"),          glyph: "󰐥" },
        { id: "lock",        label: I18n.t("Ao bloquear a tela"),            glyph: "󰌾" },
        { id: "unlock",      label: I18n.t("Ao desbloquear"),                glyph: "󰌿" },
        { id: "plug",        label: I18n.t("Ao ligar o carregador"),         glyph: "󰂄" },
        { id: "unplug",      label: I18n.t("Ao tirar o carregador"),         glyph: "󰂃" },
        { id: "battery20",   label: I18n.t("Bateria chegou a 20%"),          glyph: "󰁻" },
        { id: "full",        label: I18n.t("Bateria carregada (100%)"),       glyph: "󰁹" },
        { id: "wifiOn",      label: I18n.t("Ao conectar no Wi-Fi"),          glyph: "󰖩", filter: true },
        { id: "wifiOff",     label: I18n.t("Ao desconectar do Wi-Fi"),       glyph: "󰖪", filter: true },
        { id: "btAudioOn",   label: I18n.t("Ao conectar fone Bluetooth"),    glyph: "󰋋" },
        { id: "btAudioOff",  label: I18n.t("Ao desconectar fone Bluetooth"), glyph: "󰟎" },
        { id: "classOn",     label: I18n.t("Modo Aula começou"),             glyph: "󰑴" },
        { id: "focusOff",    label: I18n.t("Modo foco desligado"),           glyph: "󰒲" },
        { id: "light",       label: I18n.t("Tema claro ativado"),            glyph: "󰖨" },
        { id: "dark",        label: I18n.t("Tema escuro ativado"),           glyph: "󰖔" }
    ]
    // ---------- O que pode fazer ----------
    readonly property var actions: [
        { id: "pause",       label: I18n.t("Pausar a música"),               glyph: "󰏤" },
        { id: "play",        label: I18n.t("Tocar a música"),                glyph: "󰐊" },
        { id: "mute",        label: I18n.t("Silenciar o som"),               glyph: "󰝟" },
        { id: "unmute",      label: I18n.t("Ligar o som"),                   glyph: "󰕾" },
        { id: "dndOn",       label: I18n.t("Ligar Não perturbe"),            glyph: "󰂛" },
        { id: "dndOff",      label: I18n.t("Desligar Não perturbe"),         glyph: "󰂚" },
        { id: "saver",       label: I18n.t("Modo economia"),                 glyph: "󰌪" },
        { id: "balanced",    label: I18n.t("Modo equilibrado"),              glyph: "󰾅" },
        { id: "performance", label: I18n.t("Modo desempenho"),               glyph: "󰓅" },
        { id: "nightOn",     label: I18n.t("Ligar luz noturna"),             glyph: "󰖔" },
        { id: "nightOff",    label: I18n.t("Desligar luz noturna"),          glyph: "󰖨" },
        { id: "brightness",  label: I18n.t("Brilho da tela"),                glyph: "󰃟", arg: "number", hint: "%" },
        { id: "notify",      label: I18n.t("Mostrar um aviso"),              glyph: "󰍡", arg: "text", hint: I18n.t("texto do aviso") },
        { id: "command",     label: I18n.t("Rodar um comando"),              glyph: "󰆍", arg: "text", hint: I18n.t("comando (sh)") }
    ]
    function eventOf(id) { return events.find(e => e.id === id) ?? null }
    function actionOf(id) { return actions.find(a => a.id === id) ?? null }

    // ---------- Regras ----------
    property var rules: []
    property var log: []            // últimas execuções: { at, rule, ok }
    readonly property string path: Quickshell.env("HOME") + "/.config/orbe/automacoes.json"
    FileView {
        id: file
        path: root.path
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { const r = JSON.parse(text() || "[]"); root.rules = Array.isArray(r) ? r : [] } catch (e) { root.rules = [] } }
    }
    function save() {
        Quickshell.execDetached(["mkdir", "-p", Quickshell.env("HOME") + "/.config/orbe"])
        file.setText(JSON.stringify(rules, null, 1))
    }
    function add(event, filter, action, arg) {
        rules = rules.concat([{ id: String(Date.now()), event: event, filter: filter || "", action: action, arg: arg || "", on: true }])
        save()
    }
    function remove(id) { rules = rules.filter(r => r.id !== id); save() }
    function toggle(id) { rules = rules.map(r => r.id === id ? Object.assign({}, r, { on: !r.on }) : r); save() }

    // ---------- Disparo ----------
    function fire(event, info) {
        if (!ready && event !== "startup") return   // estados carregando no começo não contam
        for (const r of rules) {
            if (!r.on || r.event !== event) continue
            // Filtro do Wi-Fi: só naquela rede (sem diferenciar maiúsculas)
            if (r.filter && (info?.wifi ?? "").toLowerCase() !== r.filter.toLowerCase()) continue
            run(r, event, info)
        }
    }
    function run(r, event, info) {
        let ok = true
        try {
            switch (r.action) {
            case "pause": for (const p of Mpris.players.values) if (p.isPlaying && p.canPause) p.pause(); break
            case "play": if (Media.player?.canPlay) Media.player.play(); break
            case "mute": if (Pipewire.defaultAudioSink?.audio) Pipewire.defaultAudioSink.audio.muted = true; break
            case "unmute": if (Pipewire.defaultAudioSink?.audio) Pipewire.defaultAudioSink.audio.muted = false; break
            case "dndOn": ShellState.dnd = true; break
            case "dndOff": ShellState.dnd = false; break
            case "saver": PowerProfiles.profile = PowerProfile.PowerSaver; break
            case "balanced": PowerProfiles.profile = PowerProfile.Balanced; break
            case "performance": PowerProfiles.profile = PowerProfiles.hasPerformanceProfile ? PowerProfile.Performance : PowerProfile.Balanced; break
            case "nightOn": Night.setMode("on"); break
            case "nightOff": Night.setMode("off"); break
            case "brightness": {
                const v = Math.max(1, Math.min(100, parseInt(r.arg) || 50))
                Quickshell.execDetached(["brightnessctl", "-q", "set", v + "%"])
                Quickshell.execDetached(["qs", "ipc", "call", "osd", "brightness"])
                break
            }
            case "notify": Quickshell.execDetached(["notify-send", "-a", I18n.t("Automações"), "-i", "system-run", r.arg || eventOf(event)?.label || ""]); break
            case "command":
                if (r.arg) Quickshell.execDetached(["env", "ORBE_EVENT=" + event, "ORBE_WIFI=" + (info?.wifi ?? ""), "sh", "-c", r.arg])
                break
            default: ok = false
            }
        } catch (e) { ok = false }
        log = [{ at: Date.now(), event: event, action: r.action, arg: r.arg, ok: ok }].concat(log).slice(0, 10)
    }

    // `qs ipc call hooks fire <evento>`: dispara à mão (testes e scripts)
    IpcHandler {
        target: "hooks"
        function fire(event: string): void { root.fire(event) }
        function list(): string { return JSON.stringify(root.rules) }
    }

    // ---------- De onde vêm os eventos ----------
    property bool ready: false
    // "Ao ligar": só se o computador ligou há pouco (recarregar o shell não conta)
    FileView { id: uptime; path: "/proc/uptime"; blockLoading: true }
    Timer {
        interval: 6000; running: true
        onTriggered: {
            root.ready = true
            uptime.reload()
            if (parseFloat(uptime.text()) < 300) root.fire("startup")
        }
    }

    Connections {
        target: ShellState
        function onLockedChanged() { root.fire(ShellState.locked ? "lock" : "unlock") }
        function onLightChanged() { root.fire(ShellState.light ? "light" : "dark") }
    }

    // Bateria: 20% (uma vez por descarga) e cheia (uma vez por carga)
    readonly property var bat: UPower.displayDevice
    readonly property real pct: bat?.ready ? bat.percentage : 1
    property bool warned20: false
    property bool warnedFull: false
    Connections {
        target: UPower
        function onOnBatteryChanged() { root.fire(UPower.onBattery ? "unplug" : "plug") }
    }
    onPctChanged: {
        if (UPower.onBattery && pct <= 0.20 && !warned20) { warned20 = true; fire("battery20") }
        if (pct > 0.25) warned20 = false
        if (!UPower.onBattery && pct >= 0.995 && !warnedFull) { warnedFull = true; fire("full") }
        if (pct < 0.95) warnedFull = false
    }

    Connections {
        target: WifiWatch
        function onConnected(name) { root.fire("wifiOn", { wifi: name }) }
        function onDisconnected(name) { root.fire("wifiOff", { wifi: name }) }
    }

    // Fone Bluetooth: a saída padrão passa a ser (ou deixa de ser) um aparelho bluez
    readonly property bool btAudio: (Pipewire.defaultAudioSink?.name ?? "").startsWith("bluez_output")
    onBtAudioChanged: fire(btAudio ? "btAudioOn" : "btAudioOff")

    Connections {
        target: Focus
        function onModeChanged() {
            if (Focus.mode === "class") root.fire("classOn")
            else if (Focus.mode === "off") root.fire("focusOff")
        }
    }
}
