// Luz noturna (hyprsunset). Três modos, guardados em night.json:
// - off: cores normais
// - on: sempre quente
// - auto: esquenta aos poucos no pôr do sol e volta no nascer. Os horários
//   são calculados aqui (fórmula da NOAA) com as coordenadas do fuso horário
//   (/usr/share/zoneinfo/zone1970.tab), sem internet.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string mode: "off"          // off | on | auto
    readonly property int warm: 4000     // temperatura da noite (K)
    readonly property int ramp: 40       // minutos de transição
    property int current: 6500           // temperatura aplicada agora
    readonly property bool active: current < 6400

    // ---------- Preferência ----------
    FileView {
        id: prefFile
        path: Quickshell.statePath("night.json")
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        try {
            const p = JSON.parse(prefFile.text() || "{}")
            mode = p.mode || "off"
            if (p.bedtime !== undefined) bedtime = p.bedtime
            if (p.bedStart !== undefined) bedStart = p.bedStart
            if (p.bedEnd !== undefined) bedEnd = p.bedEnd
        } catch (e) {}
        tzProc.running = true
    }
    function savePrefs() {
        prefFile.setText(JSON.stringify({ mode: mode, bedtime: bedtime, bedStart: bedStart, bedEnd: bedEnd }))
    }

    // ---------- Hora de dormir: tela em tons de cinza ----------
    // Como o "Relaxar" do iPhone: no horário escolhido (ou no foco Dormir) a
    // tela perde a cor aos poucos (25% a cada 30 s), com um shader do Hyprland
    // (hypr/shaders/grayscale-*.glsl). Fora do horário, a cor volta.
    property bool bedtime: false
    property int bedStart: 22 * 60 + 30      // minutos desde a meia-noite
    property int bedEnd: 6 * 60
    property int grayLevel: 0                // aplicado agora: 0, 25, 50, 75 ou 100
    function setBedtime(on) { bedtime = on; savePrefs(); grayTick() }
    function setBedStart(m) { bedStart = (m + 1440) % 1440; savePrefs(); grayTick() }
    function setBedEnd(m) { bedEnd = (m + 1440) % 1440; savePrefs(); grayTick() }
    function inBedWindow(d) {
        const m = d.getHours() * 60 + d.getMinutes()
        return bedStart <= bedEnd ? (m >= bedStart && m < bedEnd) : (m >= bedStart || m < bedEnd)
    }
    function hhmm(m) { const d = new Date(); d.setHours(Math.floor(m / 60), m % 60, 0); return hm(d) }
    function grayTick() {
        const want = (bedtime && inBedWindow(new Date())) || Focus.mode === "sleep"
        const next = want ? Math.min(100, grayLevel + 25) : 0
        if (next !== grayLevel) applyGray(next)
    }
    function applyGray(level) {
        grayLevel = level
        const path = level > 0 ? Quickshell.env("HOME") + "/.config/hypr/shaders/grayscale-" + level + ".glsl" : ""
        Quickshell.execDetached(["hyprctl", "dispatch",
            `(function() hl.config({ decoration = { screen_shader = "${path}" } }) return hl.dsp.exec_cmd("true") end)()`])
    }
    Timer { interval: 30000; repeat: true; running: true; triggeredOnStart: true; onTriggered: root.grayTick() }
    Connections { target: Focus; function onModeChanged() { root.grayTick() } }

    function setMode(m) {
        mode = m
        savePrefs()
        update()
    }
    // Desligado → Automático → Ligado → Desligado
    function cycle() { setMode(mode === "off" ? "auto" : mode === "auto" ? "on" : "off") }

    // ---------- Localização (pelo fuso horário) ----------
    property real lat: -23.55
    property real lon: -46.63
    Process {
        id: tzProc
        command: ["sh", "-c", "tz=$(timedatectl show -p Timezone --value); awk -v tz=\"$tz\" '$3 == tz { print $2 }' /usr/share/zoneinfo/zone1970.tab"]
        stdout: StdioCollector {
            onStreamFinished: {
                // ±DDMM±DDDMM ou ±DDMMSS±DDDMMSS
                const m = text.trim().match(/^([+-])(\d{2})(\d{2})(\d{2})?([+-])(\d{3})(\d{2})(\d{2})?$/)
                if (m) {
                    root.lat = (m[1] === "-" ? -1 : 1) * (+m[2] + m[3] / 60 + (m[4] || 0) / 3600)
                    root.lon = (m[5] === "-" ? -1 : 1) * (+m[6] + m[7] / 60 + (m[8] || 0) / 3600)
                }
                root.update()
            }
        }
    }

    // ---------- Sol ----------
    // Nascer e pôr do sol do dia de `d` (Date locais)
    function sunTimes(d) {
        const rad = Math.PI / 180
        const y = d.getFullYear(), mo = d.getMonth(), da = d.getDate()
        const n = Math.floor((Date.UTC(y, mo, da) - Date.UTC(y, 0, 0)) / 864e5)
        const g = 2 * Math.PI / 365 * (n - 1)
        const eq = 229.18 * (0.000075 + 0.001868 * Math.cos(g) - 0.032077 * Math.sin(g)
                             - 0.014615 * Math.cos(2 * g) - 0.040849 * Math.sin(2 * g))
        const decl = 0.006918 - 0.399912 * Math.cos(g) + 0.070257 * Math.sin(g) - 0.006758 * Math.cos(2 * g)
                   + 0.000907 * Math.sin(2 * g) - 0.002697 * Math.cos(3 * g) + 0.00148 * Math.sin(3 * g)
        const cosH = Math.cos(90.833 * rad) / (Math.cos(lat * rad) * Math.cos(decl)) - Math.tan(lat * rad) * Math.tan(decl)
        const ha = Math.acos(Math.max(-1, Math.min(1, cosH))) / rad
        const base = Date.UTC(y, mo, da)
        return {
            rise: new Date(base + (720 - 4 * (lon + ha) - eq) * 6e4),
            set: new Date(base + (720 - 4 * (lon - ha) - eq) * 6e4)
        }
    }
    property var today: sunTimes(new Date())

    // Temperatura que o modo automático quer agora (rampa suave nas bordas)
    function autoTarget(now) {
        const t = sunTimes(now), half = ramp / 2 * 6e4
        const k = now.getTime()
        const frac = (a, b) => Math.max(0, Math.min(1, (k - a) / (b - a)))
        // manhã: esfria de warm → 6500; tarde: esquenta de 6500 → warm
        const morning = frac(t.rise.getTime() - half, t.rise.getTime() + half)
        const evening = frac(t.set.getTime() - half, t.set.getTime() + half)
        const day = morning - evening   // 1 de dia, 0 à noite
        return Math.round((warm + (6500 - warm) * Math.max(0, Math.min(1, day))) / 100) * 100
    }

    // ---------- Aplicar ----------
    function update() {
        const now = new Date()
        today = sunTimes(now)
        const target = mode === "on" ? warm : mode === "auto" ? autoTarget(now) : 6500
        if (Math.abs(target - current) < 100 && started) return
        current = target
        started = true
        apply.command = ["sh", "-c", `
            pgrep -x hyprsunset >/dev/null || { hyprsunset -i >/dev/null 2>&1 & sleep 0.5; }
            if [ "$1" -ge 6400 ]; then hyprctl hyprsunset identity; else hyprctl hyprsunset temperature "$1"; fi`,
            "sh", String(target)]
        apply.running = true
    }
    property bool started: false
    Process { id: apply }
    Timer { interval: 60000; repeat: true; running: true; onTriggered: root.update() }

    function hm(d) { return d.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP") }
    // Texto do botão no menu rápido
    readonly property string status: {
        if (mode === "off") return I18n.t("Desligado")
        if (mode === "on") return I18n.t("Ligado")
        return active ? I18n.t("Automático · até ") + hm(sunTimes(new Date(Date.now() + (new Date().getHours() >= 12 ? 864e5 : 0))).rise)
                      : I18n.t("Automático · às ") + hm(today.set)
    }
}
