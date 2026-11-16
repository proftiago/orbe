// Orbe Mixer: o som do sistema inteiro num lugar só (substitui o pavucontrol).
//   Reprodução  cada app tocando: volume (até 150%), mudo, medidor ao vivo e
//               em qual saída ele toca (dá para mandar só o Meet para o fone)
//   Gravação    cada app usando o microfone e de qual microfone ele grava
//   Saídas      caixas, fones, HDMI: padrão, volume, balanço E/D, teste de som
//   Entradas    microfones: padrão, volume, medidor, redução de ruído
//   Placas      perfil de cada placa (HDMI, fone Bluetooth em alta qualidade…)
// Mover um app de saída e trocar perfil usam o pactl (pipewire-pulse).
//   qs ipc call mixer toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../services"
import "../common"

Scope {
    id: root
    property bool shown: false
    property string tab: "play"            // play | rec | out | in | cards
    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown }
        function open(t: string): void { if (t) root.tab = t; root.shown = true }
    }

    // ---------- Preferências ----------
    property bool boost: false             // permitir volume acima de 100%
    FileView {
        id: prefs
        path: Quickshell.statePath("mixer.json")
        blockLoading: true
        printErrors: false
        onLoaded: { try { root.boost = JSON.parse(text() || "{}").boost ?? false } catch (e) {} }
    }
    function setBoost(on) { boost = on; prefs.setText(JSON.stringify({ boost: on })) }
    readonly property real maxVol: boost ? 1.5 : 1.0

    // ---------- Nós do PipeWire ----------
    readonly property var nodes: Pipewire.nodes.values.filter(n => n.audio)
    readonly property var sinks: nodes.filter(n => n.isSink && !n.isStream)
    readonly property var sources: nodes.filter(n => !n.isSink && !n.isStream && !(n.name ?? "").endsWith(".monitor"))
    readonly property var playStreams: nodes.filter(n => n.isStream && n.isSink)
    readonly property var recStreams: nodes.filter(n => n.isStream && !n.isSink && !(n.properties?.["stream.monitor"] === "true"))
    PwObjectTracker { objects: root.nodes }

    function label(n) { return n?.description || n?.nickname || n?.name || "?" }
    function appName(n) { const p = n?.properties ?? {}; return p["application.name"] || p["node.name"] || label(n) }
    function mediaName(n) { const p = n?.properties ?? {}; return p["media.name"] && p["media.name"] !== appName(n) ? p["media.name"] : "" }
    function appIcon(n) { const p = n?.properties ?? {}; return p["application.icon-name"] || (p["application.process.binary"] ?? "").toLowerCase() || "audio-x-generic" }
    function devGlyph(n, input) {
        const t = (label(n) + " " + (n?.name ?? "")).toLowerCase()
        if (input) return /bluez|bluetooth|headset|buds/.test(t) ? "󰋋" : /usb|webcam|w300|cam/.test(t) ? "󰄀" : "󰍬"
        return /hdmi|displayport/.test(t) ? "󰍹" : /bluez|bluetooth|headset|buds|fone/.test(t) ? "󰋋" : /usb/.test(t) ? "󰕾" : "󰓃"
    }
    // Para onde um app está mandando o som (ou de onde grava): pelos links do PipeWire
    function targetOf(stream) {
        for (const g of Pipewire.linkGroups.values) {
            if (stream.isSink && g.source === stream) return g.target
            if (!stream.isSink && g.target === stream) return g.source
        }
        return null
    }
    function moveStream(stream, dev) {
        Quickshell.execDetached(["pactl", stream.isSink ? "move-sink-input" : "move-source-output", String(stream.id), dev.name])
    }
    function testSound(dev) {
        Quickshell.execDetached(["sh", "-c", 'd=/usr/share/sounds/freedesktop/stereo; pw-play --target "$1" "$d/audio-channel-front-left.oga"; pw-play --target "$1" "$d/audio-channel-front-right.oga"', "sh", dev.name])
    }

    // ---------- Placas de som (perfis) ----------
    property var cards: []
    Process {
        id: cardsProc
        command: ["pactl", "-f", "json", "list", "cards"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.cards = JSON.parse(text).map(c => ({
                        name: c.name, active: c.active_profile,
                        desc: c.properties?.["device.description"] || c.name,
                        bus: c.properties?.["device.bus"] ?? "",
                        profiles: Object.keys(c.profiles).map(k => ({ id: k, desc: c.profiles[k].description, available: c.profiles[k].available !== false }))
                    }))
                } catch (e) {}
            }
        }
    }
    function setProfile(card, prof) { setProf.command = ["pactl", "set-card-profile", card, prof]; setProf.running = true }
    Process { id: setProf; onExited: cardsProc.running = true }
    onTabChanged: if (tab === "cards") cardsProc.running = true
    onShownChanged: if (shown) cardsProc.running = true

    // ---------- Janela ----------
    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Mixer")
        implicitWidth: 860
        implicitHeight: 640
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false
        Shortcut { sequence: "Escape"; onActivated: root.shown = false }
        Shortcut { sequence: "Ctrl+1"; onActivated: root.tab = "play" }
        Shortcut { sequence: "Ctrl+2"; onActivated: root.tab = "rec" }
        Shortcut { sequence: "Ctrl+3"; onActivated: root.tab = "out" }
        Shortcut { sequence: "Ctrl+4"; onActivated: root.tab = "in" }
        Shortcut { sequence: "Ctrl+5"; onActivated: root.tab = "cards" }
        Shortcut { sequence: "M"; onActivated: { const s = Pipewire.defaultAudioSink; if (s?.audio) s.audio.muted = !s.audio.muted } }
        readonly property bool narrow: width < 640

        // Barra lateral no estilo do macOS (some na janela estreita: aí as abas aparecem)
        MacSidebar {
            id: mixSide
            visible: !win.narrow
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 8 }
            width: 220
            Repeater {
                model: [["play", "󰐊", I18n.t("Reprodução"), root.playStreams.length, "#ff375f"], ["rec", "󰍬", I18n.t("Gravação"), root.recStreams.length, "#ff9f0a"],
                        ["out", "󰓃", I18n.t("Saídas"), root.sinks.length, "#0a84ff"], ["in", "󰍮", I18n.t("Entradas"), root.sources.length, "#30d158"],
                        ["cards", "󰋎", I18n.t("Placas de som"), -1, "#8e8e93"]]
                MacNavRow {
                    required property var modelData
                    glyph: modelData[1]; tint: modelData[4]; label: modelData[2]
                    badge: modelData[3] > 0 ? String(modelData[3]) : ""
                    selected: root.tab === modelData[0]
                    onClicked: root.tab = modelData[0]
                }
            }
            Item { Layout.fillHeight: true }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            anchors.leftMargin: mixSide.visible ? mixSide.width + 8 + 20 : 20
            spacing: 14

            // Topo: título, abas e volume geral
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text {
                    text: win.narrow ? I18n.t("Mixer") : ({ play: I18n.t("Reprodução"), rec: I18n.t("Gravação"), out: I18n.t("Saídas"), "in": I18n.t("Entradas"), cards: I18n.t("Placas de som") })[root.tab] ?? I18n.t("Mixer")
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true
                }
                Item { Layout.fillWidth: true }
                Text { text: I18n.t("Acima de 100%"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                Toggle { on: root.boost; onToggled: root.setBoost(!root.boost) }
            }
            Flow {
                visible: win.narrow
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: [["play", "󰐊", I18n.t("Reprodução"), root.playStreams.length], ["rec", "󰍬", I18n.t("Gravação"), root.recStreams.length],
                            ["out", "󰓃", I18n.t("Saídas"), root.sinks.length], ["in", "󰍮", I18n.t("Entradas"), root.sources.length],
                            ["cards", "󰋎", I18n.t("Placas de som"), -1]]
                    Rectangle {
                        required property var modelData
                        readonly property bool sel: root.tab === modelData[0]
                        width: tRow.implicitWidth + 26; height: 28; radius: 8
                        color: sel ? ShellState.accent : tA.containsMouse ? Qt.alpha(ShellState.fg, 0.12) : Qt.alpha(ShellState.fg, 0.07)
                        Row {
                            id: tRow
                            anchors.centerIn: parent
                            spacing: 7
                            Text { anchors.verticalCenter: parent.verticalCenter; text: parent.parent.modelData[1]; color: parent.parent.sel ? ShellState.onAccent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: parent.parent.modelData[2]; color: parent.parent.sel ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: parent.parent.sel }
                            Rectangle {
                                visible: parent.parent.modelData[3] > 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: cT.implicitWidth + 10; height: 18; radius: 9
                                color: parent.parent.sel ? Qt.alpha(ShellState.onAccent, 0.2) : ShellState.s3
                                Text { id: cT; anchors.centerIn: parent; text: parent.parent.parent.modelData[3]; color: parent.parent.parent.sel ? ShellState.onAccent : ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11 }
                            }
                        }
                        MouseArea { id: tA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.tab = parent.modelData[0] }
                    }
                }
            }

            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: body.implicitHeight + 10
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ColumnLayout {
                    id: body
                    width: parent.width
                    spacing: 10

                    // ---- Reprodução / Gravação: apps ----
                    Repeater {
                        model: root.tab === "play" ? root.playStreams : root.tab === "rec" ? root.recStreams : []
                        StreamCard { required property var modelData; node: modelData }
                    }
                    Empty {
                        visible: (root.tab === "play" && root.playStreams.length === 0) || (root.tab === "rec" && root.recStreams.length === 0)
                        glyph: root.tab === "play" ? "󰝛" : "󰍭"
                        text: root.tab === "play" ? I18n.t("Nenhum app tocando som agora") : I18n.t("Nenhum app usando o microfone agora")
                    }

                    // ---- Saídas / Entradas: aparelhos ----
                    Repeater {
                        model: root.tab === "out" ? root.sinks : root.tab === "in" ? root.sources : []
                        DeviceCard { required property var modelData; node: modelData; input: root.tab === "in" }
                    }
                    Empty {
                        visible: (root.tab === "out" && root.sinks.length === 0) || (root.tab === "in" && root.sources.length === 0)
                        glyph: "󰓄"
                        text: I18n.t("Nenhum aparelho encontrado")
                    }
                    Rectangle {
                        visible: root.tab === "in"
                        Layout.fillWidth: true
                        implicitHeight: nrRow.implicitHeight + 28; radius: ShellState.rLg
                        color: ShellState.s1
                        RowLayout {
                            id: nrRow
                            x: 16; y: 14; width: parent.width - 32
                            Column {
                                Layout.fillWidth: true
                                Text { text: I18n.t("Reduzir ruído do microfone"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
                                Text { width: parent.width; wrapMode: Text.WordWrap; text: I18n.t("Tira barulho de fundo nas chamadas e gravações"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                            }
                            Toggle { on: Noise.on; onToggled: Noise.toggle() }
                        }
                    }

                    // ---- Placas de som ----
                    Repeater {
                        model: root.tab === "cards" ? root.cards : []
                        Rectangle {
                            id: cc
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: ccCol.implicitHeight + 28; radius: ShellState.rLg
                            color: ShellState.s1
                            ColumnLayout {
                                id: ccCol
                                x: 16; y: 14; width: parent.width - 32
                                spacing: 10
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: cc.modelData.bus === "bluetooth" ? "󰂯" : cc.modelData.bus === "usb" ? "󰕓" : "󰋎"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
                                    Text { Layout.fillWidth: true; elide: Text.ElideRight; text: cc.modelData.desc; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                                }
                                Text { text: I18n.t("Perfil"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Repeater {
                                        model: cc.modelData.profiles.filter(p => p.available || p.id === cc.modelData.active)
                                        Rectangle {
                                            required property var modelData
                                            readonly property bool sel: cc.modelData.active === modelData.id
                                            width: pT.implicitWidth + 24; height: 28; radius: 8
                                            color: sel ? ShellState.accent : pA.containsMouse ? Qt.alpha(ShellState.fg, 0.12) : Qt.alpha(ShellState.fg, 0.07)
                                            Text { id: pT; anchors.centerIn: parent; text: parent.modelData.id === "off" ? I18n.t("Desligada") : parent.modelData.desc; color: parent.sel ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: parent.sel }
                                            MouseArea { id: pA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setProfile(cc.modelData.name, parent.modelData.id) }
                                        }
                                    }
                                }
                                Text {
                                    visible: cc.modelData.bus === "bluetooth"
                                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                                    text: I18n.t("Fone Bluetooth: “alta qualidade” (A2DP) é para ouvir música; com microfone (HFP/HSP) o som fica mais fraco, mas dá para falar em chamadas.")
                                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ================= peças =================

    // Interruptor
    component Toggle: Rectangle {
        id: tg
        property bool on
        signal toggled()
        implicitWidth: 44; implicitHeight: 26; radius: 13
        color: on ? ShellState.accent : ShellState.s4
        Rectangle { width: 20; height: 20; radius: 10; anchors.verticalCenter: parent.verticalCenter; x: tg.on ? parent.width - width - 3 : 3; color: tg.on ? ShellState.onAccent : ShellState.textDim; Behavior on x { NumberAnimation { duration: 140 } } }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: tg.toggled() }
    }

    // Tela vazia
    component Empty: Column {
        property string glyph
        property string text
        Layout.fillWidth: true
        Layout.topMargin: 60
        spacing: 10
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.glyph; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 44 }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.text; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 14 }
    }

    // Medidor de nível ao vivo
    component Meter: Item {
        id: mt
        property var node
        implicitHeight: 6
        PwNodePeakMonitor { id: pk; node: mt.node; enabled: win.visible && !!mt.node }
        Rectangle { anchors.fill: parent; radius: 3; color: ShellState.s3 }
        Rectangle {
            height: parent.height; radius: 3
            width: parent.width * Math.min(1, pk.peak)
            color: pk.peak > 0.9 ? ShellState.red : pk.peak > 0.7 ? ShellState.orange : ShellState.green
            Behavior on width { NumberAnimation { duration: 60 } }
        }
    }

    // Volume: mudo + barra (arrastar, clicar ou rolar) + porcentagem
    component Volume: RowLayout {
        id: vol
        property var node
        readonly property bool muted: node?.audio?.muted ?? false
        readonly property real v: node?.audio?.volume ?? 0
        function set(x) { if (node?.audio) node.audio.volume = Math.max(0, Math.min(root.maxVol, x)) }
        spacing: 12
        Rectangle {
            implicitWidth: 34; implicitHeight: 34; radius: 17
            color: mA.containsMouse ? ShellState.s3 : ShellState.s2
            Text { anchors.centerIn: parent; text: vol.muted ? "󰝟" : vol.v > 0.6 ? "󰕾" : vol.v > 0.2 ? "󰖀" : "󰕿"; color: vol.muted ? ShellState.red : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
            MouseArea { id: mA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (vol.node?.audio) vol.node.audio.muted = !vol.muted }
        }
        Item {
            id: track
            Layout.fillWidth: true
            implicitHeight: 22
            readonly property real frac: Math.min(1, vol.v / root.maxVol)
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 8; radius: 4; color: ShellState.s3 }
            // Marca dos 100% (com volume acima de 100% ligado)
            Rectangle { visible: root.boost; x: parent.width / root.maxVol - 1; anchors.verticalCenter: parent.verticalCenter; width: 2; height: 14; radius: 1; color: ShellState.textFaint }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * track.frac; height: 8; radius: 4
                color: vol.muted ? ShellState.textFaint : vol.v > 1.0 ? ShellState.orange : ShellState.accent
            }
            Rectangle {
                x: Math.max(0, Math.min(parent.width - width, parent.width * track.frac - width / 2))
                anchors.verticalCenter: parent.verticalCenter
                width: 18; height: 18; radius: 9
                color: ShellState.fg
                visible: !vol.muted
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onPressed: m => vol.set(m.x / width * root.maxVol)
                onPositionChanged: m => { if (pressed) vol.set(m.x / width * root.maxVol) }
                onWheel: w => vol.set(vol.v + (w.angleDelta.y > 0 ? 0.05 : -0.05))
            }
        }
        Text { Layout.preferredWidth: 44; horizontalAlignment: Text.AlignRight; text: Math.round(vol.v * 100) + "%"; color: vol.v > 1.0 ? ShellState.orange : ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13 }
    }

    // Balanço esquerda/direita (aparelhos com 2 canais)
    component Balance: RowLayout {
        id: bal
        property var node
        readonly property var vs: node?.audio?.volumes ?? []
        readonly property real l: vs[0] ?? 0
        readonly property real r: vs[1] ?? 0
        readonly property real b: Math.max(l, r) > 0 ? (r - l) / Math.max(l, r) : 0     // -1 (esquerda) … 1 (direita)
        function set(nb) {
            if (!node?.audio || vs.length !== 2) return
            const m = Math.max(l, r)
            nb = Math.abs(nb) < 0.06 ? 0 : nb                  // gruda no centro
            node.audio.volumes = [m * Math.min(1, 1 - nb), m * Math.min(1, 1 + nb)]
        }
        visible: vs.length === 2
        spacing: 10
        Text { text: I18n.t("Esq."); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
        Item {
            Layout.fillWidth: true
            implicitHeight: 18
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: ShellState.s3 }
            Rectangle { anchors.centerIn: parent; width: 2; height: 10; color: ShellState.textFaint }
            Rectangle {
                x: (bal.b + 1) / 2 * (parent.width - width)
                anchors.verticalCenter: parent.verticalCenter
                width: 14; height: 14; radius: 7; color: ShellState.fgSoft
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onPressed: m => bal.set(m.x / width * 2 - 1)
                onPositionChanged: m => { if (pressed) bal.set(m.x / width * 2 - 1) }
                onDoubleClicked: bal.set(0)
            }
        }
        Text { text: I18n.t("Dir."); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
    }

    // Um app (tocando ou gravando)
    component StreamCard: Rectangle {
        id: sc
        property var node
        readonly property var target: root.targetOf(node)
        property bool pickOpen: false
        Layout.fillWidth: true
        implicitHeight: scCol.implicitHeight + 28; radius: ShellState.rLg
        color: ShellState.s1
        ColumnLayout {
            id: scCol
            x: 16; y: 14; width: parent.width - 32
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Image {
                    Layout.preferredWidth: 32; Layout.preferredHeight: 32
                    source: ShellState.icon(root.appIcon(sc.node), "audio-x-generic")
                    sourceSize: Qt.size(64, 64)
                }
                Column {
                    Layout.fillWidth: true
                    Text { width: parent.width; elide: Text.ElideRight; text: root.appName(sc.node); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                    Text { width: parent.width; elide: Text.ElideRight; visible: text !== ""; text: root.mediaName(sc.node); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                }
                // Para onde vai (clique troca)
                Rectangle {
                    implicitWidth: Math.min(260, dRow.implicitWidth + 24); implicitHeight: 28; radius: 8
                    color: sc.pickOpen || dA.containsMouse ? ShellState.s3 : ShellState.s2
                    Row {
                        id: dRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text { anchors.verticalCenter: parent.verticalCenter; text: root.devGlyph(sc.target, !sc.node.isSink); color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13 }
                        Text { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 190); elide: Text.ElideRight; text: sc.target ? root.label(sc.target) : I18n.t("Padrão"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "▾"; color: ShellState.textDim; font.pixelSize: 10 }
                    }
                    MouseArea { id: dA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sc.pickOpen = !sc.pickOpen }
                }
            }
            Flow {
                visible: sc.pickOpen
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: sc.node.isSink ? root.sinks : root.sources
                    Rectangle {
                        required property var modelData
                        readonly property bool sel: sc.target === modelData
                        width: oRow.implicitWidth + 22; height: 28; radius: 8
                        color: sel ? ShellState.accent : oA.containsMouse ? Qt.alpha(ShellState.fg, 0.12) : Qt.alpha(ShellState.fg, 0.07)
                        Row {
                            id: oRow
                            anchors.centerIn: parent
                            spacing: 6
                            Text { anchors.verticalCenter: parent.verticalCenter; text: root.devGlyph(parent.parent.modelData, !sc.node.isSink); color: parent.parent.sel ? ShellState.onAccent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13 }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: root.label(parent.parent.modelData); color: parent.parent.sel ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
                        }
                        MouseArea { id: oA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.moveStream(sc.node, parent.modelData); sc.pickOpen = false } }
                    }
                }
            }
            Volume { Layout.fillWidth: true; node: sc.node }
            Meter { Layout.fillWidth: true; node: sc.node }
        }
    }

    // Um aparelho (saída ou entrada)
    component DeviceCard: Rectangle {
        id: dc
        property var node
        property bool input: false
        readonly property bool isDefault: input ? Pipewire.defaultAudioSource === node : Pipewire.defaultAudioSink === node
        Layout.fillWidth: true
        implicitHeight: dcCol.implicitHeight + 28; radius: ShellState.rLg
        color: ShellState.s1
        border.width: isDefault ? 1.5 : 0
        border.color: Qt.alpha(ShellState.accent, 0.7)
        ColumnLayout {
            id: dcCol
            x: 16; y: 14; width: parent.width - 32
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Text { text: root.devGlyph(dc.node, dc.input); color: dc.isDefault ? ShellState.accent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 22 }
                Column {
                    Layout.fillWidth: true
                    Text { width: parent.width; elide: Text.ElideRight; text: root.label(dc.node); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                    Text { text: dc.isDefault ? I18n.t("Padrão do sistema") : ""; visible: dc.isDefault; color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 12 }
                }
                Rectangle {
                    visible: !dc.input
                    implicitWidth: tsT.implicitWidth + 24; implicitHeight: 28; radius: 8
                    color: tsA.containsMouse ? ShellState.s3 : ShellState.s2
                    Text { id: tsT; anchors.centerIn: parent; text: "󰐊  " + I18n.t("Testar"); color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                    MouseArea { id: tsA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.testSound(dc.node) }
                }
                Rectangle {
                    visible: !dc.isDefault
                    implicitWidth: dfT.implicitWidth + 24; implicitHeight: 28; radius: 8
                    color: dfA.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent
                    Text { id: dfT; anchors.centerIn: parent; text: I18n.t("Usar este"); color: ShellState.onAccent; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
                    MouseArea {
                        id: dfA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { if (dc.input) Pipewire.preferredDefaultAudioSource = dc.node; else Pipewire.preferredDefaultAudioSink = dc.node }
                    }
                }
            }
            Volume { Layout.fillWidth: true; node: dc.node }
            Meter { Layout.fillWidth: true; node: dc.node }
            Balance { Layout.fillWidth: true; node: dc.node }
        }
    }
}
