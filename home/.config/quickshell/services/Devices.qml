// Celular (KDE Connect) e acessórios Bluetooth.
// - Celular: bateria, "tocar o celular" para achá-lo, enviar arquivos (solte
//   arquivos na ilha) e bloqueio por proximidade: se o celular sumir da rede
//   e o computador estiver parado há 1 minuto, a tela bloqueia (desligado por
//   padrão). As notificações do celular chegam sozinhas pelo kdeconnectd.
// - Bluetooth: ao conectar um fone/caixa, a ilha mostra o nome e a bateria
//   (como os AirPods no iPhone).
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire

Singleton {
    id: root

    readonly property string scripts: Paths.lib + "/"

    // ---------- Celular ----------
    property var phones: []
    // O celular principal: o pareado que está por perto (ou o último pareado)
    readonly property var phone: phones.find(p => p.paired && p.reachable) ?? phones.find(p => p.paired) ?? null
    readonly property bool connected: phone?.reachable ?? false

    function refresh() { if (!poll.running) poll.running = true }
    Process {
        id: poll
        command: [root.scripts + "orbe-phone"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = []
                try { list = JSON.parse(text) } catch (e) { return }
                const before = root.phone
                root.phones = list
                const now = root.phone
                if (!root.ready) return
                // Chegou/voltou para perto
                if (now && now.reachable && !(before?.reachable ?? false))
                    Island.show("device", { name: now.name, battery: now.battery, charging: now.charging, dev: "phone" }, 4000)
                // Bateria do celular acabando (uma vez por descida)
                if (now && now.battery >= 0 && !now.charging && now.battery <= 15 && root.lowWarned !== now.id) {
                    root.lowWarned = now.id
                    Island.show("device", { name: now.name, battery: now.battery, dev: "phone", low: true }, 5000)
                }
                if (now && (now.charging || now.battery > 20)) root.lowWarned = ""
                // Ficou longe: bloqueio por proximidade
                if (before?.reachable && now && !now.reachable) root.lostAt = Date.now()
                if (now?.reachable) root.lostAt = 0
            }
        }
    }
    property string lowWarned: ""
    property bool ready: false
    Timer { interval: 3000; running: true; onTriggered: { root.refresh(); readyLater.start() } }
    Timer { id: readyLater; interval: 4000; onTriggered: root.ready = true }
    Timer { interval: 20000; repeat: true; running: true; onTriggered: root.refresh() }

    function ring() { if (phone) Quickshell.execDetached(["kdeconnect-cli", "--ring", "-d", phone.id]) }
    function share(paths) {
        if (!phone || !connected || !paths.length) return false
        for (const p of paths) Quickshell.execDetached(["kdeconnect-cli", "--share", p, "-d", phone.id])
        Island.show("sent", { name: phone.name, count: paths.length }, 3000)
        return true
    }
    function openPairing() { ShellState.launch(["kdeconnect-app"]) }

    // ---------- Painel do celular (bar/PhoneMenu) ----------
    property string phoneStatus: ""   // retorno da última ação ("Enviado", erro…)
    function say(t) { phoneStatus = t; statusClear.restart() }
    Timer { id: statusClear; interval: 4000; onTriggered: root.phoneStatus = "" }
    function sendClipboard() {
        if (!connected) return
        Quickshell.execDetached(["kdeconnect-cli", "--send-clipboard", "-d", phone.id])
        say(I18n.t("Área de transferência enviada"))
    }
    // Link vai como link (abre no navegador do celular); o resto, como texto
    function shareText(t) {
        t = t.trim()
        if (!connected || !t) return
        const url = /^(https?:\/\/|www\.)\S+$/i.test(t)
        Quickshell.execDetached(["kdeconnect-cli", url ? "--share" : "--share-text", url && !/^https?:/i.test(t) ? "https://" + t : t, "-d", phone.id])
        say(url ? I18n.t("Link enviado") : I18n.t("Texto enviado"))
    }
    function sendSms(number, text) {
        number = number.replace(/[^0-9+]/g, "")
        if (!connected || !number || !text.trim()) return false
        Quickshell.execDetached(["kdeconnect-cli", "--send-sms", text, "--destination", number, "-d", phone.id])
        say(I18n.t("SMS enviado para %1").arg(number))
        return true
    }
    // Arquivos do celular: monta por sftp e abre no Arquivos
    property bool browsing: false
    property bool needSshfs: false
    function browse() {
        if (!connected || browseJob.running) return
        browsing = true
        browseJob.command = [scripts + "orbe-phone", "browse", phone.id]
        browseJob.running = true
    }
    Process {
        id: browseJob
        stdout: StdioCollector {
            onStreamFinished: {
                root.browsing = false
                let r = {}
                try { r = JSON.parse(text) } catch (e) {}
                if (r.ok && r.path) Quickshell.execDetached([root.scripts + "files-open", r.path])
                else if (r.error === "sshfs") root.needSshfs = true
                else root.say(I18n.t("O celular não liberou os arquivos (abra o KDE Connect nele e permita)"))
            }
        }
    }
    // O sshfs vem do pacman (pede a senha numa janela)
    function installSshfs() {
        sshfsJob.running = true
    }
    Process {
        id: sshfsJob
        command: ["pkexec", "pacman", "-S", "--needed", "--noconfirm", "sshfs"]
        onExited: code => {
            if (code === 0) { root.needSshfs = false; root.say(I18n.t("Pronto, pode abrir os arquivos")) }
            else root.say(I18n.t("Não foi possível instalar o sshfs"))
        }
    }

    // ---------- Bloqueio por proximidade ----------
    property bool proximityLock: false
    property real lostAt: 0
    FileView {
        id: prefFile
        path: Quickshell.statePath("devices.json")
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: { try { proximityLock = JSON.parse(prefFile.text() || "{}").proximityLock ?? false } catch (e) {} }
    function setProximityLock(on) { proximityLock = on; prefFile.setText(JSON.stringify({ proximityLock: on })) }

    // Parado há 1 minuto (sem teclado nem mouse)
    IdleMonitor { id: idle; timeout: 60; respectInhibitors: true }
    Timer {
        interval: 5000; repeat: true
        running: root.proximityLock && root.lostAt > 0
        onTriggered: {
            if (idle.isIdle) {
                root.lostAt = 0
                Quickshell.execDetached([root.scripts + "lock-screen"])
            }
        }
    }

    // ---------- Bluetooth: fones, caixas… ----------
    // Guarda quem estava conectado para avisar só quando conecta
    property var btWas: ({})
    Instantiator {
        model: Bluetooth.devices
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectedChanged() {
                if (!modelData.connected || !root.ready) return
                // A bateria chega um instante depois da conexão
                btDelay.dev = modelData
                btDelay.restart()
            }
        }
    }
    Timer {
        id: btDelay
        property var dev: null
        interval: 2500
        onTriggered: {
            if (!dev || !dev.connected) return
            Island.show("device", {
                name: dev.name || dev.deviceName,
                battery: dev.batteryAvailable ? Math.round(dev.battery * 100) : -1,
                dev: dev.icon || "audio-headset"
            }, 4000)
        }
    }
    // ---------- Saída de som ----------
    // Trocou a saída (HDMI, USB…): a ilha mostra para onde o som foi. Bluetooth
    // já aparece no aviso de conexão acima. O volume de cada saída o próprio
    // PipeWire lembra.
    readonly property var sink: Pipewire.defaultAudioSink
    onSinkChanged: if (ready && sink && !sink.name.startsWith("bluez_")) sinkLater.restart()
    Timer {
        id: sinkLater
        interval: 800
        onTriggered: if (root.sink) Island.show("device", { name: root.sink.description || root.sink.name, dev: "speaker" }, 3000)
    }

    // Fones conectados agora (para o menu rápido)
    readonly property var btConnected: Bluetooth.devices.values.filter(d => d.connected)
}
