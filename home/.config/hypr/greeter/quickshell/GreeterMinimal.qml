// Visual "Minimal" da tela de login: cópia do lock/LockMinimal.qml do shell,
// sem os serviços do Orbe (tudo chega por propriedades do shell.qml do greeter).
// Hora gigante e fina, data pequena e espaçada, uma linha discreta de
// informações (clima · resumo do dia sem nomes · bateria baixa) e a senha numa
// linha fina. A digitação continua no TextInput invisível do shell.qml.
import QtQuick

Item {
    id: m
    required property date now
    property string password: ""
    property bool checking: false
    property bool passFailed: false
    property bool reveal: false
    property string faceState: "idle"
    property string thin: "sans-serif"
    property bool clock24: true
    property real clockSize: 1
    property bool pt: true
    property bool showDate: true
    property var weather: null      // {temp, glyph}
    property var today: null        // {count, classes, first}
    property int battery: -1
    property bool charging: false
    property string userName: ""
    function t(a, b) { return pt ? a : b }
    signal focusPassword()
    signal toggleReveal()
    signal retryFace()

    readonly property string glyphs: "JetBrainsMono Nerd Font"
    readonly property color ink: "#ffffff"
    readonly property color dim: "#a6ffffff"
    readonly property color faint: "#66ffffff"
    readonly property real hh: height
    readonly property var loc: Qt.locale(pt ? "pt_BR" : "en_US")

    function fmtTime(d) {
        return clock24 ? d.toLocaleString(loc, "HH:mm") : ((d.getHours() % 12) || 12) + d.toLocaleString(loc, ":mm")
    }

    // ---------- Data, hora e informações ----------
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(m.hh * 0.40 - height / 2)
        spacing: 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: m.showDate
            text: m.now.toLocaleDateString(m.loc, m.pt ? "dddd  ·  d 'de' MMMM" : "dddd  ·  MMMM d").toLowerCase()
            font.family: m.thin
            font.pixelSize: Math.max(14, Math.round(m.hh * 0.019))
            font.letterSpacing: 3
            color: m.dim
            bottomPadding: Math.round(m.hh * 0.004)
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: m.fmtTime(m.now)
            font.family: m.thin
            font.pixelSize: Math.round(m.hh * 0.2 * Math.min(Math.max(m.clockSize, 0.7), 1.3))
            font.weight: Font.Thin
            font.letterSpacing: -Math.round(m.hh * 0.006)
            color: m.ink
            topPadding: -Math.round(font.pixelSize * 0.12)
            bottomPadding: -Math.round(font.pixelSize * 0.1)
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property var parts: {
                const p = []
                if (m.weather) p.push((m.weather.glyph ?? "") + "  " + m.weather.temp + "°")
                const d = m.today
                if (d && d.count > 0) {
                    const what = d.classes === d.count
                        ? d.count + (d.count === 1 ? m.t(" aula", " class") : m.t(" aulas", " classes"))
                        : d.count + (d.count === 1 ? m.t(" compromisso", " event") : m.t(" compromissos", " events"))
                    p.push(what + "  " + m.fmtTime(new Date(d.first)))
                }
                if (m.battery >= 0 && m.battery <= 20 && !m.charging) p.push("󰂃  " + m.battery + "%")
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
        readonly property bool typing: m.password.length > 0

        Connections {
            target: m
            function onPassFailedChanged() { if (m.passFailed) shakeAnim.restart() }
        }
        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: pass; property: "shake"; to: 12; duration: 55 }
            NumberAnimation { target: pass; property: "shake"; to: -9; duration: 75 }
            NumberAnimation { target: pass; property: "shake"; to: 5; duration: 70 }
            NumberAnimation { target: pass; property: "shake"; to: 0; duration: 90; easing.type: Easing.OutCubic }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: line.top
            anchors.bottomMargin: 12
            visible: !pass.typing
            text: m.passFailed ? m.t("senha incorreta", "wrong password") : m.t("digite a senha", "enter password")
            font.family: m.thin
            font.pixelSize: 13
            font.letterSpacing: 2
            color: m.passFailed ? "#ff8a80" : m.faint
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: line.top
            anchors.bottomMargin: 15
            spacing: 9
            visible: pass.typing && !m.reveal
            opacity: m.checking ? 0.4 : 1
            Behavior on opacity { NumberAnimation { duration: 200 } }
            Repeater {
                model: Math.min(m.password.length, 16)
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
            visible: pass.typing && m.reveal
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideLeft
            text: m.password
            font.family: m.thin
            font.pixelSize: 16
            font.letterSpacing: 1
            color: m.ink
        }
        Rectangle {
            id: line
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            height: 1
            width: pass.typing ? parent.width : parent.width * 0.55
            color: m.passFailed ? "#ff8a80" : pass.typing ? "#e6ffffff" : "#4dffffff"
            Behavior on width { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 250 } }
        }
        Text {
            anchors.left: line.right
            anchors.leftMargin: 14
            anchors.verticalCenter: line.verticalCenter
            anchors.verticalCenterOffset: -18
            visible: pass.typing
            text: String.fromCodePoint(m.reveal ? 0xF0209 : 0xF0208)
            font.family: m.glyphs
            font.pixelSize: 15
            color: eye.containsMouse ? m.ink : m.faint
            MouseArea {
                id: eye
                anchors.fill: parent; anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { m.toggleReveal(); m.focusPassword() }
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
        readonly property string mode: m.faceState
        opacity: mode === "idle" ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 250 } }
        text: mode === "success" ? m.t("reconhecido", "recognized")
            : mode === "failed" ? m.t("rosto não reconhecido", "face not recognized")
            : m.t("olhe para a câmera ou digite a senha", "look at the camera or enter password")
        font.family: m.thin
        font.pixelSize: 11
        font.letterSpacing: 2
        color: mode === "success" ? "#a5d6a7" : m.faint
        SequentialAnimation on opacity {
            running: m.faceState === "scanning"
            loops: Animation.Infinite
            NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
        }
        TapHandler { onTapped: m.retryFace() }
    }
}
