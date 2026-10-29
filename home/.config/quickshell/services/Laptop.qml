// Bateria do notebook: modo de carga (o kernel expõe em charge_types) e saúde.
// - Standard: carrega até 100%
// - Long_Life: proteção, para em ~80% (bom para quem fica muito na tomada)
// - Fast: carga rápida
// A regra do udev (hypr/system/99-orbe-battery.rules) deixa o grupo wheel
// trocar o modo sem senha.
//
// Energia automática (ligada por padrão; o botão "Energia" do menu rápido
// alterna Automático → Equilibrado → Desempenho → Economia):
// - na tomada: perfil Desempenho e desfoque ligado (o fundo do Zen usa;
//   as outras janelas estão com no_blur e continuam nítidas)
// - na bateria: perfil Economia e sem blur (a placa de vídeo descansa)
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

Singleton {
    id: root

    readonly property string bat: "/sys/class/power_supply/BAT0"

    // ---------- Energia automática ----------
    property bool autoPower: true
    FileView {
        id: powerPref
        path: Quickshell.statePath("power.json")
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        try { autoPower = JSON.parse(powerPref.text() || "{}").auto ?? true } catch (e) {}
        applyAuto()
        liveFreezeLater.start()
    }
    function setAutoPower(on) {
        autoPower = on
        powerPref.setText(JSON.stringify({ auto: on }))
        if (on) applyAuto()
        else setBlur(true)
    }
    readonly property bool onBattery: UPower.onBattery
    onOnBatteryChanged: { applyAuto(); freezeLive(); batterySample.running = true }

    // Bateria por app (hypr/scripts/orbe-battery): uma amostra por minuto na bateria
    Process {
        id: batterySample
        command: [Paths.lib + "/orbe-battery", "sample"]
    }
    Timer {
        interval: 60000; repeat: true; running: root.onBattery
        onTriggered: batterySample.running = true
    }
    // Wallpaper animado congela na bateria (volta na tomada), mesmo sem o modo automático
    function freezeLive() { Quickshell.execDetached(["pkill", onBattery ? "-STOP" : "-CONT", "-x", "mpvpaper"]) }
    function applyAuto() {
        if (!autoPower) return
        PowerProfiles.profile = onBattery ? PowerProfile.PowerSaver
            : (PowerProfiles.hasPerformanceProfile ? PowerProfile.Performance : PowerProfile.Balanced)
        setBlur(!onBattery)
    }
    // O vídeo pode começar depois do shell (ao entrar na sessão)
    Timer { id: liveFreezeLater; interval: 8000; onTriggered: if (root.onBattery) root.freezeLive() }
    function setBlur(powerAllows) {
        const on = !!powerAllows
        Quickshell.execDetached(["hyprctl", "dispatch",
            `(function() hl.config({ decoration = { blur = { enabled = ${on} } } }) return hl.dsp.exec_cmd("true") end)()`])
    }

    FileView { id: typesFile; path: root.bat + "/charge_types"; printErrors: false }
    FileView { id: fullFile; path: root.bat + "/energy_full"; printErrors: false }
    FileView { id: designFile; path: root.bat + "/energy_full_design"; printErrors: false }
    FileView { id: cyclesFile; path: root.bat + "/cycle_count"; printErrors: false }

    // "Fast [Standard] Long_Life" → modos disponíveis e o atual
    readonly property var modes: typesFile.text().trim().split(/\s+/).map(m => m.replace(/[\[\]]/g, "")).filter(m => m)
    readonly property string mode: (typesFile.text().match(/\[(\w+)\]/) || [])[1] ?? ""
    readonly property bool supported: modes.length > 1
    readonly property bool writable: _writable
    property bool _writable: false
    Process {
        running: true
        command: ["sh", "-c", "[ -w \"$1\" ] && echo yes", "sh", root.bat + "/charge_types"]
        stdout: StdioCollector { onStreamFinished: root._writable = text.trim() === "yes" }
    }

    readonly property int health: {
        const f = parseInt(fullFile.text()), d = parseInt(designFile.text())
        return f > 0 && d > 0 ? Math.min(100, Math.round(f / d * 100)) : 0
    }
    readonly property int cycles: parseInt(cyclesFile.text()) || 0

    function label(m) {
        return ({ Standard: I18n.t("Normal"), Long_Life: I18n.t("Proteção (80%)"), Fast: I18n.t("Carga rápida") })[m] ?? m
    }

    // Normal → Proteção → Rápida → Normal (só os que o notebook tiver)
    function cycle() {
        const order = ["Standard", "Long_Life", "Fast"].filter(m => modes.includes(m))
        setMode(order[(order.indexOf(mode) + 1) % order.length])
    }
    function setMode(m) {
        if (!writable || !modes.includes(m)) return
        setter.command = ["sh", "-c", "printf '%s' \"$1\" > \"$2\"", "sh", m, bat + "/charge_types"]
        setter.running = true
    }
    Process { id: setter; onExited: typesFile.reload() }
}
