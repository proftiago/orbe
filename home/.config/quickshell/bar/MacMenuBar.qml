// Barra de menu do estilo Mac (ShellState.mac): faixa fina de ponta a ponta no
// topo. Esquerda: logo do Orbe (menu do sistema) e o nome do app em foco.
// Direita: o que está ao vivo (timer, gravação, música), Wi-Fi, bateria,
// volume, a central de controle (menu rápido) e a data/hora (calendário).
// Os painéis continuam os da ilha (Bar.qml): este arquivo só pede para abrir.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire
import "../services"

Rectangle {
    id: mb
    required property var bar             // a Bar.qml dona desta barra
    color: Qt.alpha(ShellState.bg, 0.78)
    readonly property color ink: ShellState.fg
    readonly property int fs: 13

    GlassRim { anchors.fill: parent; strength: 0.5 }
    // Linha fina embaixo, como no macOS
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(ShellState.fg, 0.06) }

    // ---- Esquerda: logo + app em foco ----
    Row {
        id: left
        anchors.left: parent.left; anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        MenuButton {
            id: logoBtn
            active: logoMenu.visible
            onClicked: logoMenu.visible = !logoMenu.visible
            Item {
                width: 18; height: 18
                anchors.verticalCenter: parent.verticalCenter
                Image {
                    id: logo
                    anchors.fill: parent
                    source: "file://" + Quickshell.env("HOME") + "/.local/share/orbe/logo.svg"
                    sourceSize: Qt.size(36, 36)
                    visible: false
                }
                MultiEffect { anchors.fill: parent; source: logo; colorization: 1; colorizationColor: mb.ink }
            }
        }
        MenuButton {
            visible: appName.text !== ""
            onClicked: ShellState.launch(["qs", "-c", Quickshell.env("HOME") + "/.config/quickshell", "ipc", "call", "overview", "toggle"])
            Text {
                id: appName
                anchors.verticalCenter: parent.verticalCenter
                readonly property var win: Hyprland.activeToplevel
                readonly property string cls: win?.lastIpcObject?.class ?? ""
                text: !win ? "" : cls === "org.quickshell" ? (win.title || "Orbe")
                    : (DesktopEntries.heuristicLookup(cls)?.name ?? (win.title || cls))
                color: mb.ink
                font.family: ShellState.uiFont; font.pixelSize: mb.fs; font.weight: Font.Bold
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 260)
            }
        }
    }

    // Menu Janela (ao lado do nome do app)
    MenuButton {
        id: winBtn
        anchors.left: left.right
        visible: !!Hyprland.activeToplevel
        active: winMenu.visible
        onClicked: winMenu.visible = !winMenu.visible
        Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Janela"); color: mb.ink; font.family: ShellState.uiFont; font.pixelSize: mb.fs }
    }

    // ---- Direita ----
    Row {
        id: right
        anchors.right: parent.right; anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        // Ao vivo: timer, gravação, cronômetro, pomodoro
        MenuButton {
            visible: Island.timerActive || Recorder.recording || Island.swActive || Focus.mode === "pomodoro"
            onClicked: Recorder.recording ? Recorder.stop() : mb.bar.open = true
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Recorder.recording ? "󰑊 " + Island.fmt(Recorder.elapsed)
                    : Island.timerActive ? "󰔟 " + Island.fmt(Island.timerLeft + 999)
                    : Focus.mode === "pomodoro" ? "󱎫 " + Island.fmt(Focus.pomoLeft + 999)
                    : "󰔛 " + Island.fmt(Island.swElapsed)
                color: Recorder.recording ? "#ff453a" : mb.ink
                font.family: ShellState.uiFont; font.pixelSize: mb.fs
            }
        }
        // Música tocando: barrinhas (clique abre o player)
        MenuButton {
            visible: Music.playing
            active: mb.bar.mediaOpen
            onClicked: mb.bar.mediaOpen = !mb.bar.mediaOpen
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2; height: 12
                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        anchors.bottom: parent.bottom
                        width: 3; radius: 1.5
                        height: 3 + 9 * (Music.levels[index] ?? 0)
                        color: mb.ink
                        Behavior on height { NumberAnimation { duration: 90 } }
                    }
                }
            }
        }
        MenuButton {
            visible: Focus.active && Focus.mode !== "pomodoro"
            onClicked: mb.bar.qsOpen = !mb.bar.qsOpen
            Glyph { text: Focus.glyph }
        }
        // Wi-Fi (clique: menu de Wi-Fi)
        MenuButton {
            active: mb.bar.wifiOpen
            onClicked: mb.bar.wifiOpen = !mb.bar.wifiOpen
            Glyph { text: !net.online ? "󰤮" : net.signal > 66 ? "󰤨" : net.signal > 33 ? "󰤥" : "󰤟" }
        }
        // Bateria: ícone + porcentagem
        MenuButton {
            visible: bat.has
            onClicked: mb.bar.qsOpen = !mb.bar.qsOpen
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(bat.level * 100) + "%"
                    color: mb.ink; font.family: ShellState.uiFont; font.pixelSize: mb.fs - 1
                }
                Glyph {
                    text: bat.plugged ? "󰂄" : bat.level > 0.9 ? "󰁹" : bat.level > 0.7 ? "󰂁" : bat.level > 0.5 ? "󰁿"
                        : bat.level > 0.3 ? "󰁽" : bat.level > 0.15 ? "󰁻" : "󰂃"
                    color: !bat.plugged && bat.level <= 0.2 ? "#ff453a" : mb.ink
                }
            }
        }
        // Volume (roda do mouse ajusta, clique muta)
        MenuButton {
            id: volBtn
            readonly property var sink: Pipewire.defaultAudioSink
            readonly property bool muted: sink?.audio?.muted ?? true
            readonly property int vol: Math.round((sink?.audio?.volume ?? 0) * 100)
            PwObjectTracker { objects: [ volBtn.sink ] }
            onClicked: if (sink?.audio) sink.audio.muted = !sink.audio.muted
            onWheel: w => { if (sink?.audio) sink.audio.volume = Math.max(0, Math.min(1, sink.audio.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05))) }
            Glyph { text: volBtn.muted ? "󰝟" : volBtn.vol > 60 ? "󰕾" : volBtn.vol > 20 ? "󰖀" : "󰕿" }
        }
        // Central de controle (menu rápido) e notificações
        MenuButton {
            active: mb.bar.qsOpen || mb.bar.btOpen
            onClicked: mb.bar.qsOpen = !mb.bar.qsOpen
            Glyph { text: "󰔡" }
            Rectangle {
                visible: Notifs.count > 0
                x: 13; y: 3
                width: 6; height: 6; radius: 3
                color: ShellState.mono ? ShellState.fg : ShellState.accent
            }
        }
        // Data e hora (calendário)
        MenuButton {
            active: mb.bar.centerOpen
            onClicked: mb.bar.centerOpen = !mb.bar.centerOpen
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    const d = clock.date
                    return d.toLocaleDateString(I18n.locale, "ddd d MMM").replace(/\./g, "") + "   "
                         + d.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
                }
                color: mb.ink
                font.family: ShellState.uiFont; font.pixelSize: mb.fs; font.weight: Font.Medium
            }
        }
    }

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // Wi-Fi (nmcli a cada 5 s, como a bolinha de status)
    QtObject {
        id: net
        property bool online: false
        property int signal: 0
    }
    Process {
        id: netProc
        command: ["sh", "-c",
            "nmcli -t -f TYPE,STATE dev | grep -qE '^(wifi|ethernet):connected' && echo on || echo off; " +
            "nmcli -t -f IN-USE,SIGNAL dev wifi list --rescan no 2>/dev/null | grep '^\\*' | cut -d: -f2"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                net.online = lines[0] === "on"
                net.signal = lines[1] ? parseInt(lines[1]) : (net.online ? 100 : 0)
            }
        }
    }
    Timer { interval: 5000; running: true; repeat: true; triggeredOnStart: true; onTriggered: netProc.running = true }

    QtObject {
        id: bat
        readonly property var dev: UPower.displayDevice
        readonly property bool has: dev?.isLaptopBattery ?? false
        readonly property real level: dev?.percentage ?? 0
        readonly property bool plugged: !UPower.onBattery
    }

    // ---- Menu do logo (menu do sistema) ----
    PopupWindow {
        id: logoMenu
        anchor.window: mb.bar
        anchor.rect.x: logoBtn.mapToItem(mb.bar.contentItem, 0, 0).x
        anchor.rect.y: mb.height + 4
        implicitWidth: 250
        implicitHeight: menuCol.implicitHeight + 12
        color: "transparent"
        visible: false
        HyprlandFocusGrab { windows: [logoMenu]; active: logoMenu.visible; onCleared: logoMenu.visible = false }
        Rectangle {
            anchors.fill: parent
            radius: 12
            color: ShellState.panel
            border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.08)
            Column {
                id: menuCol
                x: 6; y: 6
                width: parent.width - 12
                Item_ { text: I18n.t("Sobre este Orbe"); onClicked: mb.ipc(["settings", "openPage", "about"]) }
                Sep_ {}
                Item_ { text: I18n.t("Configurações…"); onClicked: mb.ipc(["settings", "open"]) }
                Item_ { text: I18n.t("Launchpad"); onClicked: mb.ipc(["launchpad", "toggle"]) }
                Item_ { text: I18n.t("Loja de apps…"); onClicked: mb.ipc(["store", "toggle"]) }
                Sep_ {}
                Item_ { text: I18n.t("Forçar encerrar o app"); enabled: !!Hyprland.activeToplevel; onClicked: Hyprland.dispatch("hl.dsp.window.close()") }
                Sep_ {}
                Item_ { text: I18n.t("Repousar"); onClicked: Quickshell.execDetached(["systemctl", "suspend"]) }
                Item_ { text: I18n.t("Reiniciar…"); onClicked: mb.bar.powerOpen = true }
                Item_ { text: I18n.t("Desligar…"); onClicked: mb.bar.powerOpen = true }
                Sep_ {}
                Item_ { text: I18n.t("Bloquear tela"); onClicked: Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/lock-screen"]) }
            }
        }
    }
    // ---- Menu Janela ----
    PopupWindow {
        id: winMenu
        anchor.window: mb.bar
        anchor.rect.x: winBtn.mapToItem(mb.bar.contentItem, 0, 0).x
        anchor.rect.y: mb.height + 4
        implicitWidth: 270
        implicitHeight: winCol.implicitHeight + 12
        color: "transparent"
        visible: false
        HyprlandFocusGrab { windows: [winMenu]; active: winMenu.visible; onCleared: winMenu.visible = false }
        Rectangle {
            anchors.fill: parent
            radius: 12
            color: ShellState.panel
            border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.08)
            GlassRim { anchors.fill: parent; radius: parent.radius; strength: 0.7 }
            Column {
                id: winCol
                x: 6; y: 6
                width: parent.width - 12
                WItem { text: I18n.t("Minimizar"); keys: "󰘳 M"; onClicked: Hyprland.dispatch('hl.dsp.window.move({ workspace = "special:minimizado", follow = false })') }
                WItem { text: I18n.t("Maximizar"); onClicked: Hyprland.dispatch('hl.dsp.window.fullscreen({ mode = "maximized" })') }
                WItem { text: I18n.t("Tela cheia"); keys: "󰘳 F"; onClicked: Hyprland.dispatch("hl.dsp.window.fullscreen()") }
                Sep_ {}
                WItem { text: I18n.t("Flutuar / encaixar"); onClicked: Hyprland.dispatch('hl.dsp.window.float({ action = "toggle" })') }
                WItem { text: I18n.t("Centralizar"); onClicked: Hyprland.dispatch("hl.dsp.window.center()") }
                WItem { text: I18n.t("Fixar em todas as áreas"); onClicked: Hyprland.dispatch("hl.dsp.window.pin()") }
                Sep_ {}
                WItem { text: I18n.t("Mover para a próxima área de trabalho"); onClicked: Hyprland.dispatch('hl.dsp.window.move({ workspace = "r+1" })') }
                WItem { text: I18n.t("Mover para a área anterior"); onClicked: Hyprland.dispatch('hl.dsp.window.move({ workspace = "r-1" })') }
                Sep_ {}
                WItem { text: I18n.t("Mostrar todas as janelas"); keys: "󰘳 Tab"; onClicked: mb.ipc(["overview", "toggle"]) }
                WItem { text: I18n.t("Fechar janela"); keys: "󰘳 W"; onClicked: Hyprland.dispatch("hl.dsp.window.close()") }
            }
        }
    }
    component WItem: Rectangle {
        id: wi
        property string text
        property string keys: ""
        signal clicked()
        width: parent ? parent.width : 240
        height: 28; radius: 6
        color: wiA.containsMouse ? (ShellState.mono ? ShellState.s3 : ShellState.accent) : "transparent"
        readonly property color ink: wiA.containsMouse && !ShellState.mono ? ShellState.onAccent : ShellState.fg
        Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: wi.text; color: wi.ink; font.family: ShellState.uiFont; font.pixelSize: 13 }
        Text { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: wi.keys; color: Qt.alpha(wi.ink, 0.55); font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11 }
        MouseArea { id: wiA; anchors.fill: parent; hoverEnabled: true; onClicked: { winMenu.visible = false; wi.clicked() } }
    }

    function ipc(args) {
        logoMenu.visible = false
        Quickshell.execDetached(["qs", "-c", Quickshell.env("HOME") + "/.config/quickshell", "ipc", "call"].concat(args))
    }

    // ---- Peças ----
    component Glyph: Text {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        color: mb.ink
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 15
    }
    component MenuButton: Rectangle {
        id: btn
        default property alias content: inner.data
        property bool active: false
        signal clicked()
        signal wheel(var w)
        width: inner.childrenRect.width + 16
        height: mb.height - 6
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        radius: 6
        color: active || area.pressed ? Qt.alpha(ShellState.fg, 0.16) : area.containsMouse ? Qt.alpha(ShellState.fg, 0.08) : "transparent"
        Item { id: inner; x: 8; height: parent.height; width: childrenRect.width }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            onClicked: btn.clicked()
            onWheel: w => btn.wheel(w)
        }
    }
    component Item_: Rectangle {
        id: it
        property string text
        signal clicked()
        width: parent ? parent.width : 200
        height: 28; radius: 6
        opacity: enabled ? 1 : 0.4
        color: itA.containsMouse && enabled ? (ShellState.mono ? ShellState.s3 : ShellState.accent) : "transparent"
        Text {
            x: 12; anchors.verticalCenter: parent.verticalCenter
            text: it.text
            color: itA.containsMouse && it.enabled && !ShellState.mono ? ShellState.onAccent : ShellState.fg
            font.family: ShellState.uiFont; font.pixelSize: 13
        }
        MouseArea { id: itA; anchors.fill: parent; hoverEnabled: true; onClicked: { logoMenu.visible = false; it.clicked() } }
    }
    component Sep_: Item {
        width: parent ? parent.width : 200; height: 9
        Rectangle { anchors.centerIn: parent; width: parent.width - 16; height: 1; color: Qt.alpha(ShellState.fg, 0.1) }
    }
}
