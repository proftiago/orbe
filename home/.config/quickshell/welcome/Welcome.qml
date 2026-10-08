// Boas-vindas: abre sozinho no primeiro login de um computador novo (depois do
// ~/Orbe/install.sh) e passa pelo básico: idioma, Wi-Fi, rosto, Google Drive
// e aparência. Cada passo pode ser pulado; no fim grava
// ~/.config/orbe/welcome-done e não abre mais.
//   qs ipc call welcome open    (abre de novo quando quiser)
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Scope {
    id: root

    property bool shown: false
    property int step: 0
    readonly property int last: 6
    readonly property string home: Quickshell.env("HOME")

    // Primeiro login: sem a marca, abre
    FileView {
        id: doneFile
        path: root.home + "/.config/orbe/welcome-done"
        printErrors: false
        onLoadFailed: firstRun.start()
    }
    Timer { id: firstRun; interval: 4000; onTriggered: root.open() }

    IpcHandler {
        target: "welcome"
        function open(): void { root.open() }
        function close(): void { root.shown = false }
        function step(n: int): void { root.step = Math.max(0, Math.min(root.last, n)) }   // testes
    }
    function open() { step = 0; shown = true; probe.running = true }
    function finish() {
        shown = false
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$HOME/.config/orbe" && touch "$HOME/.config/orbe/welcome-done"'])
    }

    // Como está cada coisa (para mostrar ✓ nos passos já resolvidos)
    property var status: ({})
    Process {
        id: probe
        command: ["sh", "-c",
            "printf 'lang=%s\\n' \"$LANG\"; " +
            "printf 'wifi=%s\\n' \"$(nmcli -t -f TYPE,STATE dev 2>/dev/null | grep -c ':connected$')\"; " +
            "printf 'drive=%s\\n' \"$(rclone listremotes 2>/dev/null | grep -c '^gdrive:$')\"; " +
            "printf 'pt=%s\\n' \"$(localectl list-locales 2>/dev/null | grep -c '^pt_BR')\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const st = {}
                for (const l of text.trim().split("\n")) { const [k, v] = l.split("="); st[k] = v }
                root.status = st
            }
        }
    }
    // Volta a conferir de tempos em tempos enquanto está aberto (o usuário pode
    // ter acabado de conectar o Wi-Fi ou o Drive num terminal)
    Timer { interval: 3000; repeat: true; running: root.shown; onTriggered: if (!probe.running) probe.running = true }

    function terminal(title, script) {
        ShellState.launch(["kitty", "--title", "Orbe · " + title, "sh", "-c",
            script + "; echo; printf '%s' \"$1\"; read -r _", "sh", I18n.t("Pronto. Enter fecha esta janela.")])
    }
    // Idioma: o Orbe troca na hora; o idioma do sistema (outros apps, no
    // próximo login) é gravado em segundo plano, com um pedido de autorização
    function setLanguage(pt) {
        I18n.setLang(pt ? "pt" : "en")
        const loc = pt ? "pt_BR.UTF-8" : "en_US.UTF-8"
        Quickshell.execDetached(["python3", Paths.lib + "/hyprsettings.py", "locale-set", loc, loc])
    }

    readonly property var steps: [
        { glyph: "", title: I18n.t("Bem-vindo ao Orbe"), text: I18n.t("Vamos deixar tudo do seu jeito. Leva um minuto, e dá para pular qualquer passo.") },
        { glyph: "󰗊", title: I18n.t("Idioma"), text: I18n.t("O Orbe muda na hora. Os outros apps seguem o idioma a partir do próximo login.") },
        { glyph: "󰖩", title: I18n.t("Internet"), text: I18n.t("Conecte-se a uma rede Wi-Fi. A bolinha da direita, na ilha, mostra a conexão.") },
        { glyph: "󰄀", title: I18n.t("Desbloqueio pelo rosto"), text: I18n.t("Olhe para a câmera para desbloquear e confirmar senhas. A senha continua funcionando.") },
        { glyph: "󰊶", title: "Google Drive", text: I18n.t("Seus arquivos do Drive aparecem no app Arquivos, como uma pasta.") },
        { glyph: "󰏘", title: I18n.t("Aparência"), text: I18n.t("Escolha o wallpaper, a cor de destaque e o estilo da ilha.") },
        { glyph: "󰄬", title: I18n.t("Tudo pronto"), text: I18n.t("Alguns atalhos para começar:") }
    ]

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Boas-vindas")
        implicitWidth: 560
        implicitHeight: 520
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 36
            spacing: 18

            Item { Layout.fillHeight: true }
            // Ícone do passo (no primeiro, o logo do Orbe)
            Item {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 88; implicitHeight: 88
                Image {
                    anchors.fill: parent
                    visible: root.step === 0
                    source: "file://" + Paths.data + "/logo.svg"
                    sourceSize: Qt.size(176, 176)
                }
                Rectangle {
                    anchors.fill: parent
                    visible: root.step > 0
                    radius: 44
                    color: ShellState.s1
                    Text {
                        anchors.centerIn: parent
                        text: root.steps[root.step].glyph
                        color: ShellState.accent
                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 38
                    }
                }
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.steps[root.step].title
                color: ShellState.fg
                font.family: ShellState.uiFont; font.pixelSize: 26; font.bold: true
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.steps[root.step].text
                color: ShellState.textDim
                wrapMode: Text.WordWrap
                font.family: ShellState.uiFont; font.pixelSize: 14
            }

            // ---- O que fazer em cada passo ----
            Item {
                Layout.fillWidth: true
                implicitHeight: root.step === 6 ? 150 : root.step === 0 ? 0 : 70

                // Idioma
                Row {
                    visible: root.step === 1
                    anchors.centerIn: parent
                    spacing: 10
                    Choice {
                        text: "Português (Brasil)"
                        selected: I18n.isPortuguese
                        onClicked: if (!selected) root.setLanguage(true)
                    }
                    Choice {
                        text: "English"
                        selected: !I18n.isPortuguese
                        onClicked: if (!selected) root.setLanguage(false)
                    }
                }
                // Wi-Fi
                Done { visible: root.step === 2 && root.status.wifi > 0; label: I18n.t("Conectado") }
                Choice {
                    visible: root.step === 2 && !(root.status.wifi > 0)
                    anchors.centerIn: parent
                    text: I18n.t("Escolher rede")
                    onClicked: Quickshell.execDetached(["qs", "ipc", "call", "island", "wifi"])
                }
                // Rosto
                // (os rostos ficam em /etc/howdy, que só o root lê: sempre oferece)
                Choice {
                    visible: root.step === 3
                    anchors.centerIn: parent
                    text: I18n.t("Cadastrar meu rosto")
                    onClicked: root.terminal(I18n.t("Rosto"), "sudo howdy add")
                }
                // Google Drive
                Done { visible: root.step === 4 && root.status.drive > 0; label: I18n.t("Conectado") }
                Choice {
                    visible: root.step === 4 && !(root.status.drive > 0)
                    anchors.centerIn: parent
                    text: I18n.t("Entrar com o Google")
                    onClicked: root.terminal("Google Drive",
                        "rclone config create gdrive drive scope=drive && systemctl --user enable --now orbe-gdrive.service")
                }
                // Aparência
                Choice {
                    visible: root.step === 5
                    anchors.centerIn: parent
                    text: I18n.t("Abrir estilo e cores")
                    onClicked: Quickshell.execDetached(["qs", "ipc", "call", "island", "style"])
                }
                // Atalhos
                Column {
                    visible: root.step === 6
                    anchors.centerIn: parent
                    spacing: 8
                    Repeater {
                        model: [
                            { keys: "Super + Space", what: I18n.t("Buscar apps, arquivos e configurações") },
                            { keys: "Super + K", what: I18n.t("Todos os atalhos") },
                            { keys: I18n.t("Clique na ilha"), what: I18n.t("Agenda, clima e timer") },
                            { keys: I18n.t("Bolinha da direita"), what: I18n.t("Menu rápido e notificações") }
                        ]
                        Row {
                            required property var modelData
                            spacing: 12
                            Rectangle {
                                width: 150; height: 28; radius: 14
                                color: ShellState.s2
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.keys
                                    color: ShellState.fg
                                    font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true
                                }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.what
                                color: ShellState.fgSoft
                                font.family: ShellState.uiFont; font.pixelSize: 13
                            }
                        }
                    }
                }
            }

            Item { Layout.fillHeight: true }
            // ---- Rodapé: progresso e navegação ----
            RowLayout {
                Layout.fillWidth: true
                Text {
                    visible: root.step > 0
                    text: I18n.t("Voltar")
                    color: ShellState.textDim
                    font.family: ShellState.uiFont; font.pixelSize: 13
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: root.step-- }
                }
                Item { Layout.fillWidth: true }
                Row {
                    spacing: 6
                    Repeater {
                        model: root.last + 1
                        Rectangle {
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            width: index === root.step ? 18 : 6; height: 6; radius: 3
                            color: index === root.step ? ShellState.accent : ShellState.s5
                            Behavior on width { NumberAnimation { duration: 180 } }
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    implicitWidth: nextText.implicitWidth + 36; implicitHeight: 40; radius: 20
                    color: nextArea.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent
                    Text {
                        id: nextText
                        anchors.centerIn: parent
                        text: root.step === 0 ? I18n.t("Começar") : root.step === root.last ? I18n.t("Começar a usar") : I18n.t("Próximo")
                        color: ShellState.onAccent
                        font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                    }
                    MouseArea {
                        id: nextArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.step === root.last ? root.finish() : root.step++
                    }
                }
            }
        }
    }

    component Choice: Rectangle {
        id: ch
        property string text
        property bool selected: false
        signal clicked()
        width: chText.implicitWidth + 40; height: 44; radius: 22
        color: selected ? ShellState.accent : chArea.containsMouse ? ShellState.s3 : ShellState.s2
        Text {
            id: chText
            anchors.centerIn: parent
            text: (ch.selected ? "󰄬  " : "") + ch.text
            color: ch.selected ? ShellState.onAccent : ShellState.fg
            font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: ch.selected
        }
        MouseArea { id: chArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ch.clicked() }
    }
    component Done: Text {
        property string label
        anchors.centerIn: parent
        text: "󰄬  " + label
        color: ShellState.green
        font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true
    }
}
