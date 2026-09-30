// Gravação de tela (wf-recorder) com o som do computador. Enquanto grava, a
// ilha mostra um pontinho vermelho com o tempo; clicar na ilha para.
// Salva em ~/Videos/Recordings. Tenta a placa de vídeo (VA-API, mais leve)
// e, se ela falhar, grava pelo processador.
//   qs ipc call recorder toggle   (tela do monitor em foco; SUPER + Shift + R)
//   qs ipc call recorder area     (escolhe uma área)
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property bool recording: proc.running
    property string file: ""
    property real startedAt: 0
    property real now: Date.now()
    readonly property real elapsed: recording ? now - startedAt : 0
    Timer { interval: 500; repeat: true; running: root.recording; onTriggered: root.now = Date.now() }

    property bool useGpu: true      // cai para o processador se a VA-API falhar

    function start(area) {
        if (recording) return
        const dir = Quickshell.env("HOME") + "/Videos/Recordings"
        const stamp = new Date().toLocaleString(Qt.locale("C"), "yyyy-MM-dd_HH-mm-ss")
        file = dir + "/recording-" + stamp + ".mp4"
        // Monitor em foco perguntado ao Hyprland na hora (o do Quickshell pode estar atrasado)
        const where = area ? '-g "$(slurp)"'
                           : `-o "$(hyprctl monitors -j | python3 -c 'import json,sys; print(next(m["name"] for m in json.load(sys.stdin) if m["focused"]))')"`
        const codec = useGpu ? "-c h264_vaapi -d /dev/dri/renderD128" : ""
        proc.command = ["sh", "-c", `
            mkdir -p "$1"
            sink=$(pactl get-default-sink 2>/dev/null)
            exec wf-recorder ${where} ${codec} --audio="$sink.monitor" -f "$2" >/dev/null 2>&1`,
            "sh", dir, file]
        lastArea = area
        startedAt = Date.now()
        now = startedAt
        proc.running = true
    }
    property bool lastArea: false
    function stop() { if (recording) Quickshell.execDetached(["pkill", "-INT", "-x", "wf-recorder"]) }
    function toggle(area) { recording ? stop() : start(area) }

    Process {
        id: proc
        onExited: code => {
            const quick = Date.now() - root.startedAt < 2500
            // Falhou logo de cara com a placa de vídeo: tenta pelo processador
            if (quick && code !== 0 && root.useGpu && !root.lastArea) {
                root.useGpu = false
                root.start(false)
                return
            }
            if (!quick || code === 0) Island.show("recorded", { path: root.file }, 4000)
        }
    }

    IpcHandler {
        target: "recorder"
        function toggle(): void { root.toggle(false) }
        function area(): void { root.toggle(true) }
        function stop(): void { root.stop() }
    }
}
