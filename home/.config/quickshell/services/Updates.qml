// Atualizações do sistema (pacman + AUR). Confere a cada hora; quando aparecem
// novas, a ilha avisa uma vez. Atualizar roda em segundo plano (orbe-update-bg:
// a senha vai na janelinha do sistema) e a página mostra a barra de progresso;
// runTerminal() ainda abre o jeito antigo, no terminal.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property int count: -1          // -1 = ainda não conferiu
    property int notified: 0        // quantas já foram avisadas na ilha
    property bool checking: false
    readonly property bool updating: runner.running || bgRunner.running || oneRunner.running
    // Atualização em segundo plano
    property int progress: 0          // 0–100
    property string stage: ""         // "Instalando mesa (12/40)"
    property var news: []             // [{ title, link }] notícias do Arch desde a última vez
    property int lastCode: -1         // -1 = ainda não rodou nesta sessão; 0 = deu certo
    property bool needsRestart: false
    readonly property string logPath: Quickshell.env("HOME") + "/.cache/orbe/update.log"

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

    // Atualizar em segundo plano, sem terminal
    function run() {
        if (updating) return
        progress = 0; stage = I18n.t("Começando…"); news = []; lastCode = -1; needsRestart = false
        bgRunner.running = true
        Island.dismiss()
    }
    // O jeito antigo: orbe-update num terminal (mostra tudo e pergunta antes)
    function runTerminal() {
        if (updating) return
        runner.running = true
        Island.dismiss()
    }
    function showLog() {
        ShellState.launch(["kitty", "--title", "Orbe · " + I18n.t("Detalhes da atualização"), "sh", "-c",
                           "less +F -R \"$1\"", "sh", logPath])
    }
    Process {
        id: bgRunner
        command: [Paths.lib + "/orbe-update-bg"]
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("@p ")) {
                    const m = line.match(/^@p (\d+) (.*)$/)
                    if (m) { root.progress = +m[1]; root.stage = m[2] }
                } else if (line.startsWith("@noticia ")) {
                    const [title, link] = line.slice(9).split("|")
                    root.news = root.news.concat([{ title, link }])
                } else if (line.startsWith("@fim ")) {
                    const p = line.split(" ")
                    root.lastCode = +p[1]
                    root.needsRestart = p.includes("reiniciar") && root.lastCode === 0
                }
            }
        }
        onExited: code => {
            if (root.lastCode < 0) root.lastCode = code || 1      // morreu sem dizer @fim
            root.count = -1
            root.notified = 0
            if (root.lastCode === 0) Island.show("updated", {}, 3000)
            root.check()
        }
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
