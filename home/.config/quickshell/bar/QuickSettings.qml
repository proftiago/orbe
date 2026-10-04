// Menu rápido no estilo do Android (clique esquerdo na bolinha de status).
// Volume/brilho, botões de liga/desliga, atalhos e energia à esquerda; as
// notificações numa coluna à direita. (A mídia tem a bolinha própria à
// esquerda da ilha.)
// O lápis entra no modo de edição: escolher quais botões aparecem, a ordem e
// o tamanho (grande = 2 colunas com texto; pequeno = 1 coluna só com ícone).
// Wi-Fi e Bluetooth abrem os menus deles (openWifi / openBluetooth).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import "../services"

Rectangle {
    id: root
    signal closeRequested()
    signal openWifi()
    signal openBluetooth()
    property bool active: false        // menu aberto: atualiza os estados

    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string scripts: Quickshell.env("HOME") + "/.config/hypr/scripts/"

    // Botões à esquerda (360) e notificações à direita (some ao editar os botões)
    readonly property int qsWidth: 340
    readonly property int notifWidth: 300
    readonly property bool showNotifs: !root.editing
    width: qsWidth + (showNotifs ? notifWidth + 17 : 0)
    implicitHeight: Math.max(content.implicitHeight, showNotifs ? notifCenter.implicitHeight : 0) + 32
    property real maxHeight: 10000   // altura máxima no monitor (vem da barra)
    radius: ShellState.panelRadius
    color: ShellState.panel

    function run(cmd) { Quickshell.execDetached(["sh", "-c", cmd]) }
    // Fecha o menu antes de rodar (para prints e apps não pegarem o menu)
    function runAfterClose(cmd) { closeRequested(); run("sleep 0.35; " + cmd) }
    function runAfterCloseFn(fn) { closeRequested(); fn() }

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
        if (active) { readBrightness(); armed = "" }
        else { editing = false; selected = -1 }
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
                                  + I18n.t("toque para tocar")
        case "battery":    return !Laptop.supported ? I18n.t("Indisponível") : !Laptop.writable ? I18n.t("Falta liberar (instalador)") : Laptop.label(Laptop.mode)
        case "updates":    return Updates.updating ? I18n.t("Atualizando…") : Updates.checking ? I18n.t("Conferindo…")
                                : Updates.count < 0 ? I18n.t("Toque para conferir") : Updates.count === 0 ? I18n.t("Sistema em dia")
                                : Updates.count + " " + I18n.t("disponíveis")
        case "airplane":   return airplaneOn ? I18n.t("Ligado") : I18n.t("Desligado")
        case "dark":       return darkOn ? I18n.t("Ligado") : I18n.t("Desligado")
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
        case "dark":      return darkOn
        case "sound":     return sink?.audio?.muted ?? false
        case "chimes":    return ShellState.sounds
        case "record":    return Recorder.recording
        case "private":   return ScreenShare.active
        case "noise":     return Noise.on
        case "display":   return Display.mirror
        }
        return false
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
            // Sem celular: abre o pareamento; perto: toca para achar
            if (!Devices.phone) runAfterCloseFn(() => Devices.openPairing())
            else if (Devices.connected) Devices.ring()
            else Devices.refresh()
            break
        case "updates":
            if (Updates.count > 0) runAfterCloseFn(() => Updates.run())
            else Updates.check()
            break
        case "airplane":
            airplaneOn = !airplaneOn
            run("rfkill " + (airplaneOn ? "block" : "unblock") + " all"); repoll.restart(); break
        case "dark":
            // Esquema de cores (apps libadwaita/GTK4) + tema GTK3 claro/escuro
            darkOn = !darkOn
            run(darkOn ? "gsettings set org.gnome.desktop.interface color-scheme prefer-dark; gsettings set org.gnome.desktop.interface gtk-theme adw-gtk3-dark"
                       : "gsettings set org.gnome.desktop.interface color-scheme default; gsettings set org.gnome.desktop.interface gtk-theme adw-gtk3")
            break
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
    component Tile: Rectangle {
        id: tile
        property string tid
        property bool big: true
        property bool isSelected: false
        property bool adding: false        // na lista "adicionar": mostra um "+"
        signal pressed()
        readonly property bool on: root.tileOn(tid)
        Layout.columnSpan: big ? 2 : 1
        Layout.fillWidth: true
        implicitHeight: 48
        radius: 16
        color: on && !adding ? ShellState.accent : area.containsMouse ? ShellState.s3 : ShellState.s2
        border.width: isSelected ? 2 : 0
        border.color: "#ffffff"
        Behavior on color { ColorAnimation { duration: 160 } }
        scale: area.pressed ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }

        Glyph {
            id: tIcon
            x: tile.big ? 12 : (tile.width - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            font.pixelSize: 17
            text: root.tileIcon(tile.tid)
            color: tile.on && !tile.adding ? ShellState.onAccent : "#ffffff"
        }
        Column {
            visible: tile.big
            anchors.left: tIcon.right; anchors.leftMargin: 9
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            Text {
                width: parent.width; elide: Text.ElideRight
                text: root.tileLabel(tile.tid)
                color: tile.on && !tile.adding ? ShellState.onAccent : ShellState.fg
                font.family: root.font; font.pixelSize: 12; font.bold: true
            }
            Text {
                width: parent.width; elide: Text.ElideRight
                visible: text !== ""
                text: root.tileSub(tile.tid)
                color: tile.on && !tile.adding ? Qt.rgba(ShellState.onAccent.r, ShellState.onAccent.g, ShellState.onAccent.b, 0.6) : ShellState.textDim
                font.family: root.font; font.pixelSize: 10
            }
        }
        // "+" nos que podem ser adicionados
        Rectangle {
            visible: tile.adding
            anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 5
            width: 18; height: 18; radius: 9
            color: ShellState.accent
            Glyph { anchors.centerIn: parent; text: "󰐕"; color: ShellState.onAccent; font.pixelSize: 12 }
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
            width: tTipText.implicitWidth + 20; height: 26; radius: 13
            color: ShellState.s4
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

    // Controle deslizante grosso com o ícone dentro (estilo Android)
    component Slider: Rectangle {
        id: sl
        property real value: 0
        property string icon
        signal moved(real v)
        Layout.fillWidth: true
        implicitHeight: 34
        radius: 17
        color: ShellState.s2
        clip: true

        Rectangle {
            width: Math.max(sl.height, sl.width * Math.max(0, Math.min(1, sl.value)))
            height: sl.height
            radius: sl.radius
            color: ShellState.accent
            Behavior on width { enabled: !drag.pressed; NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
        }
        Glyph {
            x: 9; anchors.verticalCenter: parent.verticalCenter
            width: 18
            text: sl.icon
            color: ShellState.onAccent
            font.pixelSize: 15
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            preventStealing: true
            function set(mx) { sl.moved(Math.max(0, Math.min(1, mx / width))) }
            onPressed: m => set(m.x)
            onPositionChanged: m => { if (pressed) set(m.x) }
            onWheel: w => sl.moved(Math.max(0, Math.min(1, sl.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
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
        radius: 15
        color: isArmed ? ShellState.red : rbArea.containsMouse ? ShellState.s3 : ShellState.s2
        Behavior on color { ColorAnimation { duration: 150 } }
        scale: rbArea.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Glyph { anchors.centerIn: parent; text: rb.icon; color: "#ffffff"; font.pixelSize: 15 }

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
            radius: 13
            color: ShellState.s4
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
                implicitWidth: doneText.implicitWidth + 28; implicitHeight: 32; radius: 16
                color: doneArea.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent
                Text { id: doneText; anchors.centerIn: parent; text: I18n.t("Pronto"); color: ShellState.onAccent; font.family: root.font; font.pixelSize: 12; font.bold: true }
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

        // Volume e brilho
        Slider {
            visible: !root.editing
            icon: root.sink?.audio?.muted ? "󰝟" : "󰕾"
            value: root.sink?.audio?.volume ?? 0
            onMoved: v => { if (root.sink?.audio) { root.sink.audio.muted = false; root.sink.audio.volume = v } }
        }
        Slider {
            visible: !root.editing
            icon: "󰃠"
            value: root.brightness
            onMoved: v => { root.brightness = Math.max(0.05, v); brightApply.restart() }
        }

        // Botões (4 colunas: grande ocupa 2, pequeno 1)
        GridLayout {
            Layout.fillWidth: true
            columns: 4
            columnSpacing: 6
            rowSpacing: 6
            uniformCellWidths: true
            Repeater {
                model: ShellState.qsTiles
                Tile {
                    required property var modelData
                    required property int index
                    tid: modelData.id
                    big: modelData.big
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
                implicitWidth: sizeRow.implicitWidth + 24; implicitHeight: 36; radius: 18
                color: sizeArea.containsMouse ? ShellState.s3 : ShellState.s2
                Row {
                    id: sizeRow; anchors.centerIn: parent; spacing: 6
                    Glyph { text: "󰊓"; color: "#ffffff"; font.pixelSize: 16; anchors.verticalCenter: parent.verticalCenter }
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

        // Lápis | atalhos | energia (desligar, reiniciar e sair pedem um segundo clique)
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            visible: !root.editing
            spacing: 0

            RoundButton { tip: I18n.t("Editar controles"); icon: "󰏫"; onActivated: { root.editing = true; root.selected = -1 } }
            Item { Layout.fillWidth: true }
            RoundButton { tip: I18n.t("Configurações"); icon: "󰒓"; onActivated: root.runAfterClose("qs ipc call settings open") }
            Item { Layout.fillWidth: true }
            RoundButton { tip: I18n.t("Print de uma área"); icon: "󰹑"; onActivated: root.runAfterClose(root.scripts + "screenshot.sh area") }
            Item { Layout.fillWidth: true }
            Item { Layout.fillWidth: true }
            Rectangle { implicitWidth: 1; implicitHeight: 20; color: ShellState.s4 }
            Item { Layout.fillWidth: true }
            RoundButton { tip: I18n.t("Bloquear"); icon: "󰌾"; onActivated: root.runAfterClose("loginctl lock-session") }
            Item { Layout.fillWidth: true }
            RoundButton { tip: I18n.t("Suspender"); icon: "󰤄"; onActivated: root.runAfterClose("systemctl suspend") }
            Item { Layout.fillWidth: true }
            RoundButton { tip: I18n.t("Sair"); icon: "󰍃"; key: "logout"; danger: true; onActivated: root.run("hyprctl dispatch 'hl.dsp.exit()'") }
            Item { Layout.fillWidth: true }
            RoundButton { tip: I18n.t("Reiniciar"); icon: "󰜉"; key: "reboot"; danger: true; onActivated: root.run("systemctl reboot") }
            Item { Layout.fillWidth: true }
            RoundButton { tip: I18n.t("Desligar"); icon: "󰐥"; key: "poweroff"; danger: true; onActivated: root.run("systemctl poweroff") }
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
        color: ShellState.s2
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
