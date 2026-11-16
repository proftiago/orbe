// Menu rápido (clique esquerdo na bolinha de status), no visual do Orbe:
// botões de vidro com fio fino, controles deslizantes finos com um orbe.
// Volume/brilho, botões de liga/desliga, atalhos e energia à esquerda; as
// notificações numa coluna à direita. (A mídia tem a bolinha própria à
// esquerda da ilha.)
// O lápis entra no modo de edição: escolher quais botões aparecem, a ordem e
// o tamanho (grande = 2 colunas com texto; pequeno = 1 coluna só com ícone).
// Wi-Fi e Bluetooth abrem os menus deles (openWifi / openBluetooth).
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import "../services"

Rectangle {
    id: root
    signal closeRequested()
    signal openWifi()
    signal openBluetooth()
    signal openPhone()
    property bool active: false        // menu aberto: atualiza os estados

    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string scripts: Paths.lib + "/"

    // Botões à esquerda (360) e notificações à direita (some ao editar os botões)
    readonly property int qsWidth: 340
    // controles que ficam nos blocos fixos da Central de Controle
    readonly property var ccFixed: ["wifi", "bluetooth", "phone", "dnd", "focus", "dark", "caffeine", "sound"]
    readonly property int notifWidth: 300
    readonly property bool showNotifs: false   // notificações ficam na Central de Notificações (bar/NotifPanel.qml)
    width: qsWidth + (showNotifs ? notifWidth + 17 : 0)
    implicitHeight: Math.max(content.implicitHeight, showNotifs ? notifCenter.implicitHeight : 0) + 32
    property real maxHeight: 10000   // altura máxima no monitor (vem da barra)
    radius: ShellState.panelRadius
    color: ShellState.panel

    function run(cmd) { Quickshell.execDetached(["sh", "-c", cmd]) }
    // Fecha o menu antes de rodar (para prints e apps não pegarem o menu)
    function runAfterClose(cmd) { closeRequested(); run("sleep 0.35; " + cmd) }
    function runAfterCloseFn(fn) { closeRequested(); fn() }

    // ---------- Rodapé: você e energia ----------
    property bool powerMenu: false
    readonly property string userName: {
        const u = Quickshell.env("USER") || ""
        const line = gecos.text().split("\n").find(l => l.startsWith(u + ":")) ?? ""
        return (line.split(":")[4] ?? "").split(",")[0] || u
    }
    FileView { id: gecos; path: "/etc/passwd"; blockLoading: true; printErrors: false }
    property string uptimeText: ""
    FileView { id: upFile; path: "/proc/uptime"; blockLoading: true; printErrors: false }
    function readUptime() {
        upFile.reload()
        const sec = parseFloat(upFile.text()) || 0
        const h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60)
        uptimeText = I18n.t("ligado há ") + (h > 0 ? h + " h " + m + " min" : m + " min")
    }
    function power(cmd) {
        powerMenu = false
        if (cmd === "lock") runAfterClose("loginctl lock-session")
        else if (cmd === "suspend") runAfterClose("systemctl suspend")
        else if (cmd === "logout") run("hyprctl dispatch 'hl.dsp.exit()'")
        else if (cmd === "reboot") run("systemctl reboot")
        else if (cmd === "poweroff") run("systemctl poweroff")
    }

    // ---------- Estados que vêm de comandos ----------
    property bool wifiOn: false
    property string wifiName: ""
    property bool nightOn: false
    property bool hasSunset: true
    property bool airplaneOn: false
    property bool darkOn: true
    property bool recording: false
    property bool hasRecorder: false
    property bool hasPicker: false

    Process {
        id: poll
        command: ["sh", "-c",
            "export LC_ALL=C; nmcli radio wifi; " +
            "nmcli -t -f TYPE,STATE,CONNECTION dev | grep '^wifi:connected:' | head -1 | cut -d: -f3-; " +
            "pgrep -x hyprsunset >/dev/null && echo night-on || echo night-off; " +
            "command -v hyprsunset >/dev/null && echo has-sunset || echo no-sunset; " +
            // Modo avião: tudo (Wi-Fi e Bluetooth) bloqueado no rfkill
            "rfkill -n -o SOFT | grep -q unblocked && echo air-off || echo air-on; " +
            "gsettings get org.gnome.desktop.interface color-scheme; " +
            "pgrep -x wf-recorder >/dev/null && echo rec-on || echo rec-off; " +
            "command -v wf-recorder >/dev/null && echo has-rec; " +
            "command -v hyprpicker >/dev/null && echo has-picker"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n")
                root.wifiOn = l[0].trim() === "enabled"
                root.wifiName = (l[1] || "").trim()
                root.nightOn = text.includes("night-on")
                root.hasSunset = text.includes("has-sunset")
                root.airplaneOn = text.includes("air-on")
                root.darkOn = text.includes("prefer-dark")
                root.recording = text.includes("rec-on")
                root.hasRecorder = text.includes("has-rec")
                root.hasPicker = text.includes("has-picker")
            }
        }
    }
    // Lê já na inicialização (o menu abre com os estados prontos) e a cada 3s aberto
    Component.onCompleted: poll.running = true
    Timer { interval: 3000; repeat: true; running: root.active; triggeredOnStart: true; onTriggered: poll.running = true }
    Timer { id: repoll; interval: 1500; onTriggered: poll.running = true }

    // ---------- Serviços ----------
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    PwObjectTracker { objects: [ root.sink, root.source ] }

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var btDevice: Bluetooth.devices.values.find(d => d.connected) ?? null

    // Brilho: mesma escala perceptiva do `brightnessctl -e4`
    FileView { id: bCur; path: "/sys/class/backlight/intel_backlight/brightness"; blockLoading: true }
    FileView { id: bMax; path: "/sys/class/backlight/intel_backlight/max_brightness"; blockLoading: true }
    property real brightness: 0
    function readBrightness() {
        bCur.reload(); bMax.reload()
        brightness = Math.pow(parseInt(bCur.text()) / parseInt(bMax.text()), 1 / 4)
    }
    onActiveChanged: {
        if (active) { readBrightness(); readUptime(); armed = "" }
        else { editing = false; selected = -1; powerMenu = false }
    }
    Timer { id: brightApply; interval: 40; onTriggered: root.run("brightnessctl -e4 -q set " + Math.max(1, Math.round(root.brightness * 100)) + "%") }

    // ---------- Componentes ----------
    component Glyph: Text {
        font.family: root.iconFont
        font.pixelSize: 20
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    // ---------- Registro dos botões ----------
    // Todos os botões possíveis; ShellState.qsTiles guarda quais aparecem
    readonly property var allTiles: ["wifi", "bluetooth", "dnd", "mic", "power", "caffeine", "night",
                                     "airplane", "dark", "sound", "chimes", "phone", "focus", "battery", "updates", "screenshot", "wallpaper", "record", "picker", "private", "noise", "display"]
    readonly property bool btOn: adapter?.enabled ?? false
    readonly property int profile: PowerProfiles.profile
    readonly property string videosDir: Quickshell.env("HOME") + "/Videos"

    function tileIcon(id) {
        switch (id) {
        case "wifi":       return wifiOn ? "󰖩" : "󰖪"
        case "bluetooth":  return !btOn ? "󰂲" : btDevice ? "󰂱" : "󰂯"
        case "dnd":        return ShellState.dnd ? "󰂛" : "󰂚"
        case "mic":        return (source?.audio?.muted ?? false) ? "󰍭" : "󰍬"
        case "power":      return profile === PowerProfile.PowerSaver ? "󰌪" : profile === PowerProfile.Performance ? "󰓅" : "󰾅"
        case "caffeine":   return "󰅶"
        case "night":      return "󰖔"
        case "battery":    return Laptop.mode === "Long_Life" ? "󰂃" : Laptop.mode === "Fast" ? "󱐋" : "󰁹"
        case "updates":    return "󰚰"
        case "phone":      return Devices.connected ? "󰄜" : "󰥐"
        case "focus":      return Focus.active ? Focus.glyph : "󰽥"
        case "airplane":   return "󰀝"
        case "dark":       return "󰔎"
        case "sound":      return (sink?.audio?.muted ?? false) ? "󰝟" : "󰕾"
        case "chimes":     return ShellState.sounds ? "󰂞" : "󱏧"
        case "screenshot": return "󰹑"
        case "wallpaper":  return "󰋩"
        case "record":     return "󰑊"
        case "picker":     return "󰎃"
        case "private":    return ScreenShare.active ? "󰍹" : "󰶐"
        case "noise":      return Noise.on ? "󰍬" : "󰍭"
        case "display":    return Display.mirror ? "󰍺" : "󰍹"
        }
        return "?"
    }
    function tileLabel(id) {
        return ({ wifi: "Wi-Fi", bluetooth: "Bluetooth", dnd: I18n.t("Não perturbe"), mic: I18n.t("Microfone"), power: I18n.t("Energia"),
                  caffeine: I18n.t("Cafeína"), night: I18n.t("Luz noturna"), airplane: I18n.t("Modo avião"), dark: I18n.t("Modo escuro"),
                  sound: I18n.t("Som"), chimes: I18n.t("Sons do sistema"), battery: I18n.t("Bateria"), updates: I18n.t("Atualizações"), focus: I18n.t("Foco"), phone: Devices.phone?.name ?? I18n.t("Celular"), screenshot: I18n.t("Captura de tela"), wallpaper: I18n.t("Novo wallpaper"), private: I18n.t("Tela privada"), noise: I18n.t("Sem ruído"), display: I18n.t("Tela externa"),
                  record: I18n.t("Gravar tela"), picker: I18n.t("Conta-gotas") })[id] ?? id
    }
    function tileSub(id) {
        switch (id) {
        case "wifi":       return !wifiOn ? I18n.t("Desligado") : !wifiName ? I18n.t("Sem conexão")
                                : ScreenShare.active ? I18n.t("Conectado") : wifiName
        case "bluetooth":  return !adapter ? I18n.t("Indisponível") : !btOn ? I18n.t("Desligado") : btDevice?.name ?? I18n.t("Ligado")
        case "dnd":        return ShellState.dnd ? I18n.t("Ligado") : I18n.t("Desligado")
        case "mic":        return (source?.audio?.muted ?? false) ? I18n.t("Mudo") : I18n.t("Ligado")
        case "power":      return (Laptop.autoPower ? I18n.t("Automático · ") : "")
                                + (profile === PowerProfile.PowerSaver ? I18n.t("Economia") : profile === PowerProfile.Performance ? I18n.t("Desempenho") : I18n.t("Equilibrado"))
        case "caffeine":   return ShellState.caffeine ? I18n.t("Tela sempre ligada") : I18n.t("Desligado")
        case "night":      return !hasSunset ? I18n.t("Instale o hyprsunset") : Night.status
        case "focus":      return Focus.name
        case "phone":      return !Devices.phone ? I18n.t("Toque para parear")
                                : !Devices.connected ? I18n.t("Longe ou desconectado")
                                : (Devices.phone.battery >= 0 ? Devices.phone.battery + "%" + (Devices.phone.charging ? " · " + I18n.t("carregando") : "") + " · " : "")
                                  + I18n.t("tocar, enviar, SMS…")
        case "battery":    return !Laptop.supported ? I18n.t("Indisponível") : !Laptop.writable ? I18n.t("Falta liberar (instalador)") : Laptop.label(Laptop.mode)
        case "updates":    return Updates.updating ? I18n.t("Atualizando…") : Updates.checking ? I18n.t("Conferindo…")
                                : Updates.count < 0 ? I18n.t("Toque para conferir") : Updates.count === 0 ? I18n.t("Sistema em dia")
                                : Updates.count + " " + I18n.t("disponíveis")
        case "airplane":   return airplaneOn ? I18n.t("Ligado") : I18n.t("Desligado")
        case "dark":       return ShellState.light ? I18n.t("Desligado") : I18n.t("Ligado")
        case "sound":      return (sink?.audio?.muted ?? false) ? I18n.t("Mudo") : (sink?.description || I18n.t("Ligado"))
        case "chimes":     return ShellState.sounds ? I18n.t("Ligado") : I18n.t("Desligado")
        case "screenshot": return I18n.t("Selecionar área")
        case "wallpaper":  return I18n.t("Baixar do Wallhaven")
        case "record":     return !hasRecorder ? I18n.t("Instale o wf-recorder") : Recorder.recording ? I18n.t("Gravando — toque para parar") : I18n.t("Tela inteira")
        case "noise":      return Noise.on ? I18n.t("Microfone filtrado") : I18n.t("Desligado")
        case "display":    return !Display.external ? I18n.t("Nenhum monitor") : Display.mirror ? I18n.t("Duplicando") : I18n.t("Estendendo")
        case "private":    return ScreenShare.casting ? I18n.t("Tela compartilhada") : ScreenShare.manual ? I18n.t("Ligado") : I18n.t("Automático no Meet")
        case "picker":     return !hasPicker ? I18n.t("Instale o hyprpicker") : I18n.t("Copia a cor")
        }
        return ""
    }
    function tileOn(id) {
        switch (id) {
        case "wifi":      return wifiOn
        case "bluetooth": return btOn
        case "dnd":       return ShellState.dnd
        case "mic":       return source?.audio?.muted ?? false
        case "power":     return Laptop.autoPower || profile !== PowerProfile.Balanced
        case "caffeine":  return ShellState.caffeine
        case "night":     return Night.mode !== "off"
        case "battery":   return Laptop.mode !== "" && Laptop.mode !== "Standard"
        case "focus":     return Focus.active
        case "phone":     return Devices.connected
        case "updates":   return Updates.count > 0 || Updates.updating
        case "airplane":  return airplaneOn
        case "dark":      return !ShellState.light
        case "sound":     return sink?.audio?.muted ?? false
        case "chimes":    return ShellState.sounds
        case "record":    return Recorder.recording
        case "private":   return ScreenShare.active
        case "noise":     return Noise.on
        case "display":   return Display.mirror
        }
        return false
    }
    // Botões com lista própria: o círculo liga/desliga, o resto abre a lista
    function hasToggle(id) { return id === "wifi" || (id === "bluetooth" && !!adapter) }
    function tileToggle(id) {
        if (id === "wifi") { wifiOn = !wifiOn; run("nmcli radio wifi " + (wifiOn ? "on" : "off")); repoll.restart() }
        else if (id === "bluetooth" && adapter) adapter.enabled = !adapter.enabled
    }
    function tileAction(id) {
        switch (id) {
        case "wifi":      openWifi(); break
        case "bluetooth": openBluetooth(); break
        case "dnd":       ShellState.dnd = !ShellState.dnd; break
        case "mic":       if (source?.audio) source.audio.muted = !source.audio.muted; break
        case "sound":     if (sink?.audio) sink.audio.muted = !sink.audio.muted; break
        case "caffeine":  ShellState.caffeine = !ShellState.caffeine; break
        case "chimes":    ShellState.setSounds(!ShellState.sounds); break
        case "private":   ScreenShare.toggle(); break
        case "noise":     Noise.toggle(); break
        case "display":   Display.toggle(); break
        case "power":
            // Ciclo: automático (tomada/bateria) → equilibrado → desempenho → economia → automático
            if (Laptop.autoPower) { Laptop.setAutoPower(false); PowerProfiles.profile = PowerProfile.Balanced }
            else if (profile === PowerProfile.Balanced && PowerProfiles.hasPerformanceProfile) PowerProfiles.profile = PowerProfile.Performance
            else if (profile !== PowerProfile.PowerSaver) PowerProfiles.profile = PowerProfile.PowerSaver
            else Laptop.setAutoPower(true)
            break
        case "night":
            // Desligado → Automático (pôr do sol) → Ligado
            if (hasSunset) Night.cycle()
            break
        case "battery":   Laptop.cycle(); break
        case "focus":     Focus.cycle(); break
        case "phone":
            // Sem celular: abre o pareamento; com celular: o painel (tocar, copiar, SMS…)
            if (!Devices.phone) runAfterCloseFn(() => Devices.openPairing())
            else openPhone()
            break
        case "updates":
            if (Updates.count > 0) runAfterCloseFn(() => Updates.run())
            else Updates.check()
            break
        case "airplane":
            airplaneOn = !airplaneOn
            run("rfkill " + (airplaneOn ? "block" : "unblock") + " all"); repoll.restart(); break
        case "dark": {
            // Troca para o tema da mesma família no outro modo (Gruvbox ↔ Gruvbox Light…);
            // o orbe-theme leva o claro/escuro para os apps GTK/Qt
            const pair = ShellState.themes[ShellState.theme]?.pair
            if (pair && ShellState.themes[pair]) { darkOn = !!ShellState.themes[pair].light === false; ShellState.setTheme(pair) }
            break
        }
        case "screenshot": runAfterClose(scripts + "screenshot.sh area"); break
        case "wallpaper":  run(scripts + "wallhaven.sh"); break
        case "record":
            if (!hasRecorder) return
            if (Recorder.recording) Recorder.stop()
            else runAfterCloseFn(() => Recorder.start(false))
            break
        case "picker":
            if (hasPicker) runAfterClose("hyprpicker -a"); break
        }
    }

    // ---------- Edição dos botões (lápis) ----------
    property bool editing: false
    property int selected: -1          // índice do botão escolhido na edição
    function withTiles(fn) { const l = ShellState.qsTiles.map(t => ({ id: t.id, big: t.big })); fn(l); ShellState.saveTiles(l) }
    function moveSelected(d) {
        const j = selected + d
        if (selected < 0 || j < 0 || j >= ShellState.qsTiles.length) return
        withTiles(l => { const t = l[selected]; l[selected] = l[j]; l[j] = t })
        selected = j
    }
    function resizeSelected() { if (selected >= 0) withTiles(l => l[selected].big = !l[selected].big) }
    function removeSelected() { if (selected >= 0) { withTiles(l => l.splice(selected, 1)); selected = -1 } }
    function addTile(id) { withTiles(l => l.push({ id: id, big: false })) }
    readonly property var availableTiles: allTiles.filter(id => !ShellState.qsTiles.some(t => t.id === id))

    // Botão do menu: grande (2 colunas, ícone + nome + estado) ou pequeno
    // (1 coluna, só ícone, nome no balão). Na edição, clicar seleciona.
    // Visual do Orbe: vidro neutro e o ícone num círculo que acende (um orbe
    // na cor de destaque) quando está ligado. Wi-Fi e Bluetooth: o círculo
    // liga/desliga e o resto do botão (com a setinha) abre a lista.
    component Tile: Rectangle {
        id: tile
        property string tid
        property bool big: true
        property bool isSelected: false
        property bool adding: false        // na lista "adicionar": mostra um "+"
        signal pressed()
        readonly property bool on: root.tileOn(tid) && !adding
        readonly property bool split: big && !adding && !root.editing && root.hasToggle(tid)
        Layout.columnSpan: big ? 2 : 1
        Layout.fillWidth: true
        // módulo da Central de Controle do macOS: bloco bem arredondado e translúcido
        implicitHeight: 56
        radius: 18
        color: Qt.alpha(ShellState.fg, area.containsMouse ? 0.13 : 0.08)
        border.width: isSelected ? 2 : 1
        border.color: isSelected ? ShellState.fg : Qt.alpha(ShellState.fg, 0.06)
        Behavior on color { ColorAnimation { duration: 160 } }
        scale: area.pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }

        // Ícone no círculo (aceso = orbe na cor de destaque)
        Rectangle {
            id: dot
            z: 2
            width: 34; height: 34; radius: 17
            x: tile.big ? 11 : (tile.width - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            // ligado = círculo azul do macOS; desligado = cinza translúcido
            color: tile.on ? "#0a84ff" : Qt.alpha(ShellState.fg, dotArea.containsMouse ? 0.2 : 0.13)
            Behavior on color { ColorAnimation { duration: 200 } }
            scale: dotArea.pressed ? 0.9 : 1
            Behavior on scale { NumberAnimation { duration: 120 } }
            // Aceso vira um orbe: luz de cima à esquerda, sombra na borda de baixo
            Shape {
                id: shine
                anchors.fill: parent
                readonly property real r: width / 2
                opacity: 0      // estilo macOS: círculo liso, sem brilho de orbe
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: 0; strokeColor: "transparent"
                    fillGradient: RadialGradient {
                        centerX: shine.r * 0.7; centerY: shine.r * 0.6; centerRadius: shine.r * 1.5
                        focalX: centerX; focalY: centerY
                        GradientStop { position: 0; color: Qt.alpha("#ffffff", 0.34) }
                        GradientStop { position: 0.5; color: "transparent" }
                        GradientStop { position: 1; color: Qt.alpha("#000000", 0.3) }
                    }
                    PathAngleArc { centerX: shine.r; centerY: shine.r; radiusX: shine.r; radiusY: shine.r; startAngle: 0; sweepAngle: 360 }
                }
            }
            Rectangle {
                anchors.centerIn: parent
                z: -1
                width: parent.width + 10; height: width; radius: width / 2
                color: Qt.alpha(ShellState.accent, 0.18)
                opacity: 0
            }
            Glyph {
                anchors.centerIn: parent
                width: 20
                font.pixelSize: 16
                text: root.tileIcon(tile.tid)
                color: tile.on ? "#ffffff" : ShellState.fg
                Behavior on color { ColorAnimation { duration: 200 } }
            }
            // Só nos botões com lista: o círculo é o liga/desliga
            MouseArea {
                id: dotArea
                anchors.fill: parent
                anchors.margins: -3
                enabled: tile.split
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.tileToggle(tile.tid)
            }
        }
        Column {
            visible: tile.big
            anchors.left: dot.right; anchors.leftMargin: 10
            anchors.right: parent.right; anchors.rightMargin: tile.split ? 24 : 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            Text {
                width: parent.width; elide: Text.ElideRight
                text: root.tileLabel(tile.tid)
                color: ShellState.fg
                font.family: root.font; font.pixelSize: 12; font.weight: Font.DemiBold
            }
            Text {
                width: parent.width; elide: Text.ElideRight
                visible: text !== ""
                text: root.tileSub(tile.tid)
                color: ShellState.textFaint
                font.family: root.font; font.pixelSize: 10
            }
        }
        // Setinha: abre a lista (Wi-Fi, Bluetooth)
        Glyph {
            visible: tile.split
            anchors.right: parent.right; anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            text: "󰅂"
            font.pixelSize: 13
            color: area.containsMouse ? ShellState.fg : ShellState.textFaint
        }
        // "+" nos que podem ser adicionados
        Rectangle {
            visible: tile.adding
            anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 5
            width: 16; height: 16; radius: 8
            color: Qt.alpha(ShellState.accent, 0.2)
            border.width: 1; border.color: Qt.alpha(ShellState.accent, 0.5)
            Glyph { anchors.centerIn: parent; text: "󰐕"; color: ShellState.accent; font.pixelSize: 11 }
        }
        // Nome num balão nos botões pequenos
        Timer { id: tTip; interval: 450; onTriggered: tBox.show = true }
        Rectangle {
            id: tBox
            property bool show: false
            visible: opacity > 0 && !tile.big
            opacity: show ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
            z: 10
            y: -height - 6
            x: {
                const bx = tile.mapToItem(root, 0, 0).x
                return Math.max(12 - bx, Math.min(root.width - 12 - bx - width, (tile.width - width) / 2))
            }
            width: tTipText.implicitWidth + 20; height: 26; radius: ShellState.rSm
            color: ShellState.s3
            border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.08)
            Text {
                id: tTipText
                anchors.centerIn: parent
                text: root.tileLabel(tile.tid) + (tile.adding || root.tileSub(tile.tid) === "" ? "" : " · " + root.tileSub(tile.tid))
                color: ShellState.fg
                font.family: root.font; font.pixelSize: 11
            }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: if (containsMouse) tTip.restart(); else { tTip.stop(); tBox.show = false }
            onClicked: { tBox.show = false; tile.pressed() }
        }
    }

    // Controle deslizante no estilo da Central de Controle do macOS: módulo com
    // título ("Som", "Tela") e trilho grosso que enche de branco, com o ícone dentro
    component Slider: Rectangle {
        id: sl
        property real value: 0
        property string icon
        property string title
        signal moved(real v)
        readonly property real v: Math.max(0, Math.min(1, value))
        Layout.fillWidth: true
        implicitHeight: 72
        radius: 18
        color: Qt.alpha(ShellState.fg, 0.08)
        border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.06)

        Text {
            x: 14; y: 10
            text: sl.title
            color: ShellState.fg
            font.family: root.font; font.pixelSize: 12; font.weight: Font.DemiBold
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: 14; y: 10
            text: Math.round(sl.v * 100) + "%"
            color: ShellState.textFaint
            font.family: root.font; font.pixelSize: 11
            font.features: { "tnum": 1 }
        }
        Item {
            id: track
            x: 12; y: 34
            width: parent.width - 24; height: 26
            Rectangle {   // trilho
                anchors.fill: parent; radius: height / 2
                color: Qt.alpha(ShellState.fg, 0.14)
            }
            Rectangle {   // nível (branco, com a bolinha no fim)
                height: parent.height; radius: height / 2
                width: Math.max(height, parent.width * sl.v)
                color: ShellState.light ? "#ffffff" : "#f2f2f7"
                Behavior on width { enabled: !drag.pressed; NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                Rectangle {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    anchors.rightMargin: 2
                    width: parent.height - 4; height: width; radius: width / 2
                    color: "#ffffff"
                    border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.1)
                }
            }
            Glyph {
                x: 9; anchors.verticalCenter: parent.verticalCenter
                width: 16
                text: sl.icon
                color: sl.v * track.width > 26 ? "#3a3a3c" : ShellState.textDim
                font.pixelSize: 14
            }
            MouseArea {
                id: drag
                anchors.fill: parent
                anchors.topMargin: -6; anchors.bottomMargin: -6
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                function set(mx) { sl.moved(Math.max(0, Math.min(1, mx / width))) }
                onPressed: m => set(m.x)
                onPositionChanged: m => { if (pressed) set(m.x) }
                onWheel: w => sl.moved(Math.max(0, Math.min(1, sl.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
            }
        }
    }

    // Botão redondo (atalhos e energia). `danger` pede confirmação.
    property string armed: ""
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }
    component RoundButton: Rectangle {
        id: rb
        property string icon
        property string key: ""
        property bool danger: false
        property string tip: ""
        signal activated()
        readonly property bool isArmed: danger && root.armed === key
        implicitWidth: 30; implicitHeight: 30
        radius: ShellState.rSm
        color: isArmed ? Qt.alpha(ShellState.red, 0.2) : rbArea.containsMouse ? Qt.alpha(ShellState.fg, 0.08) : "transparent"
        border.width: isArmed ? 1 : 0
        border.color: Qt.alpha(ShellState.red, 0.6)
        Behavior on color { ColorAnimation { duration: 150 } }
        scale: rbArea.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Glyph { anchors.centerIn: parent; text: rb.icon; color: rb.isArmed ? ShellState.red : rbArea.containsMouse ? ShellState.fg : ShellState.textDim; font.pixelSize: 15 }

        // Nome do botão num balão acima dele, depois de um instante com o mouse
        // em cima; posição limitada às bordas do menu
        Timer { id: tipDelay; interval: 450; onTriggered: tipBox.show = true }
        Rectangle {
            id: tipBox
            property bool show: false
            visible: opacity > 0
            opacity: show ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
            z: 10
            y: -height - 8
            width: tipText.implicitWidth + 20
            height: 26
            radius: ShellState.rSm
            color: ShellState.s3
            border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.08)
            Text {
                id: tipText
                anchors.centerIn: parent
                text: rb.tip
                color: ShellState.fg
                font.family: root.font
                font.pixelSize: 11
            }
        }
        function placeTip() {
            const bx = rb.mapToItem(root, 0, 0).x
            const want = (rb.width - tipBox.width) / 2
            tipBox.x = Math.max(12 - bx, Math.min(root.width - 12 - bx - tipBox.width, want))
        }

        MouseArea {
            id: rbArea
            anchors.fill: parent
            hoverEnabled: true
            onContainsMouseChanged: {
                if (containsMouse && rb.tip !== "") { rb.placeTip(); tipDelay.restart() }
                else { tipDelay.stop(); tipBox.show = false }
            }
            onClicked: {
                if (rb.danger && root.armed !== rb.key) { root.armed = rb.key; disarm.restart(); return }
                root.armed = ""
                rb.activated()
            }
        }
    }

    // ---------- Layout ----------
    ColumnLayout {
        id: content
        x: 16; y: 16
        width: root.qsWidth - 32
        spacing: 10

        // Cabeçalho da edição
        RowLayout {
            Layout.fillWidth: true
            visible: root.editing
            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: I18n.t("Editar controles")
                color: ShellState.fg
                font.family: root.font; font.pixelSize: 16; font.bold: true
            }
            Rectangle {
                implicitWidth: doneText.implicitWidth + 28; implicitHeight: 30; radius: ShellState.rSm
                color: Qt.alpha(ShellState.accent, doneArea.containsMouse ? 0.3 : 0.18)
                border.width: 1; border.color: Qt.alpha(ShellState.accent, 0.5)
                Text { id: doneText; anchors.centerIn: parent; text: I18n.t("Pronto"); color: ShellState.accent; font.family: root.font; font.pixelSize: 12; font.bold: true }
                MouseArea { id: doneArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.editing = false; root.selected = -1 } }
            }
        }
        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            visible: root.editing
            text: root.selected < 0 ? I18n.t("Toque num controle para mover, mudar o tamanho ou remover")
                                    : root.tileLabel(ShellState.qsTiles[root.selected]?.id ?? "")
            color: ShellState.textDim
            font.family: root.font; font.pixelSize: 11
            wrapMode: Text.Wrap
        }

        // ===== Central de Controle do macOS =====
        // Linha 1: conexões (Wi-Fi, Bluetooth, celular) | Foco + dois quadrados
        RowLayout {
            Layout.fillWidth: true
            visible: !root.editing
            spacing: 8
            // Bloco de conexões
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 164
                radius: 22
                color: Qt.alpha(ShellState.fg, 0.08)
                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.06)
                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4
                    Repeater {
                        model: ["wifi", "bluetooth", "phone"]
                        Item {
                            id: conn
                            required property string modelData
                            readonly property bool on: root.tileOn(modelData)
                            width: parent.width; height: 46
                            Rectangle {
                                anchors.fill: parent; radius: 12
                                color: connA.containsMouse ? Qt.alpha(ShellState.fg, 0.06) : "transparent"
                            }
                            Rectangle {
                                id: connDot
                                x: 2; anchors.verticalCenter: parent.verticalCenter
                                width: 32; height: 32; radius: 16
                                color: conn.on ? "#0a84ff" : Qt.alpha(ShellState.fg, connDotA.containsMouse ? 0.2 : 0.13)
                                Behavior on color { ColorAnimation { duration: 180 } }
                                Glyph { anchors.centerIn: parent; text: root.tileIcon(conn.modelData); color: conn.on ? "#ffffff" : ShellState.fg; font.pixelSize: 15 }
                                MouseArea {
                                    id: connDotA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.hasToggle(conn.modelData) ? root.tileToggle(conn.modelData) : root.tileAction(conn.modelData)
                                }
                            }
                            Column {
                                anchors.left: connDot.right; anchors.leftMargin: 9
                                anchors.right: parent.right; anchors.rightMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                                Text { width: parent.width; elide: Text.ElideRight; text: root.tileLabel(conn.modelData); color: ShellState.fg; font.family: root.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                                Text { width: parent.width; elide: Text.ElideRight; text: root.tileSub(conn.modelData); color: ShellState.textFaint; font.family: root.font; font.pixelSize: 10 }
                            }
                            MouseArea {
                                id: connA
                                anchors.fill: parent; anchors.leftMargin: 38
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.tileAction(conn.modelData)
                            }
                        }
                    }
                }
            }
            // Foco (Não perturbe) e dois quadrados
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: 8
                Rectangle {
                    id: focusMod
                    readonly property bool on: ShellState.dnd || Focus.active
                    Layout.fillWidth: true
                    implicitHeight: 78
                    radius: 22
                    color: Qt.alpha(ShellState.fg, focusA.containsMouse ? 0.13 : 0.08)
                    border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.06)
                    Rectangle {
                        id: focusDot
                        x: 12; anchors.verticalCenter: parent.verticalCenter
                        width: 32; height: 32; radius: 16
                        color: focusMod.on ? "#5e5ce6" : Qt.alpha(ShellState.fg, 0.13)
                        Behavior on color { ColorAnimation { duration: 180 } }
                        Glyph { anchors.centerIn: parent; text: "󰽥"; color: focusMod.on ? "#ffffff" : ShellState.fg; font.pixelSize: 15 }
                    }
                    Column {
                        anchors.left: focusDot.right; anchors.leftMargin: 9
                        anchors.right: parent.right; anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        Text { width: parent.width; elide: Text.ElideRight; text: Focus.active ? Focus.name : I18n.t("Foco"); color: ShellState.fg; font.family: root.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                        Text { width: parent.width; elide: Text.ElideRight; text: ShellState.dnd ? I18n.t("Não perturbe") : Focus.active ? I18n.t("Ligado") : I18n.t("Desligado"); color: ShellState.textFaint; font.family: root.font; font.pixelSize: 10 }
                    }
                    MouseArea {
                        id: focusA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        // clique: Não perturbe; botão direito: troca o modo de foco
                        onClicked: m => m.button === Qt.RightButton ? Focus.cycle() : (ShellState.dnd = !ShellState.dnd)
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: ["dark", "caffeine"]
                        Rectangle {
                            id: sq
                            required property string modelData
                            readonly property bool on: root.tileOn(modelData)
                            Layout.fillWidth: true
                            implicitHeight: 78
                            radius: 22
                            color: Qt.alpha(ShellState.fg, sqA.containsMouse ? 0.13 : 0.08)
                            border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.06)
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 12
                                width: 32; height: 32; radius: 16
                                color: sq.on ? "#0a84ff" : Qt.alpha(ShellState.fg, 0.13)
                                Behavior on color { ColorAnimation { duration: 180 } }
                                Glyph { anchors.centerIn: parent; text: root.tileIcon(sq.modelData); color: sq.on ? "#ffffff" : ShellState.fg; font.pixelSize: 15 }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 50
                                width: parent.width - 10
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: root.tileLabel(sq.modelData)
                                color: ShellState.fg; font.family: root.font; font.pixelSize: 10
                            }
                            MouseArea { id: sqA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.tileAction(sq.modelData) }
                        }
                    }
                }
            }
        }

        // Volume e brilho
        Slider {
            visible: !root.editing
            title: I18n.t("Tela")
            icon: "󰃠"
            value: root.brightness
            onMoved: v => { root.brightness = Math.max(0.05, v); brightApply.restart() }
        }
        Slider {
            visible: !root.editing
            title: I18n.t("Som")
            icon: root.sink?.audio?.muted ? "󰝟" : "󰕾"
            value: root.sink?.audio?.volume ?? 0
            onMoved: v => { if (root.sink?.audio) { root.sink.audio.muted = false; root.sink.audio.volume = v } }
        }

        // Tocando agora (como o módulo de música do macOS)
        Rectangle {
            visible: !root.editing && !!Media.player && (Media.player.trackTitle ?? "") !== ""
            Layout.fillWidth: true
            implicitHeight: 72
            radius: 22
            color: Qt.alpha(ShellState.fg, 0.08)
            border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.06)
            ClippingRectangle {
                id: npArt
                x: 12; anchors.verticalCenter: parent.verticalCenter
                width: 48; height: 48; radius: 10
                color: Qt.alpha(ShellState.fg, 0.1)
                Image { anchors.fill: parent; source: Media.artOf(Media.player); fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(96, 96); asynchronous: true }
                Glyph { anchors.centerIn: parent; visible: !Media.hasArt; text: "󰝚"; color: ShellState.textDim; font.pixelSize: 20 }
            }
            Column {
                anchors.left: npArt.right; anchors.leftMargin: 10
                anchors.right: npBtns.left; anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                Text { width: parent.width; elide: Text.ElideRight; text: Media.player?.trackTitle ?? ""; color: ShellState.fg; font.family: root.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                Text { width: parent.width; elide: Text.ElideRight; text: Media.player?.trackArtist ?? ""; color: ShellState.textFaint; font.family: root.font; font.pixelSize: 11 }
            }
            Row {
                id: npBtns
                anchors.right: parent.right; anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Repeater {
                    model: [{ g: "󰒮", f: () => Media.player?.previous() }, { g: Media.playing ? "󰏤" : "󰐊", f: () => Media.player?.togglePlaying() }, { g: "󰒭", f: () => Media.player?.next() }]
                    Rectangle {
                        required property var modelData
                        width: 30; height: 30; radius: 15
                        color: npA.containsMouse ? Qt.alpha(ShellState.fg, 0.1) : "transparent"
                        Glyph { anchors.centerIn: parent; text: parent.modelData.g; color: ShellState.fg; font.pixelSize: 17 }
                        MouseArea { id: npA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.modelData.f() }
                    }
                }
            }
        }

        // Pendrives e HDs externos (services/Usb): abrir, ejetar, destrancar
        ColumnLayout {
            visible: !root.editing && Usb.volumes.length > 0
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                model: Usb.volumes
                ColumnLayout {
                    id: usbRow
                    required property var modelData
                    readonly property bool asking: Usb.needPassword === modelData.id
                    readonly property bool working: Usb.busy === modelData.id
                    Layout.fillWidth: true
                    spacing: 6
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 46
                        radius: ShellState.rMd
                        color: ShellState.s2
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 6
                            spacing: 10
                            Text { text: usbRow.modelData.encrypted && !usbRow.modelData.mounted ? "󰯄" : "󰕓"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: Usb.label(usbRow.modelData); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true }
                                Text {
                                    Layout.fillWidth: true; elide: Text.ElideRight
                                    text: usbRow.working ? I18n.t("Aguarde…")
                                        : usbRow.modelData.mounted && usbRow.modelData.free > 0 ? I18n.t("%1 livres de %2").arg(Usb.fmt(usbRow.modelData.free)).arg(Usb.fmt(usbRow.modelData.size))
                                        : usbRow.modelData.encrypted ? I18n.t("Criptografado") + (usbRow.modelData.size ? " · " + Usb.fmt(usbRow.modelData.size) : "")
                                        : Usb.fmt(usbRow.modelData.size)
                                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11
                                }
                            }
                            UsbBtn { glyph: "󰉋"; tip: I18n.t("Abrir"); onActivated: { Usb.open(usbRow.modelData.id); if (!usbRow.modelData.encrypted || usbRow.modelData.mounted) root.closeRequested() } }
                            UsbBtn { visible: usbRow.modelData.canEject; glyph: "󰕔"; tip: I18n.t("Ejetar"); onActivated: Usb.eject(usbRow.modelData.id) }
                        }
                    }
                    // Senha do pendrive criptografado
                    Rectangle {
                        visible: usbRow.asking
                        Layout.fillWidth: true
                        implicitHeight: 40
                        radius: ShellState.rMd
                        color: ShellState.s2
                        border.width: 1; border.color: ShellState.accent
                        TextInput {
                            id: usbPass
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: TextInput.Password
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                            onVisibleChanged: if (visible) { text = ""; forceActiveFocus() }
                            onAccepted: { Usb.mount(usbRow.modelData.id, text); text = "" }
                            Keys.onEscapePressed: Usb.needPassword = ""
                            Text { anchors.verticalCenter: parent.verticalCenter; visible: !usbPass.text; text: I18n.t("Senha do pendrive · Enter"); color: ShellState.textFaint; font: usbPass.font }
                        }
                    }
                }
            }
            Text {
                visible: Usb.error !== ""
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                text: Usb.error
                color: ShellState.red; font.family: ShellState.uiFont; font.pixelSize: 12
            }
        }

        // Botões (4 colunas: grande ocupa 2, pequeno 1)
        GridLayout {
            Layout.fillWidth: true
            columns: 4
            columnSpacing: 8
            rowSpacing: 8
            uniformCellWidths: true
            Repeater {
                // fora da edição: os controles que não estão nos blocos fixos, em quadrados
                model: root.editing ? ShellState.qsTiles : ShellState.qsTiles.filter(t => !root.ccFixed.includes(t.id))
                Tile {
                    required property var modelData
                    required property int index
                    tid: modelData.id
                    big: root.editing ? modelData.big : false
                    isSelected: root.editing && root.selected === index
                    onPressed: {
                        if (root.editing) root.selected = root.selected === index ? -1 : index
                        else root.tileAction(tid)
                    }
                }
            }
        }

        // Ferramentas da edição: mover, tamanho, remover
        RowLayout {
            Layout.fillWidth: true
            visible: root.editing && root.selected >= 0
            spacing: 8
            RoundButton { tip: I18n.t("Mover para trás"); icon: "󰅁"; onActivated: root.moveSelected(-1) }
            RoundButton { tip: I18n.t("Mover para frente"); icon: "󰅂"; onActivated: root.moveSelected(1) }
            Item { Layout.fillWidth: true }
            Rectangle {
                implicitWidth: sizeRow.implicitWidth + 24; implicitHeight: 32; radius: ShellState.rSm
                color: Qt.alpha(ShellState.fg, sizeArea.containsMouse ? 0.08 : 0.035)
                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
                Row {
                    id: sizeRow; anchors.centerIn: parent; spacing: 6
                    Glyph { text: "󰊓"; color: ShellState.fg; font.pixelSize: 16; anchors.verticalCenter: parent.verticalCenter }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (ShellState.qsTiles[root.selected]?.big ?? true) ? I18n.t("Diminuir") : I18n.t("Aumentar")
                        color: ShellState.fg; font.family: root.font; font.pixelSize: 12; font.bold: true
                    }
                }
                MouseArea { id: sizeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.resizeSelected() }
            }
            RoundButton { tip: I18n.t("Remover"); icon: "󰍶"; onActivated: root.removeSelected() }
        }

        // Botões que podem ser adicionados
        Text {
            Layout.leftMargin: 4
            Layout.topMargin: 6
            visible: root.editing
            text: root.availableTiles.length ? I18n.t("Toque para adicionar") : I18n.t("Todos os controles já estão no menu")
            color: ShellState.textDim
            font.family: root.font; font.pixelSize: 12
        }
        GridLayout {
            Layout.fillWidth: true
            visible: root.editing && root.availableTiles.length > 0
            columns: 4
            columnSpacing: 6
            rowSpacing: 6
            uniformCellWidths: true
            Repeater {
                model: root.availableTiles
                Tile {
                    required property string modelData
                    tid: modelData
                    big: false
                    adding: true
                    onPressed: root.addTile(tid)
                }
            }
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: root.editing
            text: I18n.t("<u>Restaurar padrão</u>")
            textFormat: Text.StyledText
            color: ShellState.textFaint
            font.family: root.font; font.pixelSize: 11
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { ShellState.saveTiles(ShellState.defaultTiles); root.selected = -1 } }
        }

        // Rodapé: você (inicial, nome e tempo ligado) e os atalhos; o botão de
        // energia troca o rodapé pelas opções de energia, com nome. Sair,
        // reiniciar e desligar pedem um segundo clique.
        Item {
            Layout.fillWidth: true
            Layout.topMargin: 4
            implicitHeight: 40
            visible: !root.editing
            clip: true

            Rectangle {   // fio separando dos botões
                width: parent.width; height: 1
                color: Qt.alpha(ShellState.fg, 0.07)
            }

            // Você + atalhos
            RowLayout {
                id: footMain
                width: parent.width
                y: root.powerMenu ? -parent.height : 6
                opacity: root.powerMenu ? 0 : 1
                Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 180 } }
                spacing: 4

                Rectangle {   // inicial num orbezinho
                    implicitWidth: 28; implicitHeight: 28; radius: 14
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.tint(ShellState.s4, Qt.alpha(ShellState.accent, 0.35)) }
                        GradientStop { position: 1; color: Qt.tint(ShellState.s1, Qt.alpha(ShellState.accent, 0.15)) }
                    }
                    border.width: 1; border.color: Qt.alpha(ShellState.accent, 0.35)
                    Text {
                        anchors.centerIn: parent
                        text: root.userName.charAt(0).toUpperCase()
                        color: ShellState.fg
                        font.family: root.font; font.pixelSize: 13; font.weight: Font.DemiBold
                    }
                }
                Column {
                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    spacing: 0
                    Text { text: root.userName; color: ShellState.fg; font.family: root.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                    Text { text: root.uptimeText; color: ShellState.textFaint; font.family: root.font; font.pixelSize: 10 }
                }
                RoundButton { tip: I18n.t("Editar controles"); icon: "󰏫"; onActivated: { root.editing = true; root.selected = -1 } }
                RoundButton { tip: I18n.t("Configurações"); icon: "󰒓"; onActivated: root.runAfterClose("qs ipc call settings open") }
                RoundButton { tip: I18n.t("Print de uma área"); icon: "󰹑"; onActivated: root.runAfterClose(root.scripts + "screenshot.sh area") }
                Rectangle {   // energia
                    implicitWidth: 30; implicitHeight: 30; radius: 15
                    color: Qt.alpha(ShellState.red, pwArea.containsMouse ? 0.22 : 0.1)
                    border.width: 1; border.color: Qt.alpha(ShellState.red, pwArea.containsMouse ? 0.6 : 0.3)
                    Behavior on color { ColorAnimation { duration: 150 } }
                    scale: pwArea.pressed ? 0.92 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Glyph { anchors.centerIn: parent; text: "󰐥"; color: ShellState.red; font.pixelSize: 15 }
                    MouseArea { id: pwArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.armed = ""; root.powerMenu = true } }
                }
            }

            // Opções de energia
            RowLayout {
                width: parent.width
                y: root.powerMenu ? 6 : parent.height
                opacity: root.powerMenu ? 1 : 0
                visible: opacity > 0
                Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 180 } }
                spacing: 4
                Repeater {
                    model: [
                        { k: "lock", g: "󰌾", t: I18n.t("Bloquear"), danger: false, cmd: "lock" },
                        { k: "suspend", g: "󰤄", t: I18n.t("Suspender"), danger: false, cmd: "suspend" },
                        { k: "logout", g: "󰍃", t: I18n.t("Sair"), danger: true, cmd: "logout" },
                        { k: "reboot", g: "󰜉", t: I18n.t("Reiniciar"), danger: true, cmd: "reboot" },
                        { k: "poweroff", g: "󰐥", t: I18n.t("Desligar"), danger: true, cmd: "poweroff" }
                    ]
                    Rectangle {
                        id: pchip
                        required property var modelData
                        readonly property bool isArmed: root.armed === modelData.k
                        Layout.fillWidth: true
                        implicitHeight: 30; radius: 15
                        color: isArmed ? Qt.alpha(ShellState.red, 0.22) : Qt.alpha(ShellState.fg, pcArea.containsMouse ? 0.09 : 0.04)
                        border.width: 1
                        border.color: isArmed ? Qt.alpha(ShellState.red, 0.6) : Qt.alpha(ShellState.fg, 0.07)
                        Behavior on color { ColorAnimation { duration: 150 } }
                        scale: pcArea.pressed ? 0.94 : 1
                        Behavior on scale { NumberAnimation { duration: 120 } }
                        Glyph {
                            anchors.centerIn: parent
                            text: pchip.modelData.g
                            font.pixelSize: 15
                            color: pchip.isArmed || (pchip.modelData.danger && pcArea.containsMouse) ? ShellState.red
                                 : pcArea.containsMouse ? ShellState.fg : ShellState.textDim
                        }
                        // Nome num balão (o rodapé é estreito para texto em todos)
                        Rectangle {
                            visible: pcArea.containsMouse
                            z: 10
                            y: -height - 6
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: pcTip.implicitWidth + 18; height: 24; radius: 12
                            color: ShellState.s3
                            border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.08)
                            Text { id: pcTip; anchors.centerIn: parent; text: pchip.modelData.t; color: ShellState.fg; font.family: root.font; font.pixelSize: 11 }
                        }
                        MouseArea {
                            id: pcArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const m = pchip.modelData
                                if (m.danger && root.armed !== m.k) { root.armed = m.k; disarm.restart(); return }
                                root.armed = ""
                                root.power(m.cmd)
                            }
                        }
                    }
                }
                Rectangle {   // voltar
                    implicitWidth: 30; implicitHeight: 30; radius: 15
                    color: Qt.alpha(ShellState.fg, bkArea.containsMouse ? 0.09 : 0)
                    Glyph { anchors.centerIn: parent; text: "󰅖"; color: ShellState.textDim; font.pixelSize: 14 }
                    MouseArea { id: bkArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.armed = ""; root.powerMenu = false } }
                }
            }
        }

        // Dica quando um botão perigoso está armado
        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: root.armed !== ""
            text: I18n.t("Clique de novo para ") + ({ logout: I18n.t("sair"), reboot: I18n.t("reiniciar"), poweroff: I18n.t("desligar") })[root.armed]
            color: ShellState.red
            font.family: root.font; font.pixelSize: 11
        }

    }

    // ---------- Notificações (coluna da direita) ----------
    Rectangle {
        visible: root.showNotifs
        x: root.qsWidth; y: 20
        width: 1; height: root.height - 40
        color: Qt.alpha(ShellState.fg, 0.07)
    }
    NotificationCenter {
        id: notifCenter
        visible: root.showNotifs
        x: root.qsWidth + 17; y: 16
        width: root.notifWidth - 16
        embedded: true
        // A lista acompanha a altura dos botões (e nunca passa da altura do monitor)
        maxListHeight: Math.max(220, Math.min(content.implicitHeight - 70, root.maxHeight - 140))
        active: root.active
        onCloseRequested: root.closeRequested()
    }
}
