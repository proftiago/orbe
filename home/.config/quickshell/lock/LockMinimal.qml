// Visual "Minimal" da tela de bloqueio: hora gigante e fina, data pequena e
// espaçada, uma linha discreta de informações e a senha numa linha fina
// (sem caixa). A música, se houver, fica num canto em texto.
// A digitação continua no TextInput invisível do LockContent.
import QtQuick
import Quickshell.Services.UPower
import "../services"
import "../kit"

Item {
    id: m
    required property var lock
    required property date now
    signal focusPassword()

    readonly property string thin: Qt.fontFamilies().includes("Geist") ? "Geist" : ShellState.uiFont
    readonly property string glyphs: "JetBrainsMono Nerd Font"
    readonly property color ink: "#ffffff"
    readonly property color dim: "#a6ffffff"
    readonly property color faint: "#66ffffff"
    readonly property real hh: height

    readonly property var next: {
        const t = now.getTime()
        return Info.events.find(e => !e.allDay && e.end > t && e.start < t + 864e5) ?? null
    }
    readonly property var bat: UPower.displayDevice

    // ---------- Data, hora e informações (bloco central, um pouco acima do meio) ----------
    Column {
        id: center
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(m.hh * 0.40 - height / 2)
        spacing: 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: LockLook.prefs.date
            text: m.now.toLocaleDateString(I18n.locale, I18n.isPortuguese ? "dddd  ·  d 'de' MMMM" : "dddd  ·  MMMM d").toLowerCase()
            font.family: m.thin
            font.pixelSize: Math.max(14, Math.round(m.hh * 0.019))
            font.weight: Font.Normal
            font.letterSpacing: 3
            color: m.dim
            bottomPadding: Math.round(m.hh * 0.004)
        }
        Text {
            id: hour
            anchors.horizontalCenter: parent.horizontalCenter
            text: ShellState.clock24 ? m.now.toLocaleString(I18n.locale, "HH:mm")
                : ((m.now.getHours() % 12) || 12) + m.now.toLocaleString(I18n.locale, ":mm")
            font.family: m.thin
            font.pixelSize: Math.round(m.hh * 0.2 * Math.min(Math.max(LockLook.size, 0.7), 1.3))
            font.weight: Font.Thin
            font.letterSpacing: -Math.round(m.hh * 0.006)
            color: m.ink
            // a fonte reserva espaço acima/abaixo dos números: aperta o bloco
            topPadding: -Math.round(font.pixelSize * 0.12)
            bottomPadding: -Math.round(font.pixelSize * 0.1)
        }
        // Uma linha só: clima · próximo compromisso · bateria baixa
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property var parts: {
                const p = []
                if (LockLook.prefs.weather && Info.weather)
                    p.push(Info.glyph(Info.weather.code, Info.weather.day) + "  " + Info.weather.temp + "°")
                const e = m.next
                if (LockLook.prefs.event && e) {
                    const t = m.now.getTime()
                    const d = new Date(e.start)
                    const time = t >= e.start ? I18n.t("agora")
                        : d.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
                    p.push(e.title + "  " + time)
                }
                const b = m.bat
                if (LockLook.prefs.battery && b && b.isLaptopBattery) {
                    const pct = Math.round(b.percentage * 100)
                    if (pct <= 20 && b.state !== UPowerDeviceState.Charging) p.push("󰂃  " + pct + "%")
                }
                return p
            }
            visible: parts.length > 0
            text: parts.join("      ")
            textFormat: Text.PlainText
            font.family: m.thin
            font.pixelSize: Math.max(13, Math.round(m.hh * 0.016))
            font.letterSpacing: 1
            color: m.dim
            topPadding: Math.round(m.hh * 0.012)
        }
    }

    // ---------- Senha: uma linha fina ----------
    Item {
        id: pass
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(m.hh * 0.74)
        width: Math.round(Math.max(220, m.hh * 0.2)); height: 44
        property real shake: 0
        transform: Translate { x: pass.shake }
        readonly property bool typing: m.lock.password.length > 0
        readonly property bool failed: m.lock.passFailed

        Connections {
            target: m.lock
            function onPassFailedChanged() { if (m.lock.passFailed) shakeAnim.restart() }
        }
        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: pass; property: "shake"; to: 12; duration: 55 }
            NumberAnimation { target: pass; property: "shake"; to: -9; duration: 75 }
            NumberAnimation { target: pass; property: "shake"; to: 5; duration: 70 }
            NumberAnimation { target: pass; property: "shake"; to: 0; duration: 90; easing.type: Easing.OutCubic }
        }

        // Texto de ajuda ou bolinhas (ou a senha, com o olhinho)
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: line.top
            anchors.bottomMargin: 12
            visible: !pass.typing
            text: pass.failed ? I18n.t("Senha incorreta").toLowerCase() : I18n.t("Digite a senha").toLowerCase()
            font.family: m.thin
            font.pixelSize: 13
            font.letterSpacing: 2
            color: pass.failed ? "#ff8a80" : m.faint
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: line.top
            anchors.bottomMargin: 15
            spacing: 9
            visible: pass.typing && !m.lock.reveal
            opacity: m.lock.checking ? 0.4 : 1
            Behavior on opacity { NumberAnimation { duration: 200 } }
            Repeater {
                model: Math.min(m.lock.password.length, 16)
                Rectangle {
                    width: 6; height: 6; radius: 3
                    color: m.ink
                    scale: 0
                    Component.onCompleted: scale = 1
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: line.top
            anchors.bottomMargin: 10
            width: parent.width
            visible: pass.typing && m.lock.reveal
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideLeft
            text: m.lock.password
            font.family: m.thin
            font.pixelSize: 16
            font.letterSpacing: 1
            color: m.ink
        }
        // A linha: acende ao digitar, vermelha ao errar
        Rectangle {
            id: line
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            height: 1
            width: pass.typing ? parent.width : parent.width * 0.55
            color: pass.failed ? "#ff8a80" : pass.typing ? "#e6ffffff" : "#4dffffff"
            Behavior on width { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Kit.durBase } }
        }
        // Olhinho, discreto, à direita da linha
        Text {
            anchors.left: line.right
            anchors.leftMargin: 14
            anchors.verticalCenter: line.verticalCenter
            anchors.verticalCenterOffset: -18
            visible: pass.typing
            text: String.fromCodePoint(m.lock.reveal ? 0xF0209 : 0xF0208)
            font.family: m.glyphs
            font.pixelSize: 15
            color: eye.containsMouse ? m.ink : m.faint
            MouseArea {
                id: eye
                anchors.fill: parent; anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { m.lock.reveal = !m.lock.reveal; m.focusPassword() }
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.IBeamCursor
            onClicked: m.focusPassword()
        }
    }

    // Rosto: uma palavra só, embaixo da linha
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: pass.bottom
        anchors.topMargin: 18
        readonly property string mode: m.lock.faceState
        opacity: mode === "idle" ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 250 } }
        text: mode === "success" ? I18n.t("Reconhecido").toLowerCase()
            : mode === "failed" ? I18n.t("Rosto não reconhecido").toLowerCase()
            : I18n.t("Olhe para a câmera ou digite a senha").toLowerCase()
        font.family: m.thin
        font.pixelSize: 12
        font.letterSpacing: 2
        color: mode === "success" ? "#a5d6a7" : m.faint
        SequentialAnimation on opacity {
            running: m.lock.faceState === "scanning"
            loops: Animation.Infinite
            NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
        }
        TapHandler { onTapped: m.lock.startFace() }
    }

    // ---------- Música: só texto, no canto ----------
    Row {
        readonly property var player: Media.player
        visible: LockLook.prefs.music && player !== null && (player.trackTitle ?? "") !== ""
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: Math.round(m.hh * 0.045)
        spacing: 12
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: String.fromCodePoint(Media.playing ? 0xF03E4 : 0xF040A)
            font.family: m.glyphs
            font.pixelSize: 15
            color: play.containsMouse ? m.ink : m.dim
            MouseArea {
                id: play
                anchors.fill: parent; anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { parent.parent.player?.togglePlaying(); m.focusPassword() }
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, m.width * 0.3)
            elide: Text.ElideRight
            text: (parent.player?.trackTitle ?? "") + ((parent.player?.trackArtist ?? "") ? "  —  " + parent.player.trackArtist : "")
            font.family: m.thin
            font.pixelSize: 12
            font.letterSpacing: 1
            color: m.dim
        }
    }
}
