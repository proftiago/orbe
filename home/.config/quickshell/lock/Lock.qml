// Tela de bloqueio (substitui o hyprlock). Bloqueia com `qs ipc call lock lock`
// (o hypridle chama via loginctl lock-session / SUPER+L).
// Duas autenticações correm em paralelo: o rosto (Howdy, serviço PAM próprio
// em lock/pam/face) começa sozinho e tenta de novo quando você mexe no
// teclado/mouse; a senha usa o serviço "login", o mesmo do hyprlock.
// Não existe comando de desbloqueio por IPC, de propósito.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import "../services"

Scope {
    id: root

    property bool locked: false
    property bool unlocking: false        // animação de saída em andamento
    property string password: ""
    property bool checking: false         // senha sendo verificada
    property bool passFailed: false
    property bool reveal: false           // olhinho: mostra a senha digitada (volta a esconder ao apagar)
    onPasswordChanged: if (!password.length) reveal = false
    property string faceState: "idle"     // idle | scanning | failed | success
    property real lastFaceEnd: 0
    property bool standbyDemo: false      // prévia do StandBy (qs ipc call lock previewStandby)

    function lockNow() {
        if (locked) return
        password = ""; passFailed = false; checking = false; unlocking = false; reveal = false
        faceState = "idle"
        locked = true
        ShellState.locked = true
        Island.play("service-logout")
        Privacy.closeVault()   // o cofre fecha ao bloquear
        faceDelay.restart()   // dá tempo da tela aparecer antes de ligar a câmera
    }

    // Rosto ou senha deram certo: anima a saída e libera a sessão
    function finish() {
        if (unlocking) return
        unlocking = true
        Island.play("service-login")
        greetLater.start()
        if (faceCtx.active) faceCtx.abort()
        if (passCtx.active) passCtx.abort()
        unlockTimer.restart()
    }
    // Primeiro desbloqueio do dia: "Bom dia" na ilha (depois que a tela sumir)
    Timer { id: greetLater; interval: 1200; onTriggered: Info.greet(false) }
    Timer {
        id: unlockTimer
        interval: 450
        onTriggered: {
            root.locked = false
            ShellState.locked = false
            ScreenTime.unlocked()
            root.unlocking = false
            root.password = ""
            root.faceState = "idle"
            previewWin.visible = false
        }
    }

    // ---------- Rosto ----------
    Timer { id: faceDelay; interval: 350; onTriggered: root.startFace() }

    function startFace() {
        if (!locked || unlocking || faceCtx.active) return
        faceState = "scanning"
        if (!faceCtx.start()) { faceState = "failed"; lastFaceEnd = Date.now() }
    }
    // Atividade do usuário: se o rosto falhou, tenta outra vez (com intervalo)
    function poke() {
        if (locked && faceState === "failed" && Date.now() - lastFaceEnd > 2500) startFace()
    }

    PamContext {
        id: faceCtx
        configDirectory: Quickshell.shellDir + "/lock/pam"
        config: "face"
        // O serviço só tem o Howdy; se algo pedir senha aqui, desiste
        onPamMessage: if (responseRequired) abort()
        onCompleted: result => {
            root.lastFaceEnd = Date.now()
            if (result === PamResult.Success) {
                root.faceState = "success"
                successDelay.restart()
            } else {
                root.faceState = "failed"
            }
        }
        onError: {
            root.lastFaceEnd = Date.now()
            root.faceState = "failed"
        }
    }
    // Mostra o ✓ na ilha por um instante antes de sair
    Timer { id: successDelay; interval: 380; onTriggered: root.finish() }

    // ---------- Senha ----------
    function submit() {
        if (!password.length || checking || unlocking) return
        checking = true
        passFailed = false
        if (!passCtx.start()) { checking = false; passFailed = true }
    }

    PamContext {
        id: passCtx
        config: "login"
        onPamMessage: if (responseRequired) respond(root.password)
        onCompleted: result => {
            root.checking = false
            if (result === PamResult.Success) {
                root.finish()
            } else {
                root.passFailed = true
                root.password = ""
            }
        }
        onError: {
            root.checking = false
            root.passFailed = true
            root.password = ""
        }
    }

    // ---------- Superfícies (uma por monitor) ----------
    WlSessionLock {
        locked: root.locked
        WlSessionLockSurface {
            id: surface
            color: "black"
            LockContent {
                anchors.fill: parent
                lock: root
                screenRef: surface.screen
            }
        }
    }

    // Prévia sem bloquear nada (para ajustar o visual): `qs ipc call lock preview`
    PanelWindow {
        id: previewWin
        visible: false
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-lock-preview"
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "black"
        Loader {
            anchors.fill: parent
            active: previewWin.visible
            sourceComponent: LockContent {
                lock: root
                preview: true
                onCloseRequested: previewWin.visible = false
            }
        }
    }

    IpcHandler {
        target: "lock"
        function lock(): void { root.lockNow() }
        function preview(): void {
            previewWin.visible = !previewWin.visible
            if (previewWin.visible) { root.password = ""; root.passFailed = false; root.faceState = "idle" }
        }
        function isLocked(): bool { return root.locked }
        // Só na prévia: mostra um estado do rosto (idle | scanning | failed | success)
        function previewFace(state: string): void { if (previewWin.visible) root.faceState = state }
        // Só na prévia: mostra/esconde o StandBy
        function previewStandby(): void { root.standbyDemo = !root.standbyDemo }
    }
}
