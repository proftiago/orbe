// Visual da tela de bloqueio (um por monitor; também usado na prévia).
// Ilha no topo = Face ID (cresce enquanto procura o rosto, vira ✓ ao
// reconhecer); relógio grande; senha numa pílula preta; player embaixo.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../services"

Item {
    id: content
    required property var lock
    property var screenRef: null
    property bool preview: false
    signal closeRequested()

    readonly property bool leaving: lock.unlocking
    property bool shown: false
    Component.onCompleted: { shown = true; input.forceActiveFocus() }

    readonly property color accent: ShellState.accent
    readonly property color green: ShellState.green
    readonly property color red: ShellState.red
    readonly property string glyphs: "JetBrainsMono Nerd Font"

    // ---------- StandBy (como o iPhone de lado carregando) ----------
    // Bloqueado, na tomada e 1 minuto sem mexer: relógio grande, agenda e clima.
    // À noite fica vermelho-escuro. Mexer o mouse ou uma tecla volta ao normal.
    property bool idleLong: false
    readonly property bool standby: (content.preview && content.lock.standbyDemo)
                                    || (!content.preview && !Laptop.onBattery && idleLong)
    function wake() { idleLong = false; standbyTimer.restart() }
    Timer { id: standbyTimer; interval: 60000; running: !content.preview; onTriggered: content.idleLong = true }
    readonly property bool nightTint: Night.active || clock.date.getHours() >= 22 || clock.date.getHours() < 6

    // ---------- Efeito profundidade (hypr/scripts/orbe-depth) ----------
    // Se o wallpaper tem um assunto bem definido, o relógio fica atrás dele
    // (como no iOS) e o wallpaper aparece nítido. Senão, o fundo desfocado de sempre.
    property var depth: null
    readonly property bool depthOn: !LockLook.orb && !LockLook.minimal && WallDay.depth && depth !== null && depth.good === true
    Process {
        running: true
        command: [Paths.lib + "/orbe-depth", ShellState.wallpaperFor(content.screenRef?.name ?? "")]
        stdout: StdioCollector { onStreamFinished: { try { content.depth = JSON.parse(text) } catch (e) {} } }
    }

    // ---------- Fundo: wallpaper desfocado e escurecido ----------
    Image {
        id: wall
        anchors.fill: parent
        // O wallpaper desta tela (cada monitor pode ter o seu)
        source: "file://" + ShellState.wallpaperFor(content.screenRef?.name ?? "")
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 1920
        cache: false
        asynchronous: true
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: wall
        blurEnabled: true
        blur: content.depthOn ? 0 : LockLook.minimal ? 0.75 : 1.0
        blurMax: 64
        brightness: content.depthOn ? -0.08 : LockLook.orb ? -0.3 : LockLook.minimal ? -0.06 : -0.18
        saturation: content.depthOn ? 0 : LockLook.minimal ? 0.1 : 0.15
        Behavior on blur { NumberAnimation { duration: 400 } }
        opacity: content.shown ? 1 : 0
        scale: content.shown ? 1 : 1.06
        Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#66000000" }
            GradientStop { position: 0.45; color: "#1a000000" }
            GradientStop { position: 1.0; color: "#99000000" }
        }
    }

    // Mexer o mouse tenta o rosto de novo; clicar devolve o foco à senha
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: { content.lock.poke(); content.wake() }
        onClicked: input.forceActiveFocus()
    }

    // ---------- Tudo que sai na animação de desbloqueio ----------
    Item {
        id: stage
        anchors.fill: parent
        opacity: content.shown && !content.leaving ? 1 : 0
        property real shift: !content.shown ? 30 : content.leaving ? -40 : 0
        transform: Translate { y: stage.shift }
        Behavior on opacity { NumberAnimation { duration: content.leaving ? 380 : 550; easing.type: Easing.OutCubic } }
        Behavior on shift { NumberAnimation { duration: content.leaving ? 420 : 700; easing.type: Easing.OutCubic } }

        // Campo de senha invisível (as bolinhas aparecem na pílula ou no anel do orbe)
        TextInput {
            id: input
            width: 1; height: 1
            opacity: 0
            focus: true
            echoMode: TextInput.Password
            onTextChanged: {
                if (text !== content.lock.password) content.lock.password = text
                if (text.length) content.lock.passFailed = false
                content.lock.poke()
            }
            onAccepted: content.lock.submit()
            Keys.onPressed: e => {
                content.lock.poke(); content.wake()
                // Ctrl+Shift+H: mostrar/esconder a senha (o mesmo do olhinho)
                if (e.key === Qt.Key_H && (e.modifiers & Qt.ControlModifier) && (e.modifiers & Qt.ShiftModifier)) {
                    content.lock.reveal = !content.lock.reveal; e.accepted = true
                }
            }
            Keys.onEscapePressed: {
                if (content.preview && !text.length) content.closeRequested()
                text = ""
            }
        }

        // ---------- Ilha / Face ID ----------
        Rectangle {
            id: island
            visible: !LockLook.minimal
            z: 3   // por cima do recorte do efeito profundidade
            readonly property string mode: content.lock.faceState
            readonly property bool big: false   // o aviso do rosto fica embaixo da senha (discreto, estilo macOS)
            property bool showFail: false
            anchors.horizontalCenter: parent.horizontalCenter
            y: 6
            width: big ? 76 : failRow.visible ? failRow.implicitWidth + 36 : 58
            height: big ? 76 : 34
            radius: Math.min(height / 2, 24)
            color: ShellState.panel
            property real shake: 0
            transform: Translate { x: island.shake }

            Behavior on width { SpringAnimation { spring: 3.5; damping: ShellState.reduceMotion ? 1 : 0.3; epsilon: 0.25 } }
            Behavior on height { SpringAnimation { spring: 3.5; damping: ShellState.reduceMotion ? 1 : 0.3; epsilon: 0.25 } }

            onModeChanged: {
                if (false) { showFail = true; failHide.restart(); islandShake.restart() }
                else showFail = false
            }
            Timer { id: failHide; interval: 2600; onTriggered: island.showFail = false }
            SequentialAnimation {
                id: islandShake
                NumberAnimation { target: island; property: "shake"; to: 10; duration: 60 }
                NumberAnimation { target: island; property: "shake"; to: -8; duration: 80 }
                NumberAnimation { target: island; property: "shake"; to: 5; duration: 70 }
                NumberAnimation { target: island; property: "shake"; to: 0; duration: 90; easing.type: Easing.OutCubic }
            }

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#80000000"
                shadowBlur: 1.0
                blurMax: 24
                shadowVerticalOffset: 8
            }

            // Face ID grande
            FaceIcon {
                id: face
                anchors.centerIn: parent
                width: 32; height: 32
                mode: island.mode
                tint: island.mode === "success" ? content.green : content.accent
                opacity: island.big ? 1 : 0
                scale: island.big ? 1 : 0.4
                Behavior on opacity { NumberAnimation { duration: 260 } }
                Behavior on scale { SpringAnimation { spring: 5; damping: ShellState.reduceMotion ? 1 : 0.28 } }

                // "respira" enquanto procura
                SequentialAnimation on lineWidth {
                    running: island.mode === "scanning"
                    loops: Animation.Infinite
                    NumberAnimation { to: 2.4; duration: 650; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.7; duration: 650; easing.type: Easing.InOutSine }
                }
                onLineWidthChanged: requestPaint()
            }

            // Ilha pequena: cadeado (+ aviso quando o rosto falha)
            Row {
                id: failRow
                anchors.centerIn: parent
                spacing: 8
                visible: island.showFail && !island.big
                opacity: island.big ? 0 : 1
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: String.fromCodePoint(0xF033E)
                    font.family: content.glyphs
                    font.pixelSize: 15
                    color: content.red
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.t("Rosto não reconhecido")
                    font.family: ShellState.uiFont
                    font.pixelSize: 13
                    color: ShellState.fg
                }
            }
            Text {
                anchors.centerIn: parent
                visible: !failRow.visible
                opacity: island.big ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 200 } }
                text: String.fromCodePoint(island.mode === "success" ? 0xF033F : 0xF033E)
                font.family: content.glyphs
                font.pixelSize: 15
                color: ShellState.fg
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (content.preview) {   // prévia: percorre os estados
                        const order = ["idle", "scanning", "success", "failed"]
                        content.lock.faceState = order[(order.indexOf(content.lock.faceState) + 1) % order.length]
                    } else {
                        content.lock.startFace()
                    }
                    input.forceActiveFocus()
                }
            }
        }

        // ---------- Data e hora ----------
        SystemClock { id: clock; precision: SystemClock.Minutes }
        // Fonte, tamanho, posição e estilo vêm de Configurações › Tela de bloqueio (LockLook)
        LockClock {
            id: clockBox
            visible: !LockLook.orb && !LockLook.minimal
            now: clock.date
            screenHeight: content.height
            // O que sobra entre o topo e a senha (com os widgets embaixo)
            maxHeight: field.y - content.height * 0.05 - widgets.height - 44
            x: LockLook.left ? parent.width * 0.08 : (parent.width - width) / 2
            // Posição automática: no efeito profundidade, a altura que deixa o assunto cobrindo parte das horas
            // Nunca desce até a senha: relógio + widgets cabem acima dela
            y: Math.max(parent.height * 0.05, Math.min(
                parent.height * LockLook.clockY(content.depthOn ? content.depth.clockY : -1)
                    - (LockLook.position === "auto" && content.depthOn ? 22 : 0),
                field.y - height - widgets.height - 34))
        }

        // Recorte do assunto por cima do relógio (alinhado com o fundo)
        Image {
            z: 1
            anchors.fill: parent
            visible: content.depthOn
            source: content.depthOn ? "file://" + content.depth.cutout : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 1920
            asynchronous: true
            cache: false
            scale: content.shown ? 1 : 1.06
            Behavior on scale { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
            transform: Translate { y: -stage.shift }   // não acompanha a animação do resto
        }

        // Widgets embaixo do relógio (como no iPhone): clima, próximo compromisso, bateria
        LockWidgets {
            id: widgets
            visible: !LockLook.minimal
            z: 2
            now: clock.date
            plain: LockLook.orb
            x: LockLook.left && !LockLook.orb ? clockBox.x : (parent.width - width) / 2
            y: LockLook.orb ? orbView.y + orbView.height + 28 : clockBox.y + clockBox.height + 10
        }

        // ---------- Visual Orbe: um orbe de luz respirando no centro ----------
        LockOrb {
            id: orbView
            z: 2
            visible: LockLook.orb
            lock: content.lock
            now: clock.date
            screenHeight: content.height
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.47 - height / 2)
            onActivated: {
                if (content.lock.password.length) content.lock.submit()
                else if (!content.preview) content.lock.startFace()
                input.forceActiveFocus()
            }
        }

        // ---------- Visual Minimal: hora fina e senha numa linha ----------
        LockMinimal {
            z: 2
            anchors.fill: parent
            visible: LockLook.minimal
            lock: content.lock
            now: clock.date
            onFocusPassword: input.forceActiveFocus()
        }

        // ---------- Senha ----------
        Rectangle {
            id: field
            z: 2
            visible: !LockLook.orb && !LockLook.minimal
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.62
            width: 300; height: 52
            radius: height / 2
            color: "#e6000000"
            property real shake: 0
            transform: Translate { x: field.shake }

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#80000000"
                shadowBlur: 1.0
                blurMax: 24
                shadowVerticalOffset: 8
            }

            Connections {
                target: content.lock
                function onPassFailedChanged() { if (content.lock.passFailed) fieldShake.restart() }
            }
            SequentialAnimation {
                id: fieldShake
                NumberAnimation { target: field; property: "shake"; to: 14; duration: 55 }
                NumberAnimation { target: field; property: "shake"; to: -11; duration: 75 }
                NumberAnimation { target: field; property: "shake"; to: 7; duration: 70 }
                NumberAnimation { target: field; property: "shake"; to: -3; duration: 60 }
                NumberAnimation { target: field; property: "shake"; to: 0; duration: 80; easing.type: Easing.OutCubic }
            }

            Connections {
                target: content.lock
                function onPasswordChanged() { if (input.text !== content.lock.password) input.text = content.lock.password }
            }

            // Bolinhas da senha
            Row {
                id: dots
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: -12
                spacing: 7
                opacity: content.lock.checking ? 0.45 : 1
                Behavior on opacity { NumberAnimation { duration: 200 } }
                Repeater {
                    model: content.lock.reveal ? 0 : Math.min(content.lock.password.length, 18)
                    Rectangle {
                        width: 9; height: 9; radius: 4.5
                        color: ShellState.mono ? "#ffffff" : content.accent
                        scale: 0
                        Component.onCompleted: scale = 1
                        Behavior on scale { SpringAnimation { spring: 5; damping: ShellState.reduceMotion ? 1 : 0.28 } }
                    }
                }
            }
            // Senha à mostra (olhinho)
            Text {
                visible: content.lock.reveal && content.lock.password.length > 0
                anchors.verticalCenter: parent.verticalCenter
                x: 50; width: parent.width - 100
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideLeft   // senha longa: mostra o fim (o que acabou de digitar)
                text: content.lock.password
                font.family: ShellState.uiFont
                font.pixelSize: 16
                color: "#ffffff"
                opacity: content.lock.checking ? 0.45 : 1
            }
            // Olhinho: mostrar/esconder a senha
            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                width: 38; height: 38; radius: 19
                color: eyeArea.containsMouse ? "#26ffffff" : "transparent"
                opacity: content.lock.password.length ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
                Text {
                    anchors.centerIn: parent
                    text: String.fromCodePoint(content.lock.reveal ? 0xF0209 : 0xF0208)   // olho riscado / olho
                    font.family: content.glyphs
                    font.pixelSize: 17
                    color: "#b3ffffff"
                }
                MouseArea {
                    id: eyeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { content.lock.reveal = !content.lock.reveal; input.forceActiveFocus() }
                }
            }
            Text {
                anchors.centerIn: parent
                visible: content.lock.password.length === 0
                text: content.lock.passFailed ? I18n.t("Senha incorreta") : I18n.t("Digite a senha")
                font.family: ShellState.uiFont
                font.pixelSize: 14
                color: content.lock.passFailed ? content.red : "#80ffffff"
            }

            // Botão de enviar
            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                width: 38; height: 38; radius: 19
                color: content.accent
                opacity: content.lock.password.length ? 1 : 0
                scale: content.lock.password.length ? 1 : 0.6
                Behavior on opacity { NumberAnimation { duration: 180 } }
                Behavior on scale { SpringAnimation { spring: 5; damping: ShellState.reduceMotion ? 1 : 0.28 } }
                Text {
                    anchors.centerIn: parent
                    text: String.fromCodePoint(0xF0054)   // seta para a direita
                    font.family: content.glyphs
                    font.pixelSize: 18
                    color: ShellState.onAccent
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: content.lock.submit()
                }
            }
        }


        // Aviso do rosto embaixo da senha, discreto como o "Touch ID" do macOS
        Row {
            id: faceHint
            z: 2
            visible: !LockLook.orb && !LockLook.minimal
            readonly property string mode: content.lock.faceState
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: field.bottom
            anchors.topMargin: 16
            spacing: 7
            opacity: mode === "idle" ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 250 } }
            FaceIcon {
                id: hintIcon
                anchors.verticalCenter: parent.verticalCenter
                width: 15; height: 15
                lineWidth: 1.4
                mode: faceHint.mode
                tint: faceHint.mode === "success" ? ShellState.green : faceHint.mode === "failed" ? "#99ffffff" : content.accent
                SequentialAnimation on opacity {
                    running: faceHint.mode === "scanning"
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 800; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 800; easing.type: Easing.InOutSine }
                    onRunningChanged: if (!running) hintIcon.opacity = 1
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: faceHint.mode === "success" ? I18n.t("Reconhecido")
                    : faceHint.mode === "failed" ? I18n.t("Rosto não reconhecido · mexa o mouse para tentar de novo")
                    : I18n.t("Olhe para a câmera ou digite a senha")
                font.family: ShellState.uiFont
                font.pixelSize: 12
                color: "#b3ffffff"
            }
            TapHandler { cursorShape: Qt.PointingHandCursor; onTapped: content.lock.startFace() }
        }

        // ---------- Tocando agora ----------
        Rectangle {
            id: media
            z: 2
            readonly property var player: Media.player
            visible: !LockLook.minimal && LockLook.prefs.music && player !== null && (player.trackTitle ?? "") !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 40
            width: Math.min(mediaRow.implicitWidth + 20, 420)
            height: 52
            radius: height / 2
            color: "#e6000000"

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#80000000"
                shadowBlur: 1.0
                blurMax: 24
                shadowVerticalOffset: 8
            }

            Row {
                id: mediaRow
                anchors.verticalCenter: parent.verticalCenter
                x: 10
                spacing: 12
                Rectangle {
                    width: 34; height: 34; radius: 17
                    color: "#222222"
                    clip: true
                    Image {
                        anchors.fill: parent
                        source: Media.artOf(media.player)
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 68
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: artMask
                        }
                    }
                    Rectangle { id: artMask; anchors.fill: parent; radius: 17; visible: false; layer.enabled: true }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(Math.max(title.implicitWidth, artist.implicitWidth), 290)
                    Text {
                        id: title
                        width: parent.width
                        text: media.player?.trackTitle ?? ""
                        elide: Text.ElideRight
                        font.family: ShellState.uiFont
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: ShellState.fg
                    }
                    Text {
                        id: artist
                        width: parent.width
                        text: media.player?.trackArtist ?? ""
                        visible: text !== ""
                        elide: Text.ElideRight
                        font.family: ShellState.uiFont
                        font.pixelSize: 12
                        color: "#99ffffff"
                    }
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34; height: 34; radius: 17
                    color: playArea.containsMouse ? "#26ffffff" : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: String.fromCodePoint(Media.playing ? 0xF03E4 : 0xF040A)
                        font.family: content.glyphs
                        font.pixelSize: 18
                        color: ShellState.fg
                    }
                    MouseArea {
                        id: playArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { media.player?.togglePlaying(); input.forceActiveFocus() }
                    }
                }
            }
        }

        Text {
            visible: content.preview
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 16
            text: I18n.t("Pré-visualização · Esc para sair")
            font.family: ShellState.uiFont
            font.pixelSize: 12
            color: "#66ffffff"
        }
    }

    // ---------- StandBy ----------
    Rectangle {
        id: standbyView
        anchors.fill: parent
        z: 50
        color: ShellState.bg
        opacity: content.standby ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 700; easing.type: Easing.InOutSine } }
        readonly property color ink: content.nightTint ? "#b3261e" : "#ffffff"
        readonly property color soft: content.nightTint ? "#7a1c16" : ShellState.textDim
        MouseArea { anchors.fill: parent; hoverEnabled: true; onPositionChanged: content.wake(); onClicked: content.wake() }

        Row {
            anchors.centerIn: parent
            spacing: parent.width * 0.06
            // Relógio grande
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    text: ShellState.clock24 ? clock.date.toLocaleString(I18n.locale, "HH:mm")
                        : ((clock.date.getHours() % 12) || 12) + clock.date.toLocaleString(I18n.locale, ":mm")
                    color: standbyView.ink
                    font.family: ShellState.uiFont
                    font.pixelSize: Math.round(content.height * 0.3)
                    font.weight: Font.Light
                    font.letterSpacing: -4
                }
                Text {
                    leftPadding: 10
                    text: {
                        const s = clock.date.toLocaleDateString(I18n.locale, I18n.isPortuguese ? "dddd, d 'de' MMMM" : "dddd, MMMM d")
                        return s.charAt(0).toUpperCase() + s.slice(1)
                    }
                    color: standbyView.soft
                    font.family: ShellState.uiFont
                    font.pixelSize: Math.round(content.height * 0.035)
                }
            }
            // Clima e próximos compromissos
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: content.width * 0.3
                spacing: content.height * 0.025
                Row {
                    visible: Info.weather !== null
                    spacing: 14
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Info.weather ? Info.glyph(Info.weather.code, Info.weather.day) : ""
                        color: content.nightTint ? standbyView.ink : content.accent
                        font.family: content.glyphs; font.pixelSize: Math.round(content.height * 0.07)
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            text: Info.weather ? Info.weather.temp + "°" : ""
                            color: standbyView.ink
                            font.family: ShellState.uiFont; font.pixelSize: Math.round(content.height * 0.055)
                        }
                        Text {
                            text: Info.weather ? Info.weather.desc + " · ↑" + Info.weather.max + "° ↓" + Info.weather.min + "°" : ""
                            color: standbyView.soft
                            font.family: ShellState.uiFont; font.pixelSize: Math.round(content.height * 0.022)
                        }
                    }
                }
                Repeater {
                    model: {
                        const now = clock.date.getTime()
                        return Info.events.filter(e => !e.allDay && e.end > now).slice(0, 3)
                    }
                    Row {
                        required property var modelData
                        spacing: 12
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 4; height: content.height * 0.04; radius: 2
                            color: clock.date.getTime() >= parent.modelData.start ? content.green : (content.nightTint ? standbyView.ink : content.accent)
                        }
                        Column {
                            Text {
                                text: new Date(parent.parent.modelData.start).toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
                                color: standbyView.soft
                                font.family: ShellState.uiFont; font.pixelSize: Math.round(content.height * 0.02)
                            }
                            Text {
                                width: content.width * 0.27
                                elide: Text.ElideRight
                                text: parent.parent.modelData.title
                                color: standbyView.ink
                                font.family: ShellState.uiFont; font.pixelSize: Math.round(content.height * 0.03)
                            }
                        }
                    }
                }
            }
        }
    }
}
