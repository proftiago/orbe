// Modo jogo automático: um jogo em tela cheia liga o desempenho máximo, o Não
// perturbe e tira animações e blur (mais FPS, menos atraso). Ao sair da tela
// cheia ou fechar o jogo, tudo volta como estava e a ilha mostra quanto tempo
// você jogou. Jogo = janela que se declara "game" (Hyprland contentType) ou
// com cara de jogo (Steam/Proton, Lutris, Heroic, Minecraft, emuladores…).
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.UPower

Singleton {
    id: root

    property bool active: false
    property string game: ""
    property real since: 0
    property var saved: null

    readonly property var gameClass: /^(steam_app_\d+|steam_app_default|gamescope|.+\.exe|minecraft.*|org\.prismlauncher\..*|net\.lutris\..*|retroarch|.*heroic.*|.*pcsx2.*|.*dolphin-emu.*|.*rpcs3.*|.*yuzu.*|.*ryujinx.*|.*cemu.*)$/i

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["fullscreen", "activewindow", "activewindowv2", "closewindow"].includes(event.name)) check.restart()
        }
    }
    Timer { id: check; interval: 400; onTriggered: if (!probe.running) probe.running = true }
    Process {
        id: probe
        command: ["hyprctl", "activewindow", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let w = {}
                try { w = JSON.parse(text || "{}") } catch (e) {}
                const cls = w.class || w.initialClass || ""
                const isGame = (w.fullscreen ?? 0) > 0 && (w.contentType === "game" || root.gameClass.test(cls))
                if (isGame && !root.active) root.enter(w.title || cls)
                else if (!isGame && root.active) root.leave()
            }
        }
    }

    function hypr(lua) {
        Quickshell.execDetached(["hyprctl", "dispatch", `(function() ${lua} return hl.dsp.exec_cmd("true") end)()`])
    }

    function enter(name) {
        active = true
        game = name
        since = Date.now()
        saved = { dnd: ShellState.dnd, profile: PowerProfiles.profile, autoPower: Laptop.autoPower }
        ShellState.dnd = true
        if (PowerProfiles.hasPerformanceProfile) PowerProfiles.profile = PowerProfile.Performance
        hypr("hl.config({ animations = { enabled = false }, decoration = { blur = { enabled = false } } })")
    }

    function leave() {
        active = false
        const played = Date.now() - since
        if (saved) {
            ShellState.dnd = saved.dnd
            if (saved.autoPower) Laptop.applyAuto()            // automático: volta ao da tomada/bateria
            else PowerProfiles.profile = saved.profile
        }
        // Blur volta só onde o modo de energia deixa (na bateria fica desligado)
        const blur = !(Laptop.autoPower && UPower.onBattery)
        hypr(`hl.config({ animations = { enabled = true }, decoration = { blur = { enabled = ${blur} } } })`)
        if (played > 60000) Island.show("game", { name: game, played: played }, 5000)
        saved = null
    }

    IpcHandler {
        target: "gamemode"
        function status(): string { return root.active ? "ativo: " + root.game : "desligado" }
    }
}
