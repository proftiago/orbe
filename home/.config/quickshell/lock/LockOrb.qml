// Visual "Orbe" da tela de bloqueio (LockLook.layout = "orb"): a data em cima,
// um orbe de luz na cor de destaque respirando no centro com a hora dentro e,
// em volta dele, um anel fino onde a senha vira pontinhos acesos.
//   rosto procurando = o anel pulsa · reconhecido = tudo fica verde
//   senha errada = o orbe treme e o anel pisca em vermelho
// Clicar no orbe: com senha digitada, entra; sem senha, tenta o rosto.
import QtQuick
import QtQuick.Shapes
import "../services"

Item {
    id: orb
    required property var lock
    required property date now
    required property real screenHeight
    signal activated()

    readonly property real d: Math.round(Math.min(screenHeight * 0.4, 400))   // diâmetro do orbe
    readonly property real ringR: d / 2 + 22
    readonly property string face: lock.faceState
    readonly property bool ok: face === "success"
    readonly property color glow: ok ? ShellState.green : lock.passFailed ? ShellState.red : ShellState.mono ? "#ffffff" : ShellState.accent

    width: ringR * 2 + 40
    height: dateText.height + 34 + ringR * 2 + 20

    // ---------- Data ----------
    Text {
        id: dateText
        anchors.horizontalCenter: parent.horizontalCenter
        visible: LockLook.prefs.date
        text: {
            const s = orb.now.toLocaleDateString(I18n.locale, I18n.isPortuguese ? "dddd, d 'de' MMMM" : "dddd, MMMM d")
            return s.charAt(0).toUpperCase() + s.slice(1)
        }
        font.family: ShellState.uiFont
        font.pixelSize: Math.max(15, Math.round(orb.screenHeight * 0.022))
        font.letterSpacing: 1.5
        color: "#d9ffffff"
    }

    // ---------- Orbe ----------
    Item {
        id: core
        width: orb.ringR * 2; height: width
        anchors.horizontalCenter: parent.horizontalCenter
        y: dateText.height + 34
        property real shake: 0
        transform: Translate { x: core.shake }
        readonly property real c: width / 2

        // Respira devagar (mais rápido enquanto procura o rosto)
        property real breath: 0
        SequentialAnimation on breath {
            loops: Animation.Infinite
            NumberAnimation { to: 1; duration: orb.face === "scanning" ? 900 : 3200; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0; duration: orb.face === "scanning" ? 900 : 3200; easing.type: Easing.InOutSine }
        }

        // Halo de luz em volta
        Shape {
            anchors.centerIn: parent
            width: orb.d * 1.9; height: width
            scale: 0.94 + 0.08 * core.breath
            opacity: 0.55 + 0.35 * core.breath
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 0; strokeColor: "transparent"
                fillGradient: RadialGradient {
                    centerX: orb.d * 0.95; centerY: orb.d * 0.95; centerRadius: orb.d * 0.95
                    focalX: centerX; focalY: centerY
                    GradientStop { position: 0.42; color: Qt.alpha(orb.glow, 0.32) }
                    GradientStop { position: 0.7; color: Qt.alpha(orb.glow, 0.08) }
                    GradientStop { position: 1; color: Qt.alpha(orb.glow, 0) }
                }
                PathAngleArc { centerX: orb.d * 0.95; centerY: orb.d * 0.95; radiusX: orb.d * 0.95; radiusY: orb.d * 0.95; startAngle: 0; sweepAngle: 360 }
            }
        }

        // Esfera: vidro escuro com luz de cima à esquerda e a cor subindo de baixo
        Shape {
            id: sphere
            anchors.centerIn: parent
            width: orb.d; height: width
            preferredRendererType: Shape.CurveRenderer
            readonly property real r: width / 2
            ShapePath {
                strokeWidth: 0; strokeColor: "transparent"
                fillGradient: RadialGradient {
                    centerX: sphere.r * 0.7; centerY: sphere.r * 0.55; centerRadius: sphere.r * 1.55
                    focalX: centerX; focalY: centerY
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.16) }
                    GradientStop { position: 0.45; color: Qt.rgba(0, 0, 0, 0.32) }
                    GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.62) }
                }
                PathAngleArc { centerX: sphere.r; centerY: sphere.r; radiusX: sphere.r; radiusY: sphere.r; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeWidth: 0; strokeColor: "transparent"
                fillGradient: RadialGradient {
                    centerX: sphere.r * 1.15; centerY: sphere.r * 2.05; centerRadius: sphere.r * 1.1
                    focalX: centerX; focalY: centerY
                    GradientStop { position: 0; color: Qt.alpha(orb.glow, 0.55) }
                    GradientStop { position: 1; color: Qt.alpha(orb.glow, 0) }
                }
                PathAngleArc { centerX: sphere.r; centerY: sphere.r; radiusX: sphere.r; radiusY: sphere.r; startAngle: 0; sweepAngle: 360 }
            }
            // Contorno de luz
            ShapePath {
                strokeWidth: 1.2
                strokeColor: Qt.rgba(1, 1, 1, 0.14)
                fillColor: "transparent"
                PathAngleArc { centerX: sphere.r; centerY: sphere.r; radiusX: sphere.r - 0.6; radiusY: sphere.r - 0.6; startAngle: 0; sweepAngle: 360 }
            }
        }
        // Brilho: um reflexo oval e suave
        Shape {
            x: core.c - orb.d * 0.33; y: core.c - orb.d * 0.43
            width: orb.d * 0.4; height: orb.d * 0.2
            rotation: -26
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 0; strokeColor: "transparent"
                fillGradient: RadialGradient {
                    centerX: orb.d * 0.2; centerY: orb.d * 0.1; centerRadius: orb.d * 0.2
                    focalX: centerX; focalY: centerY
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.2) }
                    GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
                }
                PathAngleArc { centerX: orb.d * 0.2; centerY: orb.d * 0.1; radiusX: orb.d * 0.2; radiusY: orb.d * 0.1; startAngle: 0; sweepAngle: 360 }
            }
        }

        // Hora dentro do orbe
        Text {
            id: time
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -orb.d * 0.04
            text: ShellState.clock24 ? orb.now.toLocaleString(I18n.locale, "HH:mm")
                : ((orb.now.getHours() % 12) || 12) + orb.now.toLocaleString(I18n.locale, ":mm")
            font.family: LockLook.font
            font.weight: LockLook.weight
            font.pixelSize: Math.round(orb.d * 0.25)
            font.letterSpacing: -1
            color: "#ffffff"
        }
        // Dica embaixo da hora
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: time.bottom
            anchors.topMargin: orb.d * 0.015
            width: orb.d * 0.7
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: orb.ok ? I18n.t("Reconhecido")
                : orb.lock.passFailed ? I18n.t("Senha incorreta")
                : orb.lock.checking ? I18n.t("Conferindo…")
                : orb.lock.password.length && orb.lock.reveal ? orb.lock.password
                : orb.lock.password.length ? I18n.t("Enter para entrar")
                : orb.face === "scanning" ? I18n.t("Olhe para a câmera")
                : orb.face === "failed" ? I18n.t("Rosto não reconhecido")
                : I18n.t("Digite a senha")
            font.family: ShellState.uiFont
            font.pixelSize: Math.max(12, Math.round(orb.d * 0.036))
            color: orb.lock.passFailed ? "#ff8a80" : orb.lock.reveal && orb.lock.password.length ? "#ffffff" : "#a6ffffff"
        }
        // Olhinho embaixo da dica: mostrar/esconder a senha
        Text {
            id: orbEye
            z: 5   // por cima do clique do orbe
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: time.bottom
            anchors.topMargin: orb.d * 0.015 + Math.max(12, Math.round(orb.d * 0.036)) + 10
            visible: orb.lock.password.length > 0 && !orb.lock.checking
            text: String.fromCodePoint(orb.lock.reveal ? 0xF0209 : 0xF0208)   // olho riscado / olho
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: Math.max(15, Math.round(orb.d * 0.045))
            color: orbEyeArea.containsMouse ? "#ffffff" : "#80ffffff"
            MouseArea {
                id: orbEyeArea
                anchors.fill: parent; anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: orb.lock.reveal = !orb.lock.reveal
            }
        }

        // Anel fino em volta: trilho + pontinhos da senha
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            opacity: orb.face === "scanning" ? 0.4 + 0.6 * core.breath : 1
            ShapePath {
                strokeWidth: 1
                strokeColor: orb.lock.passFailed || orb.ok ? Qt.alpha(orb.glow, 0.7) : Qt.rgba(1, 1, 1, 0.14)
                fillColor: "transparent"
                PathAngleArc { centerX: core.c; centerY: core.c; radiusX: orb.ringR; radiusY: orb.ringR; startAngle: 0; sweepAngle: 360 }
            }
        }
        Repeater {
            model: Math.min(orb.lock.password.length, 30)
            Item {
                required property int index
                // Do topo, em sentido horário, 12° entre um e outro
                readonly property real a: (-90 + index * 12) * Math.PI / 180
                x: core.c + orb.ringR * Math.cos(a) - 6
                y: core.c + orb.ringR * Math.sin(a) - 6
                width: 12; height: 12
                opacity: orb.lock.checking ? 0.45 : 1
                Rectangle { anchors.centerIn: parent; width: 14; height: 14; radius: 7; color: Qt.alpha(orb.glow, 0.3) }
                Rectangle {
                    anchors.centerIn: parent
                    width: 7; height: 7; radius: 3.5
                    color: orb.glow
                    scale: 0
                    Component.onCompleted: scale = 1
                    Behavior on scale { SpringAnimation { spring: 5; damping: ShellState.reduceMotion ? 1 : 0.28 } }
                }
            }
        }

        MouseArea {
            anchors.centerIn: parent
            width: orb.d; height: width
            cursorShape: Qt.PointingHandCursor
            onClicked: orb.activated()
        }

        // Senha errada: o orbe treme
        Connections {
            target: orb.lock
            function onPassFailedChanged() { if (orb.lock.passFailed) shakeAnim.restart() }
        }
        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: core; property: "shake"; to: 14; duration: 55 }
            NumberAnimation { target: core; property: "shake"; to: -11; duration: 75 }
            NumberAnimation { target: core; property: "shake"; to: 7; duration: 70 }
            NumberAnimation { target: core; property: "shake"; to: -3; duration: 60 }
            NumberAnimation { target: core; property: "shake"; to: 0; duration: 80; easing.type: Easing.OutCubic }
        }
    }
}
