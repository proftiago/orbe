// Modos de foco (como no iPhone/Android). Cada um liga o Não perturbe e mais
// algumas coisas; desligar volta tudo como estava.
// - work (Trabalho): Não perturbe
// - class (Aula): Não perturbe, sem sons do sistema e tela sempre ligada
//   (bom para dar aula online sem a tela apagar)
// - sleep (Dormir): Não perturbe, sem sons e luz noturna ligada
// - pomodoro: Não perturbe + ciclos de 25 min de foco e 5 de pausa (15 a
//   cada 4 ciclos); a contagem fica ao lado da hora e a ilha avisa as trocas
// Na ilha fechada, o ícone do modo fica ao lado da hora.
//   qs ipc call focus set class | off
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string mode: "off"
    readonly property bool active: mode !== "off"

    readonly property var modes: ({
        work:  { glyph: "󰃖", name: I18n.t("Trabalho") },
        class: { glyph: "󰑴", name: I18n.t("Aula") },
        sleep: { glyph: "󰒲", name: I18n.t("Dormir") },
        pomodoro: { glyph: "󱎫", name: I18n.t("Pomodoro") }
    })
    readonly property string glyph: modes[mode]?.glyph ?? ""
    readonly property string name: modes[mode]?.name ?? I18n.t("Desligado")

    // O que estava antes de ligar (para devolver ao desligar)
    property var saved: null

    FileView {
        id: stateFile
        path: Quickshell.statePath("focus.json")
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        try {
            const st = JSON.parse(stateFile.text() || "{}")
            // Reinício do shell com um modo ligado: reaplica os efeitos
            if (st.mode && st.mode in modes) { saved = st.saved ?? null; mode = st.mode; applyEffects(mode) }
        } catch (e) {}
    }
    function persist() { stateFile.setText(JSON.stringify({ mode: mode, saved: saved })) }

    function set(m) {
        if (!(m in modes)) m = "off"
        if (m === mode) return
        // Volta ao que era antes de qualquer modo, e aplica o novo por cima
        if (active && saved) restore()
        if (m !== "off") {
            saved = { dnd: ShellState.dnd, sounds: ShellState.sounds, caffeine: ShellState.caffeine, night: Night.mode }
            applyEffects(m)
        } else {
            saved = null
        }
        if (m !== "pomodoro") pomoEnd = 0
        mode = m
        persist()
        Island.show("focus", { mode: m }, 2200)
    }
    function applyEffects(m) {
        ShellState.dnd = true
        if (m === "pomodoro") startPomodoro()
        if (m === "class" || m === "sleep") ShellState.setSounds(false)
        if (m === "class") ShellState.caffeine = true
        if (m === "sleep") Night.setMode("on")
    }
    function restore() {
        ShellState.dnd = saved.dnd
        ShellState.setSounds(saved.sounds)
        ShellState.caffeine = saved.caffeine
        if (Night.mode !== saved.night) Night.setMode(saved.night)
    }
    // ---------- Pomodoro ----------
    readonly property int workMin: 25
    readonly property int shortMin: 5
    readonly property int longMin: 15
    property string pomoPhase: "work"     // work | break
    property int pomoCount: 0             // ciclos de foco completos
    property real pomoEnd: 0              // hora (ms) em que a fase acaba
    property real now: Date.now()
    readonly property real pomoLeft: Math.max(0, pomoEnd - now)
    function startPomodoro() {
        pomoPhase = "work"
        pomoCount = 0
        pomoEnd = Date.now() + workMin * 60000
        now = Date.now()
    }
    Timer {
        interval: 1000; repeat: true
        running: root.mode === "pomodoro" && root.pomoEnd > 0
        onTriggered: {
            root.now = Date.now()
            if (root.now < root.pomoEnd) return
            if (root.pomoPhase === "work") {
                root.pomoCount++
                const long = root.pomoCount % 4 === 0
                root.pomoPhase = "break"
                root.pomoEnd = root.now + (long ? root.longMin : root.shortMin) * 60000
                Island.show("pomodoro", { phase: "break", minutes: long ? root.longMin : root.shortMin }, 6000)
            } else {
                root.pomoPhase = "work"
                root.pomoEnd = root.now + root.workMin * 60000
                Island.show("pomodoro", { phase: "work", minutes: root.workMin }, 6000)
            }
            Island.play("complete", true)   // o aviso da troca toca mesmo em Não perturbe
        }
    }

    // Desligado → Trabalho → Pomodoro → Aula → Dormir → Desligado
    function cycle() {
        const order = ["off", "work", "pomodoro", "class", "sleep"]
        set(order[(order.indexOf(mode) + 1) % order.length])
    }

    IpcHandler {
        target: "focus"
        function set(mode: string): void { root.set(mode) }
        function cycle(): void { root.cycle() }
    }
}
