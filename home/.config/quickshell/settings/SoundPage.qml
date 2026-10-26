// Página Som: saída e entrada (escolher o aparelho e o volume), volume de cada
// app tocando agora, redução de ruído do microfone e sons do sistema.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    // Aparelhos e apps (só nós de áudio)
    readonly property var nodes: Pipewire.nodes.values.filter(n => n.audio)
    readonly property var sinks: nodes.filter(n => n.isSink && !n.isStream)
    readonly property var sources: nodes.filter(n => !n.isSink && !n.isStream && !(n.name ?? "").endsWith(".monitor"))
    readonly property var streams: nodes.filter(n => n.isStream && n.isSink)
    PwObjectTracker { objects: page.nodes }

    function label(n) { return n.description || n.nickname || n.name || "?" }
    function glyphOf(n) {
        const t = (label(n) + " " + (n.name ?? "")).toLowerCase()
        return /hdmi|displayport/.test(t) ? "󰍹" : /bluetooth|bluez|headset|buds|fone/.test(t) ? "󰋋" : /usb/.test(t) ? "󰕾" : "󰓃"
    }

    // ---- Saída ----
    Card {
        title: I18n.t("Saída")
        Repeater {
            model: page.sinks
            DeviceRow { required property var modelData; node: modelData; isDefault: Pipewire.defaultAudioSink === modelData; onPick: Pipewire.preferredDefaultAudioSink = modelData }
        }
        Text { visible: page.sinks.length === 0; text: I18n.t("Nenhuma saída de som"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 13 }
        SetSep { visible: !!Pipewire.defaultAudioSink }
        VolumeRow { visible: !!Pipewire.defaultAudioSink; node: Pipewire.defaultAudioSink; title: I18n.t("Volume") }
    }

    // ---- Entrada ----
    Card {
        title: I18n.t("Entrada (microfone)")
        Repeater {
            model: page.sources
            DeviceRow { required property var modelData; node: modelData; isDefault: Pipewire.defaultAudioSource === modelData; onPick: Pipewire.preferredDefaultAudioSource = modelData }
        }
        Text { visible: page.sources.length === 0; text: I18n.t("Nenhum microfone"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 13 }
        SetSep { visible: !!Pipewire.defaultAudioSource }
        VolumeRow { visible: !!Pipewire.defaultAudioSource; node: Pipewire.defaultAudioSource; title: I18n.t("Volume do microfone") }
        SetSep {}
        SetSwitch {
            label: I18n.t("Reduzir ruído do microfone")
            sub: I18n.t("Tira barulho de fundo nas chamadas e gravações")
            on: Noise.on
            onToggled: Noise.toggle()
        }
    }

    // ---- Apps ----
    Card {
        title: I18n.t("Volume por app")
        Repeater {
            model: page.streams
            VolumeRow {
                required property var modelData
                node: modelData
                title: modelData.properties?.["application.name"] || page.label(modelData)
                icon: modelData.properties?.["application.icon-name"] || ""
            }
        }
        Text {
            visible: page.streams.length === 0
            text: I18n.t("Nenhum app tocando som agora")
            color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 13
        }
    }

    // ---- Sistema ----
    Card {
        title: I18n.t("Sons do sistema")
        SetSwitch {
            label: I18n.t("Sons sutis do Orbe")
            sub: I18n.t("Liga e desliga todos; embaixo, um a um")
            on: ShellState.sounds
            onToggled: ShellState.setSounds(!ShellState.sounds)
        }
        // Cada evento com o seu interruptor (▶ ouve o som). Alarmes e Pomodoro
        // tocam mesmo com os sons sutis desligados, por isso ficam sempre ativos.
        Repeater {
            model: [
                { kind: "message",    sound: "message",             label: I18n.t("Notificações"),               always: false },
                { kind: "charger",    sound: "power-plug",          label: I18n.t("Carregador conectado e desconectado"), always: false },
                { kind: "battery",    sound: "dialog-warning",      label: I18n.t("Bateria fraca"),              always: false },
                { kind: "lock",       sound: "service-logout",      label: I18n.t("Bloquear e desbloquear"),     always: false },
                { kind: "screenshot", sound: "screen-capture",      label: I18n.t("Captura de tela"),            always: false },
                { kind: "alarm",      sound: "alarm-clock-elapsed", label: I18n.t("Timer e lembretes"),          always: true },
                { kind: "pomodoro",   sound: "complete",            label: I18n.t("Troca do Pomodoro"),          always: true }
            ]
            RowLayout {
                id: ev
                required property var modelData
                readonly property bool active: modelData.always || ShellState.sounds
                Layout.fillWidth: true
                Layout.leftMargin: 14
                spacing: 8
                opacity: active ? 1 : 0.45
                Text {
                    text: "󰐊"   // ouvir
                    color: playA.containsMouse ? ShellState.accent : ShellState.textDim
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                    MouseArea {
                        id: playA; anchors.fill: parent; anchors.margins: -6
                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached(["sh", "-c", 'f="$HOME/.local/share/orbe/sounds/$1.oga"; [ -f "$f" ] || f="/usr/share/orbe/data/sounds/$1.oga"; [ -f "$f" ] || f="/usr/share/sounds/freedesktop/stereo/$1.oga"; exec pw-play --volume 0.45 "$f"', "sh", ev.modelData.sound])
                    }
                }
                SetSwitch {
                    label: ev.modelData.label
                    sub: ev.modelData.always ? I18n.t("Toca mesmo com os sons sutis desligados") : ""
                    on: ev.active && !ShellState.soundsOff[ev.modelData.kind]
                    onToggled: if (ev.active) ShellState.setSoundOff(ev.modelData.kind, !ShellState.soundsOff[ev.modelData.kind])
                }
            }
        }
        SetSep {}
        SetRow {
            label: I18n.t("Mais opções")
            sub: I18n.t("Orbe Mixer: cada app numa saída, balanço, medidores e perfis da placa de som")
            PillButton { label: I18n.t("Abrir mixer"); onActivated: Quickshell.execDetached(["qs", "ipc", "call", "mixer", "toggle"]) }
        }
    }

    // Um aparelho: nome, marcado se for o padrão
    component DeviceRow: Rectangle {
        id: dr
        property var node
        property bool isDefault
        signal pick()
        Layout.fillWidth: true
        implicitHeight: 46; radius: ShellState.rMd
        color: isDefault ? Qt.alpha(ShellState.accent, 0.16) : drA.containsMouse ? ShellState.s2 : "transparent"
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
            spacing: 12
            Text { text: page.glyphOf(dr.node); color: dr.isDefault ? ShellState.accent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
            Text { Layout.fillWidth: true; elide: Text.ElideRight; text: page.label(dr.node); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: dr.isDefault }
            Text { visible: dr.isDefault; text: "󰄬"; color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
        }
        MouseArea { id: drA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: dr.pick() }
    }

    // Volume de um nó: mudo + barra (arrastar ou rolar)
    component VolumeRow: RowLayout {
        id: vr
        property var node
        property string title
        property string icon: ""
        readonly property bool muted: node?.audio?.muted ?? false
        readonly property real vol: node?.audio?.volume ?? 0
        Layout.fillWidth: true
        spacing: 12
        Rectangle {
            implicitWidth: 34; implicitHeight: 34; radius: 17
            color: muA.containsMouse ? ShellState.s3 : ShellState.s2
            Text {
                anchors.centerIn: parent
                text: vr.muted ? "󰝟" : vr.vol > 0.6 ? "󰕾" : vr.vol > 0.2 ? "󰖀" : "󰕿"
                color: vr.muted ? ShellState.red : ShellState.fg
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15
            }
            MouseArea { id: muA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (vr.node?.audio) vr.node.audio.muted = !vr.muted }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: vr.title; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                Text { text: Math.round(vr.vol * 100) + "%"; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
            }
            Rectangle {
                id: track
                Layout.fillWidth: true
                implicitHeight: 8; radius: 4
                color: ShellState.s3
                Rectangle { width: parent.width * Math.min(1, vr.vol); height: parent.height; radius: 4; color: vr.muted ? ShellState.textFaint : ShellState.accent }
                MouseArea {
                    anchors.fill: parent; anchors.margins: -8
                    cursorShape: Qt.PointingHandCursor
                    function setAt(x) { if (vr.node?.audio) vr.node.audio.volume = Math.max(0, Math.min(1, (x - 8) / track.width)) }
                    onPressed: m => setAt(m.x)
                    onPositionChanged: m => { if (pressed) setAt(m.x) }
                    onWheel: w => { if (vr.node?.audio) vr.node.audio.volume = Math.max(0, Math.min(1, vr.vol + (w.angleDelta.y > 0 ? 0.05 : -0.05))) }
                }
            }
        }
    }
}
