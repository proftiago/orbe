// Atualizações do sistema (pacman + AUR). Confere a cada hora; quando aparecem
// novas, a ilha avisa uma vez. O botão "Atualizações" do menu rápido abre o
// yay num terminal e, enquanto roda, a ilha mostra "Atualizando".
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property int count: -1          // -1 = ainda não conferiu
    property int notified: 0        // quantas já foram avisadas na ilha
    property bool checking: false
    readonly property bool updating: runner.running || oneRunner.running

    function check() {
        if (checker.running || runner.running) return
        checking = true
        checker.running = true
    }
    Process {
        id: checker
        command: ["sh", "-c", "{ checkupdates 2>/dev/null; yay -Qua 2>/dev/null; } | grep -c ."]
        stdout: StdioCollector {
            onStreamFinished: {
                root.checking = false
                const n = parseInt(text.trim())
                if (isNaN(n)) return
                root.count = n
                if (n > root.notified && n > 0) {
                    root.notified = n
                    Island.show("updates", { count: n }, 4500)
                }
                if (n === 0) root.notified = 0
            }
        }
    }
    // Primeira conferida alguns minutos depois de entrar; depois, de hora em hora
    Timer { interval: 3 * 60000; running: true; onTriggered: root.check() }
    Timer { interval: 60 * 60000; repeat: true; running: true; onTriggered: root.check() }

    // Atualizar: yay num terminal (pede a senha/rosto do sudo lá dentro)
    function run() {
        if (runner.running) return
        runner.running = true
        Island.dismiss()
    }
    // Um pacote do AUR só (os do sistema não: atualização parcial quebra o Arch)
    function runOne(name) {
        if (updating || !/^[A-Za-z0-9@._+-]+$/.test(name)) return
        oneRunner.command = ["kitty", "--title", "Orbe · " + I18n.t("Atualização"), "sh", "-c",
                             "yay -S --needed -- \"$2\"; s=$?; echo; printf '%s' \"$1\"; read -r _; exit $s", "sh",
                             I18n.t("Pronto. Enter fecha esta janela."), name]
        oneRunner.running = true
    }
    Process {
        id: oneRunner
        onExited: { root.count = -1; root.notified = 0; root.check() }
    }
    Process {
        id: runner
        command: ["kitty", "--title", "Orbe · " + I18n.t("Atualização"), "sh", "-c",
                  "\"$2/orbe-update\"; s=$?; echo; printf '%s' \"$1\"; read -r _; exit $s", "sh",
                  I18n.t("Pronto. Enter fecha esta janela."), Paths.lib]
        // Só avisa "atualizado" se o yay terminou sem erro (fechar no meio não conta)
        onExited: code => {
            root.count = -1
            root.notified = 0
            if (code === 0) Island.show("updated", {}, 3000)
            root.check()
        }
    }
}
