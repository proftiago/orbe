// Atividades ao vivo da ilha (estilo Dynamic Island do iPhone).
// - Passageiras (`activity`): volume, brilho, carregador, bateria fraca,
//   notificação nova, captura de tela, timer que acabou. Aparecem na ilha
//   fechada do monitor em foco e somem sozinhas.
// - Contínuas: timer e cronômetro rodando (contagem ao lado da hora) e os
//   pontinhos de privacidade (câmera verde, microfone laranja).
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower

Singleton {
    id: root

    // ---------- Atividade passageira ----------
    // { kind, ...dados }; `sticky` só sai com clique (timer acabou)
    property var activity: null
    // ---------- Aula / tela compartilhada ----------
    // Com Não perturbe (os modos de foco, incluindo o Aula automático) ou com a
    // tela compartilhada, a ilha — que fica no centro, onde o aluno olha — só
    // mostra o que a pessoa provocou ou é urgente. O resto (atualizações, chuva,
    // resumo semanal, música, saudação…) espera numa fila e aparece depois.
    readonly property var quietOk: ({
        volume: 1, brightness: 1, lockKey: 1, charging: 1, lowBattery: 1, timerDone: 1, focus: 1,
        event: 1, sharing: 1, pomodoro: 1, shot: 1, recorded: 1, ocr: 1, display: 1, reminder: 1,
        noteSaved: 1, sent: 1, dropHint: 1, device: 1, usb: 1, notif: 1
    })
    function isQuiet() { return ShellState.dnd || ScreenShare.active }
    property var pending: []              // [{ kind, data, ms, t }]
    function show(kind, data, ms) {
        if (activity?.kind === "timerDone" && kind !== "timerDone") return   // o alarme tem prioridade
        if (isQuiet() && !quietOk[kind]) {
            pending = pending.filter(p => p.kind !== kind).concat([{ kind: kind, data: data, ms: ms, t: Date.now() }]).slice(-4)
            return
        }
        activity = Object.assign({ kind: kind }, data || {})
        if (ms > 0) hideTimer.arm(ms)
        else hideTimer.stop()
    }
    // Acabou a aula: mostra o que ficou guardado (um de cada vez, o que tiver
    // menos de 2 h), sem atropelar uma atividade que esteja na tela
    Timer {
        interval: 5000; repeat: true
        running: root.pending.length > 0
        onTriggered: {
            if (root.isQuiet() || root.activity) return
            const fresh = root.pending.filter(p => Date.now() - p.t < 2 * 3600000)
            const next = fresh.shift()
            root.pending = fresh
            if (next) root.show(next.kind, next.data, Math.max(next.ms || 0, 3500))
        }
    }
    function dismiss() { activity = null; hideTimer.stop() }
    Timer {
        id: hideTimer
        function arm(ms) { interval = ms; stop(); start() }
        onTriggered: root.activity = null
    }

    // Ignora os eventos iniciais (Pipewire/UPower) ao abrir o shell
    property bool ready: false
    Timer { interval: 2000; running: true; onTriggered: root.ready = true }

    // ---------- Carregador e bateria ----------
    readonly property var bat: UPower.displayDevice
    readonly property real batPct: bat?.ready ? bat.percentage : 0
    Connections {
        target: UPower
        function onOnBatteryChanged() {
            if (!root.ready) return
            if (!UPower.onBattery) {
                root.show("charging", {}, 3200)
                root.play("power-plug")
            } else {
                root.play("power-unplug")
            }
        }
    }
    property int lastWarned: 100
    onBatPctChanged: {
        if (!ready || !UPower.onBattery) { lastWarned = 100; return }
        const p = Math.round(batPct * 100)
        for (const lvl of [20, 10, 5]) {
            if (p <= lvl && lastWarned > lvl) {
                lastWarned = lvl
                show("lowBattery", { pct: p }, 5000)
                play("dialog-warning")
                break
            }
        }
    }

    // ---------- Sons ----------
    // Sutis (volume baixo) e só com "Sons do sistema" ligado; `always` é para
    // o alarme do timer, que toca mesmo com os sons desligados. Cada evento
    // (`kind`) ainda pode ser desligado sozinho em Configurações › Som.
    readonly property var soundKinds: ({
        "message": "message", "power-plug": "charger", "power-unplug": "charger", "dialog-warning": "battery",
        "service-login": "lock", "service-logout": "lock", "screen-capture": "screenshot", "alarm-clock-elapsed": "alarm"
    })
    function play(name, always, kind) {
        if (ShellState.soundsOff[kind || soundKinds[name] || name]) return
        if (!always && !ShellState.sounds) return
        // Sons do Orbe (hypr/scripts/orbe-sounds); sem o arquivo, usa o padrão do Linux
        Quickshell.execDetached(["sh", "-c", 'f="$HOME/.local/share/orbe/sounds/$1.oga"; [ -f "$f" ] || f="/usr/share/orbe/data/sounds/$1.oga"; [ -f "$f" ] || f="/usr/share/sounds/freedesktop/stereo/$1.oga"; exec pw-play --volume 0.45 "$f"', "sh", name])
    }

    // ---------- Timer ----------
    property int timerMinutes: 5          // duração escolhida
    property real timerEnd: 0             // hora (ms) em que acaba, se rodando
    property real timerLeftPaused: 0      // restante (ms) quando pausado
    readonly property bool timerRunning: timerEnd > 0
    readonly property bool timerPaused: !timerRunning && timerLeftPaused > 0
    readonly property bool timerActive: timerRunning || timerPaused
    property real now: Date.now()
    readonly property real timerLeft: timerRunning ? Math.max(0, timerEnd - now) : timerPaused ? timerLeftPaused : timerMinutes * 60000

    function timerStart() {
        timerEnd = Date.now() + (timerPaused ? timerLeftPaused : timerMinutes * 60000)
        timerLeftPaused = 0
        now = Date.now()
    }
    function timerPause() {
        if (!timerRunning) return
        timerLeftPaused = Math.max(1000, timerEnd - Date.now())
        timerEnd = 0
    }
    function timerStop() { timerEnd = 0; timerLeftPaused = 0 }
    function timerAdjust(delta) { timerMinutes = Math.max(1, Math.min(180, timerMinutes + delta)) }

    // ---------- Cronômetro ----------
    property real swStart: 0              // hora (ms) em que voltou a contar
    property real swAccum: 0              // tempo acumulado antes da última pausa
    readonly property bool swRunning: swStart > 0
    readonly property bool swActive: swRunning || swAccum > 0
    readonly property real swElapsed: swAccum + (swRunning ? now - swStart : 0)
    function swToggle() {
        if (swRunning) { swAccum += Date.now() - swStart; swStart = 0 }
        else { swStart = Date.now(); now = Date.now() }
    }
    function swReset() { swStart = 0; swAccum = 0 }

    // Relógio interno enquanto algo conta
    Timer {
        interval: 200; repeat: true
        running: root.timerRunning || root.swRunning
        onTriggered: {
            root.now = Date.now()
            if (root.timerRunning && root.now >= root.timerEnd) {
                root.timerEnd = 0
                root.show("timerDone", {}, 0)
                alarm.count = 0
                alarm.start()
            }
        }
    }
    // Alarme: toca algumas vezes enquanto o aviso estiver na ilha
    Timer {
        id: alarm
        property int count: 0
        interval: 1600; repeat: true; triggeredOnStart: true
        onTriggered: {
            if (root.activity?.kind !== "timerDone" || count >= 6) { stop(); return }
            root.play("alarm-clock-elapsed", true)
            count++
        }
    }

    // m:ss (ou h:mm:ss)
    function fmt(ms, tenths) {
        const t = Math.floor(ms / 1000)
        const h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, s = t % 60
        let r = (h > 0 ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(s).padStart(2, "0")
        if (tenths) r += "." + Math.floor((ms % 1000) / 100)
        return r
    }

    // ---------- Privacidade ----------
    // Microfone: algum app gravando (stream de entrada de áudio no Pipewire)
    // (ignora quem só grava o som do computador, como o gravador de tela)
    readonly property bool micOn: Pipewire.nodes.values.some(n => n.type === PwNodeType.AudioInStream
                                                                 && !n.name.startsWith("bluez_capture_internal")
                                                                 && n.name !== "orbe_noise_capture"     // o filtro sem ruído não conta
                                                                 && !/wf-recorder/i.test(n.name + " " + (n.properties["application.name"] ?? "")))
    // Câmera: o kernel acorda a webcam (USB) só enquanto alguém a usa; vale
    // também para o Howdy, que roda como root
    property bool camOn: false
    // A página Câmera lê/muda os ajustes (v4l2-ctl), o que acorda a webcam por
    // ~2 s sem imagem: nesse tempo a bolinha verde não acende
    property bool camQuiet: false
    function quietCamera() { camQuiet = true; camQuietTimer.restart() }
    Timer { id: camQuietTimer; interval: 4000; onTriggered: root.camQuiet = false }
    readonly property bool camShown: camOn && !camQuiet
    Process {
        running: true
        command: ["sh", "-c", `
            last=x
            while :; do
                s=0
                for i in /sys/bus/usb/devices/*/*:*/bInterfaceClass; do
                    [ "$(cat "$i" 2>/dev/null)" = 0e ] || continue
                    d=\${i%/*}; d=\${d%/*}
                    [ "$(cat "$d/power/runtime_status" 2>/dev/null)" = active ] && s=1
                done
                [ "$s" != "$last" ] && { echo "$s"; last=$s; }
                sleep 1
            done`]
        stdout: SplitParser { onRead: line => root.camOn = line.trim() === "1" }
    }

    // Para testar o visual: qs ipc call activity preview device '{"name":"Fone","battery":80}'
    IpcHandler {
        target: "activity"
        function preview(kind: string, data: string): void {
            let d = {}
            try { d = JSON.parse(data || "{}") } catch (e) {}
            root.show(kind, d, 4000)
        }
        function dismiss(): void { root.dismiss() }
    }

    // ---------- IPC ----------
    // qs ipc call timer start 10 | stop | stopwatch
    IpcHandler {
        target: "timer"
        function start(minutes: int): void { if (minutes > 0) root.timerMinutes = minutes; root.timerStop(); root.timerStart() }
        function stop(): void { root.timerStop(); if (root.activity?.kind === "timerDone") root.dismiss() }
        function stopwatch(): void { root.swToggle() }
        function stopwatchReset(): void { root.swReset() }
    }
}
