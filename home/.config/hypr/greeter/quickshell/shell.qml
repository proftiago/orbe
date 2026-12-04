// Tela de login (greeter do greetd), com a mesma cara da tela de bloqueio:
// wallpaper desfocado e, no visual Orbe, um orbe de luz com a hora e a senha
// em pontinhos no anel (GreeterOrb.qml); no clássico, relógio grande e pílula.
// O rosto (Howdy, no PAM do greetd) é tentado primeiro; se não reconhecer
// em alguns segundos, vale a senha. Clicar na ilha tenta o rosto de novo.
// Wallpaper, cor, fonte e usuário vêm de /var/lib/hypr-greeter, que a
// sessão do usuário atualiza (hypr/scripts/greeter-sync).
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Greetd

ShellRoot {
    id: root

    readonly property string shared: "/var/lib/hypr-greeter"

    // ---------- Dados da sessão do usuário ----------
    property var cfg: ({})
    FileView {
        id: cfgFile
        path: root.shared + "/theme.json"
        blockLoading: true
        printErrors: false
    }
    readonly property string user: cfg.user || "tiago"
    readonly property string displayName: cfg.name || user
    readonly property color accent: cfg.accent || "#8ab4f8"
    readonly property color onAccent: luminance(accent) > 0.45 ? "#000000" : "#ffffff"
    readonly property bool clock24: cfg.clock24 ?? true
    property string font: "sans-serif"
    function luminance(c) { return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b }

    // Fonte da interface copiada para a pasta compartilhada
    Instantiator {
        model: root.cfg.fontFiles ?? []
        delegate: FontLoader {
            required property string modelData
            source: "file://" + root.shared + "/fonts/" + modelData
            onStatusChanged: if (status === FontLoader.Ready && root.font === "sans-serif") root.font = name
        }
    }

    // Aparência da tela de bloqueio (Configurações › Tela de bloqueio), copiada
    // pelo greeter-sync; vazia = visual padrão
    readonly property var look: cfg.lock ?? ({})
    property string clockFont: ""
    readonly property string clockFamily: clockFont || font
    readonly property real clockSize: look.size ?? 1
    readonly property int clockWeight: look.weight === "bold" ? Font.Bold : look.weight === "regular" ? Font.Normal : Font.Light
    readonly property bool stacked: look.stacked === true
    readonly property bool clockLeft: look.position === "left"
    readonly property real clockY: ({ top: 0.08, middle: 0.26, left: 0.14 })[look.position] ?? 0.2
    // Visual "Orbe" (orbe de luz no centro, GreeterOrb.qml) ou o clássico
    readonly property bool orbLook: (look.layout ?? "orb") === "orb"
    // Visual "Minimal" (hora fina e senha numa linha, GreeterMinimal.qml)
    readonly property bool minimalLook: look.layout === "minimal"
    property bool reveal: false
    property string thinFont: ""
    Instantiator {
        model: root.cfg.thinFontFiles ?? []
        delegate: FontLoader {
            required property string modelData
            source: "file://" + root.shared + "/fonts/" + modelData
            onStatusChanged: if (status === FontLoader.Ready && root.thinFont === "") root.thinFont = name
        }
    }
    Instantiator {
        model: root.cfg.clockFont && root.cfg.clockFont !== root.cfg.font ? (root.cfg.clockFontFiles ?? []) : []
        delegate: FontLoader {
            required property string modelData
            source: "file://" + root.shared + "/fonts/" + modelData
            onStatusChanged: if (status === FontLoader.Ready && root.clockFont === "") root.clockFont = name
        }
    }
    // Resumo do dia SEM nomes (orbe-info grava em today.json): só se for de hoje
    property var today: null
    FileView {
        path: root.shared + "/today.json"
        blockLoading: true
        printErrors: false
        onLoaded: { try { const d = JSON.parse(text()); if (d && new Date(d.time * 1000).toDateString() === new Date().toDateString()) root.today = d } catch (e) {} }
    }

    // Clima da última sessão (Info.qml grava em weather.json); só se for recente
    property var weather: null
    FileView {
        path: root.shared + "/weather.json"
        blockLoading: true
        printErrors: false
        onLoaded: { try { const w = JSON.parse(text()); if (w && Date.now() / 1000 - (w.time ?? 0) < 3 * 3600) root.weather = w } catch (e) {} }
    }
    // Bateria (notebook)
    property int battery: -1
    property bool charging: false
    FileView { id: batCap; path: "/sys/class/power_supply/BAT0/capacity"; blockLoading: true; printErrors: false }
    FileView { id: batSt; path: "/sys/class/power_supply/BAT0/status"; blockLoading: true; printErrors: false }
    Timer {
        interval: 60000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: {
            batCap.reload(); batSt.reload()
            const c = parseInt(batCap.text()); root.battery = isNaN(c) ? -1 : c
            root.charging = /Charging|Full/.test(batSt.text())
        }
    }
    // Caps Lock (pelo Hyprland desta tela de login)
    property bool capsLock: false
    Process {
        id: capsProc
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { root.capsLock = JSON.parse(text).keyboards.some(k => k.capsLock) } catch (e) {} } }
    }
    Timer { interval: 600; running: !root.leaving; repeat: true; onTriggered: if (!capsProc.running) capsProc.running = true }

    // ---------- Textos (pt/en, pelo idioma do sistema) ----------
    readonly property bool pt: (Quickshell.env("LANG") || "").startsWith("pt")
    function t(pt, en) { return root.pt ? pt : en }

    // ---------- Autenticação (greetd) ----------
    property string faceState: "idle"      // idle | scanning | failed | success
    property string password: ""
    property bool awaiting: false          // o PAM está esperando a senha
    property string queued: ""             // senha digitada antes do PAM pedir
    property bool checking: false
    property bool passFailed: false
    property string errorText: ""
    property bool leaving: false

    function begin() {
        if (!Greetd.available || leaving) return
        awaiting = false
        faceState = "scanning"
        Greetd.createSession(root.user)
    }
    // Mexer o mouse depois de uma falha tenta o rosto de novo (teclas não,
    // para não atrapalhar quem está digitando a senha)
    property real lastFail: 0
    onFaceStateChanged: if (faceState === "failed") lastFail = Date.now()
    function poke() {
        if (faceState === "failed" && !password.length && !checking && Date.now() - lastFail > 2500) retryFace()
    }
    function retryFace() {
        if (leaving || faceState === "scanning") return
        Greetd.cancelSession()
        restart.restart()
    }
    Timer { id: restart; interval: 300; onTriggered: root.begin() }
    Component.onCompleted: {
        try { cfg = JSON.parse(cfgFile.text() || "{}") } catch (e) {}
        startTimer.start()
    }
    // Espera a câmera ficar livre (o áudio/vídeo do greeter sonda as câmeras ao abrir)
    Timer { id: startTimer; interval: 1500; onTriggered: root.begin() }

    function submit() {
        if (!password.length || leaving) return
        checking = true
        passFailed = false
        if (awaiting) { awaiting = false; Greetd.respond(password) }
        else queued = password
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (!responseRequired) return
            // Pediu senha: o rosto não foi reconhecido a tempo
            if (root.faceState === "scanning") root.faceState = "failed"
            if (root.queued.length) { Greetd.respond(root.queued); root.queued = "" }
            else root.awaiting = true
        }
        function onReadyToLaunch() {
            if (root.faceState === "scanning") root.faceState = "success"
            root.leaving = true
            launchTimer.start()
        }
        function onAuthFailure(message) {
            root.checking = false
            root.passFailed = true
            root.password = ""
            root.queued = ""
            root.awaiting = false
            restart.restart()
        }
        function onError(error) {
            root.checking = false
            root.errorText = error
            restart.restart()
        }
    }
    // Espera a animação de saída e abre o Hyprland do usuário
    Timer {
        id: launchTimer
        interval: 600
        onTriggered: Greetd.launch(root.spin
                // o greetd junta o comando com espaços e roda pelo shell: nada de "sh -c"
                ? ["start-hyprland", "--", "-c", "/home/" + root.user + "/.config/orbe-spin/hypr/hyprland.lua"]
                : ["start-hyprland"],
            ["XDG_SESSION_TYPE=wayland", "XDG_CURRENT_DESKTOP=Hyprland", "XDG_SESSION_DESKTOP=Hyprland"], true)
    }

    // Sessão escolhida no botão ao lado do desligar: Orbe ou o spin Minflair
    // (~/.config/orbe-spin, montado por ~/Orbe/spin/build.sh)
    property bool spin: false

    // Desligar/reiniciar pedem um segundo clique
    property string armed: ""
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }
    function power(key, cmd) {
        if (armed !== key) { armed = key; disarm.restart(); return }
        Quickshell.execDetached(cmd)
    }

    // ---------- Uma tela por monitor ----------
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "greeter"
            // Teclado só no monitor em foco
            WlrLayershell.keyboardFocus: modelData.name === (Hyprland.focusedMonitor?.name ?? Quickshell.screens[0].name)
                ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: "black"

            Item {
                id: content
                anchors.fill: parent
                property bool shown: false
                Component.onCompleted: { shown = true; input.forceActiveFocus() }

                // ---- Fundo ----
                Image {
                    id: wall
                    anchors.fill: parent
                    source: "file://" + root.shared + "/wallpaper.jpg"
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                    asynchronous: true
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: wall
                    visible: wall.status === Image.Ready
                    blurEnabled: true
                    blur: root.minimalLook ? 0.75 : 1.0
                    blurMax: 64
                    brightness: root.orbLook ? -0.3 : root.minimalLook ? -0.06 : -0.18
                    saturation: root.minimalLook ? 0.1 : 0.15
                    opacity: content.shown && !root.leaving ? 1 : 0
                    scale: content.shown ? 1 : 1.06
                    Behavior on opacity { NumberAnimation { duration: root.leaving ? 450 : 900; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 1200; easing.type: Easing.OutCubic } }
                }
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#66000000" }
                        GradientStop { position: 0.45; color: "#1a000000" }
                        GradientStop { position: 1.0; color: "#99000000" }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: root.poke()
                    onClicked: input.forceActiveFocus()
                }

                Item {
                    id: stage
                    anchors.fill: parent
                    opacity: content.shown && !root.leaving ? 1 : 0
                    property real shift: !content.shown ? 30 : root.leaving ? -40 : 0
                    transform: Translate { y: stage.shift }
                    Behavior on opacity { NumberAnimation { duration: root.leaving ? 380 : 800; easing.type: Easing.OutCubic } }
                    Behavior on shift { NumberAnimation { duration: root.leaving ? 420 : 900; easing.type: Easing.OutCubic } }

                    // Campo de senha invisível (bolinhas na pílula ou no anel do orbe)
                    TextInput {
                        id: input
                        width: 1; height: 1
                        opacity: 0
                        focus: true
                        echoMode: TextInput.Password
                        onTextChanged: {
                            if (text !== root.password) root.password = text
                            if (text.length) root.passFailed = false
                        }
                        onAccepted: root.submit()
                        Keys.onEscapePressed: text = ""
                    }


                    // ---- Ilha / Face ID ----
                    Rectangle {
                        id: island
                        visible: !root.minimalLook
                        readonly property string mode: root.faceState
                        readonly property bool big: false   // o aviso do rosto fica embaixo da senha (discreto, estilo macOS)
                        property bool showFail: false
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 6
                        width: big ? 76 : failRow.visible ? failRow.implicitWidth + 36 : 58
                        height: big ? 76 : 34
                        radius: Math.min(height / 2, 24)
                        color: "#000000"
                        Behavior on width { NumberAnimation { duration: 480; easing.type: Easing.OutBack; easing.overshoot: 0.9 } }
                        Behavior on height { NumberAnimation { duration: 480; easing.type: Easing.OutBack; easing.overshoot: 0.9 } }
                        onModeChanged: {
                            if (false) { showFail = true; failHide.restart() }
                            else showFail = false
                        }
                        Timer { id: failHide; interval: 2600; onTriggered: island.showFail = false }

                        layer.enabled: true
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: "#80000000"
                            shadowBlur: 1.0
                            blurMax: 24
                            shadowVerticalOffset: 8
                        }

                        FaceIcon {
                            anchors.centerIn: parent
                            width: 32; height: 32
                            mode: island.mode
                            tint: island.mode === "success" ? "#34c759" : root.accent
                            opacity: island.big ? 1 : 0
                            scale: island.big ? 1 : 0.4
                            Behavior on opacity { NumberAnimation { duration: 260 } }
                            Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutBack } }
                            SequentialAnimation on lineWidth {
                                running: island.mode === "scanning"
                                loops: Animation.Infinite
                                NumberAnimation { to: 2.4; duration: 650; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1.7; duration: 650; easing.type: Easing.InOutSine }
                            }
                            onLineWidthChanged: requestPaint()
                        }
                        Row {
                            id: failRow
                            anchors.centerIn: parent
                            spacing: 8
                            visible: island.showFail && !island.big
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: String.fromCodePoint(0xF033E)
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 15
                                color: "#ff453a"
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.t("Rosto não reconhecido", "Face not recognized")
                                font.family: root.font
                                font.pixelSize: 13
                                color: "#ffffff"
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !failRow.visible
                            opacity: island.big ? 0 : 1
                            text: String.fromCodePoint(island.mode === "success" ? 0xF033F : 0xF033E)
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 15
                            color: "#ffffff"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { root.retryFace(); input.forceActiveFocus() }
                        }
                    }

                    // ---- Data e hora (mesmo desenho do lock/LockClock.qml) ----
                    SystemClock { id: clock; precision: SystemClock.Minutes }
                    FontMetrics { id: fm; font.family: root.clockFamily; font.pixelSize: 100; font.weight: root.clockWeight }
                    Column {
                        id: clockBox
                        visible: !root.orbLook && !root.minimalLook
                        readonly property rect digits: fm.tightBoundingRect("0123456789")
                        readonly property real capRatio: Math.max(0.5, digits.height / 100)
                        readonly property real lines: root.stacked ? 2 : 1
                        readonly property real maxHeight: userBox.y - content.height * 0.05 - chips.height - 44
                        readonly property int px: {
                            const want = content.height * 0.14 * root.clockSize
                            const fit = (maxHeight - dateText.implicitHeight) / (lines * capRatio + (lines - 1) * 0.1)
                            return Math.max(24, Math.round(Math.min(want, fit)))
                        }
                        readonly property string hours: root.clock24 ? clock.date.toLocaleString(Qt.locale(), "HH") : String((clock.date.getHours() % 12) || 12)
                        readonly property string minutes: clock.date.toLocaleString(Qt.locale(), "mm")
                        x: root.clockLeft ? parent.width * 0.08 : (parent.width - width) / 2
                        y: Math.max(parent.height * 0.05, Math.min(parent.height * root.clockY, userBox.y - height - chips.height - 34))
                        Text {
                            id: dateText
                            visible: root.look.date !== false
                            anchors.horizontalCenter: root.clockLeft ? undefined : parent.horizontalCenter
                            text: {
                                const s = clock.date.toLocaleDateString(Qt.locale(), root.pt ? "dddd, d 'de' MMMM" : "dddd, MMMM d")
                                return s.charAt(0).toUpperCase() + s.slice(1)
                            }
                            font.family: root.font
                            font.pixelSize: Math.max(16, Math.round(content.height * 0.026))
                            font.weight: Font.Medium
                            color: "#e6ffffff"
                            bottomPadding: 12
                        }
                        Repeater {
                            model: root.stacked ? [clockBox.hours, clockBox.minutes] : [clockBox.hours + ":" + clockBox.minutes]
                            Item {
                                required property string modelData
                                required property int index
                                anchors.horizontalCenter: root.clockLeft ? undefined : parent.horizontalCenter
                                width: digitsText.implicitWidth
                                height: clockBox.px * clockBox.capRatio + (index > 0 ? clockBox.px * 0.1 : 0)
                                Text {
                                    id: digitsText
                                    y: (parent.index > 0 ? clockBox.px * 0.1 : 0) - clockBox.px / 100 * (fm.ascent + clockBox.digits.y)
                                    text: parent.modelData
                                    font.family: root.clockFamily
                                    font.pixelSize: clockBox.px
                                    font.weight: root.clockWeight
                                    font.letterSpacing: -2
                                    color: "#ffffff"
                                }
                            }
                        }
                    }
                    // Widgets embaixo do relógio: clima, resumo do dia (sem nomes) e bateria
                    // ---- Visual Orbe ----
                    GreeterOrb {
                        id: orbView
                        visible: root.orbLook
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Math.round(parent.height * 0.47 - height / 2)
                        now: clock.date
                        screenHeight: content.height
                        password: root.password
                        checking: root.checking
                        passFailed: root.passFailed
                        faceState: root.faceState
                        accent: root.accent
                        uiFont: root.font
                        clockFont: root.clockFamily
                        clockWeight: root.clockWeight
                        clock24: root.clock24
                        showDate: root.look.date !== false
                        pt: root.pt
                        userName: root.displayName
                        onActivated: {
                            if (root.password.length) root.submit()
                            else root.retryFace()
                            input.forceActiveFocus()
                        }
                    }

                    // ---- Visual Minimal ----
                    GreeterMinimal {
                        id: minView
                        visible: root.minimalLook
                        anchors.fill: parent
                        now: clock.date
                        password: root.password
                        checking: root.checking
                        passFailed: root.passFailed
                        reveal: root.reveal
                        faceState: root.faceState
                        thin: root.thinFont || root.font
                        clock24: root.clock24
                        clockSize: root.clockSize
                        pt: root.pt
                        showDate: root.look.date !== false
                        weather: root.look.weather !== false ? root.weather : null
                        today: root.look.event !== false ? root.today : null
                        battery: root.look.battery !== false ? root.battery : -1
                        charging: root.charging
                        onFocusPassword: input.forceActiveFocus()
                        onToggleReveal: root.reveal = !root.reveal
                        onRetryFace: root.retryFace()
                    }

                    Row {
                        id: chips
                        visible: !root.minimalLook
                        spacing: root.orbLook ? 22 : 10
                        x: root.clockLeft && !root.orbLook ? clockBox.x : (parent.width - width) / 2
                        y: root.orbLook ? orbView.y + orbView.height + 28 : clockBox.y + clockBox.height + 10
                        component Chip: Rectangle {
                            id: chip
                            property string glyph
                            property color glyphColor: root.accent
                            property string text
                            height: root.orbLook ? 24 : 34; radius: 17
                            width: chipRow.implicitWidth + (root.orbLook ? 8 : 28)
                            color: root.orbLook ? "transparent" : "#66000000"
                            Row {
                                id: chipRow
                                anchors.centerIn: parent
                                spacing: 8
                                Text { anchors.verticalCenter: parent.verticalCenter; text: chip.glyph; color: chip.glyphColor; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
                                Text { anchors.verticalCenter: parent.verticalCenter; text: chip.text; color: "#ffffff"; font.family: root.font; font.pixelSize: 14 }
                            }
                        }
                        Chip {
                            visible: root.look.weather !== false && root.weather !== null
                            glyph: root.weather?.glyph ?? ""
                            text: root.weather ? root.weather.temp + "° · " + root.weather.desc : ""
                        }
                        Chip {
                            visible: root.look.event !== false && root.today !== null && root.today.count > 0
                            glyph: String.fromCodePoint(0xF00ED)
                            text: {
                                const d = root.today
                                if (!d) return ""
                                const what = d.classes === d.count
                                    ? d.count + (d.count === 1 ? root.t(" aula", " class") : root.t(" aulas", " classes"))
                                    : d.count + (d.count === 1 ? root.t(" compromisso", " event") : root.t(" compromissos", " events"))
                                const first = new Date(d.first)
                                const hh = root.clock24 ? first.toLocaleString(Qt.locale(), "HH:mm") : ((first.getHours() % 12) || 12) + first.toLocaleString(Qt.locale(), ":mm")
                                return what + root.t(" hoje · 1º às ", " today · first at ") + hh
                            }
                        }
                        Chip {
                            visible: root.look.battery === true && root.battery >= 0
                            glyph: String.fromCodePoint(root.charging ? 0xF0084 : root.battery > 80 ? 0xF0079 : root.battery > 50 ? 0xF0080 : root.battery > 20 ? 0xF007D : 0xF0083)
                            glyphColor: root.battery <= 15 && !root.charging ? "#ff453a" : root.charging ? "#34c759" : root.accent
                            text: root.battery + "%"
                        }
                    }

                    // ---- Bateria (no canto, quando não está nos widgets) ----
                    Text {
                        visible: root.battery >= 0 && root.look.battery !== true
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 22
                        text: String.fromCodePoint(root.charging ? 0xF0084 : root.battery > 80 ? 0xF0079 : root.battery > 50 ? 0xF0080 : root.battery > 20 ? 0xF007D : 0xF0083) + " " + root.battery + "%"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 14
                        color: root.battery <= 15 && !root.charging ? "#ff453a" : "#ccffffff"
                    }

                    // ---- Usuário ----
                    Column {
                        id: userBox
                        visible: !root.orbLook && !root.minimalLook
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: field.top
                        anchors.bottomMargin: 18
                        spacing: 10
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 64; height: 64; radius: 32
                            color: "#e6000000"
                            Text {
                                anchors.centerIn: parent
                                text: root.displayName.charAt(0).toUpperCase()
                                font.family: root.font
                                font.pixelSize: 28
                                color: root.accent
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.displayName
                            font.family: root.font
                            font.pixelSize: 17
                            font.weight: Font.Medium
                            color: "#ffffff"
                        }
                    }

                    // ---- Senha ----
                    Rectangle {
                        id: field
                        visible: !root.orbLook && !root.minimalLook
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height * 0.64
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
                            target: root
                            function onPassFailedChanged() { if (root.passFailed) fieldShake.restart() }
                            function onPasswordChanged() { if (input.text !== root.password) input.text = root.password }
                        }
                        SequentialAnimation {
                            id: fieldShake
                            NumberAnimation { target: field; property: "shake"; to: 14; duration: 55 }
                            NumberAnimation { target: field; property: "shake"; to: -11; duration: 75 }
                            NumberAnimation { target: field; property: "shake"; to: 7; duration: 70 }
                            NumberAnimation { target: field; property: "shake"; to: -3; duration: 60 }
                            NumberAnimation { target: field; property: "shake"; to: 0; duration: 80; easing.type: Easing.OutCubic }
                        }

                        Row {
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: -12
                            spacing: 7
                            opacity: root.checking ? 0.45 : 1
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                            Repeater {
                                model: Math.min(root.password.length, 18)
                                Rectangle {
                                    width: 9; height: 9; radius: 4.5
                                    color: root.accent
                                    scale: 0
                                    Component.onCompleted: scale = 1
                                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                                }
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: root.password.length === 0
                            text: root.passFailed ? root.t("Senha incorreta", "Wrong password")
                                                  : root.t("Digite a senha", "Enter password")
                            font.family: root.font
                            font.pixelSize: 14
                            color: root.passFailed ? "#ff453a" : "#80ffffff"
                        }
                        Rectangle {
                            anchors.right: parent.right
                            anchors.rightMargin: 7
                            anchors.verticalCenter: parent.verticalCenter
                            width: 38; height: 38; radius: 19
                            color: root.accent
                            opacity: root.password.length ? 1 : 0
                            scale: root.password.length ? 1 : 0.6
                            Behavior on opacity { NumberAnimation { duration: 180 } }
                            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                            Text {
                                anchors.centerIn: parent
                                text: String.fromCodePoint(0xF0054)
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 18
                                color: root.onAccent
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.submit()
                            }
                        }
                    }


                    // Aviso do rosto embaixo da senha, discreto como o "Touch ID" do macOS
                    Row {
                        id: faceHint
                        visible: !root.orbLook && !root.minimalLook
                        readonly property string mode: root.faceState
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
                            tint: faceHint.mode === "success" ? "#34c759" : faceHint.mode === "failed" ? "#99ffffff" : root.accent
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
                            text: faceHint.mode === "success" ? root.t("Reconhecido", "Recognized")
                                : faceHint.mode === "failed" ? root.t("Rosto não reconhecido · mexa o mouse para tentar de novo", "Face not recognized · move the mouse to retry")
                                : root.t("Olhe para a câmera ou digite a senha", "Look at the camera or enter password")
                            font.family: root.font
                            font.pixelSize: 12
                            color: "#b3ffffff"
                        }
                        TapHandler { cursorShape: Qt.PointingHandCursor; onTapped: root.retryFace() }
                    }

                    // Caps Lock ligado: aviso ao lado da senha
                    Rectangle {
                        x: root.orbLook || root.minimalLook ? (parent.width - width) / 2 : field.x + field.width + 10
                        y: root.minimalLook ? Math.round(parent.height * 0.74) + 84 : root.orbLook ? chips.y + chips.height + 14 : field.y + (field.height - height) / 2
                        visible: root.capsLock
                        width: capsT.implicitWidth + 22; height: 32; radius: 16
                        color: "#e6000000"
                        Text {
                            id: capsT
                            anchors.centerIn: parent
                            text: String.fromCodePoint(0xF0632) + " Caps Lock"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                            color: root.accent
                        }
                    }

                    // Erro do greetd (raro), embaixo da senha
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: root.minimalLook ? Math.round(parent.height * 0.74) + 124 : root.orbLook ? chips.y + chips.height + 52 : faceHint.y + faceHint.height + 10
                        visible: root.errorText !== ""
                        text: root.errorText
                        font.family: root.font
                        font.pixelSize: 12
                        color: "#99ffffff"
                    }

                    // ---- Marca do sistema (discreta) ----
                    Row {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.margins: 28
                        anchors.bottomMargin: 38
                        spacing: 9
                        opacity: 0.55
                        Image {
                            anchors.verticalCenter: parent.verticalCenter
                            source: Qt.resolvedUrl("logo.svg")
                            sourceSize: Qt.size(40, 40)
                            width: 20; height: 20
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "orbe"
                            font.family: root.font
                            font.pixelSize: 15
                            font.weight: Font.Medium
                            color: "#ffffff"
                        }
                    }

                    // ---- Reiniciar / desligar ----
                    Row {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 28
                        spacing: 12
                        // ---- Sessão: Orbe / Minflair ----
                        Rectangle {
                            width: sessLabel.implicitWidth + 36; height: 44; radius: 22
                            color: sa.containsMouse ? "#f2000000" : "#b3000000"
                            Behavior on color { ColorAnimation { duration: 150 } }
                            Text {
                                id: sessLabel
                                anchors.centerIn: parent
                                text: String.fromCodePoint(0xF0379) + "  " + (root.spin ? "Minflair" : "Orbe")
                                font.family: root.font
                                font.pixelSize: 15
                                font.weight: Font.Medium
                                color: "#ffffff"
                            }
                            MouseArea {
                                id: sa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.spin = !root.spin
                            }
                        }
                        Repeater {
                            model: [
                                { key: "reboot",   glyph: 0xF0709, cmd: ["systemctl", "reboot"] },
                                { key: "poweroff", glyph: 0xF0425, cmd: ["systemctl", "poweroff"] }
                            ]
                            Rectangle {
                                required property var modelData
                                readonly property bool isArmed: root.armed === modelData.key
                                width: 44; height: 44; radius: 22
                                color: isArmed ? "#ff453a" : pa.containsMouse ? "#f2000000" : "#b3000000"
                                Behavior on color { ColorAnimation { duration: 150 } }
                                Text {
                                    anchors.centerIn: parent
                                    text: String.fromCodePoint(parent.modelData.glyph)
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 18
                                    color: "#ffffff"
                                }
                                MouseArea {
                                    id: pa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.power(parent.modelData.key, parent.modelData.cmd)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
