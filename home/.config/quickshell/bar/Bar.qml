// Barra no estilo "Dynamic Island": uma ilha preta centralizada no topo, o
// ponto de entrada de tudo. Fechada mostra a hora; com um clique vira o
// calendário e com SUPER + Space (`qs ipc call island launcher`) vira o
// lançador de apps (com o "+" dele, o criador de web apps); com clique
// direito vira o painel de estilo e cores; SUPER + Esc, o menu de energia;
// SUPER + Shift + V, o histórico da área de transferência; Alt + Tab, as janelas;
// SUPER + ., os emojis; CTRL + SHIFT + Esc, o monitor do sistema.
// Atividades ao vivo (volume, carregador, timer...) esticam a ilha fechada.
// Fecha clicando fora ou com Esc.
// Bolinha de status (direita): clique esquerdo abre o menu rápido
// (QuickSettings), clique direito o menu de Wi-Fi (WifiMenu). Os botões Wi-Fi
// e Bluetooth do menu rápido trocam para o WifiMenu / BluetoothMenu.
// Bolinha do player (esquerda): clique abre o player (MediaPanel), clique
// direito dá play/pause. As notificações ficam no fim do menu rápido.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../services"

PanelWindow {
    id: bar
    required property var modelData
    screen: modelData

    // Estilo Mac: barra de menu fina colada no topo; os painéis descem dela
    readonly property bool mac: ShellState.mac
    readonly property int topGap: mac ? 0 : 6
    readonly property int islandHeight: mac ? 28 : 34
    // Onde os painéis abertos começam (no Mac, logo abaixo da barra de menu)
    readonly property int panelTop: mac ? islandHeight + 6 : topGap
    // Menu rápido menor em telas baixas (notebook); no monitor externo, tamanho normal
    readonly property real qsScale: (screen?.height ?? 1080) < 900 ? 0.86 : 1
    readonly property int shadowPad: 40   // espaço para a sombra (FloatShadow) não ser cortada
    // Altura máxima de um painel aberto neste monitor (os maiores rolam por dentro)
    readonly property int maxPanel: (screen?.height ?? 1080) - panelTop - shadowPad - 16 - (mac ? 90 : 0)

    // Ilha fechada: as bolinhas ficam presas a essa posição, e a ilha aberta
    // cresce por cima delas
    readonly property real restPillWidth: activityShown ? activityView.implicitWidth + 36 : closedRow.implicitWidth + 36
    // Metade da ilha fechada, animada: as bolinhas acompanham quando uma
    // atividade estica a ilha (mesma curva da ilha)
    property real restHalf: restPillWidth / 2
    Behavior on restHalf { NumberAnimation { duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }

    // Atividade ao vivo (services/Island): só no monitor em foco e com tudo fechado
    readonly property bool isFocused: screen?.name === Hyprland.focusedMonitor?.name
    readonly property var activity: isFocused && !anyOpen ? Island.activity : null
    readonly property bool activityShown: activity !== null
    // A hora some com painel aberto ou atividade na ilha
    readonly property bool clockHidden: pillOpen || activityShown
    onClockHiddenChanged: {
        if (clockHidden) { clockShowAnim.stop(); clockHideAnim.restart() }
        else             { clockHideAnim.stop(); clockShowAnim.restart() }
    }

    property bool open: false         // calendário
    property bool launcherOpen: false // lançador de apps
    property bool styleOpen: false    // estilo e cores
    property bool webappOpen: false   // criador de web apps
    property bool powerOpen: false    // menu de energia
    property bool clipOpen: false     // histórico da área de transferência
    property bool switcherOpen: false // Alt+Tab
    property bool emojiOpen: false    // seletor de emojis
    property bool sysOpen: false      // monitor do sistema
    property bool themesOpen: false   // temas (Super + T)
    // Painéis abertos pelo teclado ou com campos de texto: teclado exclusivo
    readonly property bool typingOpen: launcherOpen || webappOpen || clipOpen || emojiOpen || themesOpen
    property bool qsOpen: false       // menu rápido
    property bool wifiOpen: false     // menu de Wi-Fi
    property bool btOpen: false       // menu de Bluetooth
    property bool mediaOpen: false    // player
    property bool centerOpen: false   // estilo Mac: central (calendário + notificações) à direita
    readonly property bool pillOpen: open || launcherOpen || styleOpen || webappOpen || powerOpen || clipOpen || switcherOpen || emojiOpen || sysOpen || themesOpen
    readonly property bool ballOpen: qsOpen || wifiOpen || btOpen
    readonly property bool anyOpen: pillOpen || ballOpen || mediaOpen || centerOpen

    // Só um painel aberto por vez: abrir um fecha os outros
    function closeAll() { only("") }
    function only(name) {
        if (name !== "open") open = false
        if (name !== "launcherOpen") launcherOpen = false
        if (name !== "styleOpen") styleOpen = false
        if (name !== "webappOpen") webappOpen = false
        if (name !== "powerOpen") powerOpen = false
        if (name !== "clipOpen") clipOpen = false
        if (name !== "switcherOpen") switcherOpen = false
        if (name !== "emojiOpen") emojiOpen = false
        if (name !== "sysOpen") sysOpen = false
        if (name !== "themesOpen") themesOpen = false
        if (name !== "qsOpen") qsOpen = false
        if (name !== "wifiOpen") wifiOpen = false
        if (name !== "btOpen") btOpen = false
        if (name !== "mediaOpen") mediaOpen = false
        if (name !== "centerOpen") centerOpen = false
    }
    onCenterOpenChanged: if (centerOpen) only("centerOpen")
    onLauncherOpenChanged: if (launcherOpen) only("launcherOpen")
    onStyleOpenChanged: if (styleOpen) only("styleOpen")
    onWebappOpenChanged: if (webappOpen) only("webappOpen")
    onPowerOpenChanged: if (powerOpen) only("powerOpen")
    onClipOpenChanged: if (clipOpen) only("clipOpen")
    onEmojiOpenChanged: if (emojiOpen) only("emojiOpen")
    onSysOpenChanged: if (sysOpen) only("sysOpen")
    onThemesOpenChanged: if (themesOpen) only("themesOpen")
    // O teclado do Alt+Tab fica num submapa do Hyprland: fechou, sai dele
    onSwitcherOpenChanged: {
        if (switcherOpen) only("switcherOpen")
        else Hyprland.dispatch('hl.dsp.submap("reset")')
    }
    function openWebApp(query) { webapp.initialQuery = query; webappOpen = true }
    onQsOpenChanged: {
        if (qsOpen) only("qsOpen")
        ShellState.quickSettingsOpen = qsOpen
    }
    onWifiOpenChanged: if (wifiOpen) only("wifiOpen")
    onBtOpenChanged: if (btOpen) only("btOpen")

    // Bolinha do player ↔ player completo
    property bool mediaClosing: false
    onMediaOpenChanged: {
        if (mediaOpen) only("mediaOpen")
        mediaClosing = !mediaOpen
        mediaClosingReset.restart()
        if (mediaOpen) { mediaShowAnim.stop(); mediaHideAnim.restart() }
        else           { mediaHideAnim.stop(); mediaShowAnim.restart() }
    }
    Timer { id: mediaClosingReset; interval: 450; onTriggered: bar.mediaClosing = false }

    // Bolinha ↔ painel: easing sem "quique" só quando ela está fechando
    property bool qsClosing: false
    onBallOpenChanged: {
        qsClosing = !ballOpen
        qsClosingReset.restart()
        if (ballOpen) { ballShowAnim.stop(); ballHideAnim.restart() }
        else          { ballHideAnim.stop(); ballShowAnim.restart() }
    }
    Timer { id: qsClosingReset; interval: 450; onTriggered: bar.qsClosing = false }

    // Ilha ↔ painel: easing sem "quique" só quando ela está fechando
    property bool closing: false
    onOpenChanged: if (open) only("open")
    onPillOpenChanged: {
        closing = !pillOpen
        closingReset.restart()
    }
    Timer { id: closingReset; interval: 450; onTriggered: bar.closing = false }

    anchors { top: true; left: true; right: true }
    // Altura fixa para caber a ilha aberta; o que não é ilha é transparente
    // e deixa os cliques passarem (mask)
    implicitHeight: Math.min(screen?.height ?? 1080, panelTop + Math.max(420, qs.implicitHeight * qsScale + islandHeight + 8, wifi.implicitHeight, bt.implicitHeight, mediaPanel.implicitHeight,
                                      launcher.implicitHeight + 32, style.implicitHeight + 36, clip.implicitHeight + 32, winSwitcher.implicitHeight + 36, emoji.implicitHeight + 28, sysPanel.implicitHeight + 40, themesPanel.implicitHeight + 40,
                                      webapp.implicitHeight + 36, mac ? macCenter.height + 12 : 0) + shadowPad)
    exclusiveZone: topGap + islandHeight  // janelas começam abaixo da ilha fechada
    WlrLayershell.namespace: "quickshell"
    // O lançador abre pelo teclado e precisa dele na hora: Exclusive. Os outros
    // painéis abrem com clique e ficam com o teclado ao serem clicados.
    WlrLayershell.keyboardFocus: typingOpen ? WlrKeyboardFocus.Exclusive
                               : anyOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    color: "transparent"

    // Só a ilha e a bolinha/menu recebem cliques
    mask: Region { item: pill; Region { item: ballBox } Region { item: mediaBox } Region { item: macBar } Region { item: macCenter } }

    MacMenuBar {
        id: macBar
        bar: bar
        visible: bar.mac
        width: bar.width
        height: bar.mac ? bar.islandHeight : 0
        z: 3
    }

    // Cafeína: segura o bloqueio/apagar da tela enquanto ligada
    IdleInhibitor {
        window: bar
        enabled: ShellState.caffeine
    }

    // Comandos da ilha (`qs ipc call island …`): o IpcHandler fica no shell.qml
    // e chama os desta ilha quando o monitor dela está em foco (services/Bars)
    property alias api: islandApi
    Component.onCompleted: Bars.add(bar)
    Component.onDestruction: Bars.remove(bar)
    QtObject {
        id: islandApi
        function toggle(): void { if (bar.mac) bar.centerOpen = !bar.centerOpen; else bar.open = !bar.open }
        function launcher(): void { bar.launcherOpen = !bar.launcherOpen }
        // Abre a busca já com um texto (ex.: qs ipc call island search ":email")
        function search(text: string): void { launcher.pending = text; bar.launcherOpen = false; bar.launcherOpen = true }
        function style(): void { bar.styleOpen = !bar.styleOpen }
        function webapps(query: string): void { if (bar.webappOpen) bar.webappOpen = false; else bar.openWebApp(query) }
        function quickSettings(): void { bar.qsOpen = !bar.qsOpen }
        function wifi(): void { bar.wifiOpen = !bar.wifiOpen }
        function bluetooth(): void { bar.btOpen = !bar.btOpen }
        function media(): void { bar.mediaOpen = !bar.mediaOpen }
        function power(): void { bar.powerOpen = !bar.powerOpen }
        function clipboard(): void { bar.clipOpen = !bar.clipOpen }
        function emoji(): void { bar.emojiOpen = !bar.emojiOpen }
        function system(): void { bar.sysOpen = !bar.sysOpen }
        function themes(): void { bar.themesOpen = !bar.themesOpen }
        // Limpeza semanal (hypr/scripts/orbe-clean) terminou
        function cleaned(bytes: string): void { Island.show("cleaned", { bytes: parseInt(bytes) }, 5000) }
        // Alt+Tab: o primeiro toque abre (já na janela anterior); os outros andam
        function switcher(step: int): void {
            if (!bar.switcherOpen) { winSwitcher.open(step); bar.switcherOpen = true }
            else winSwitcher.move(step)
        }
        function switcherDone(commit: int): void {
            if (commit && bar.switcherOpen) winSwitcher.commit()
            bar.switcherOpen = false
        }
    }

    // Clicar fora fecha o painel aberto
    HyprlandFocusGrab {
        windows: [ bar ]
        // Com teclado Exclusive o Hyprland cancela o grab: o lançador usa o
        // `outsideCatcher` abaixo no lugar
        active: bar.anyOpen && !bar.typingOpen && !bar.switcherOpen
        onCleared: bar.closeAll()
    }

    // Com lançador/web apps abertos: camada transparente na tela toda (menos a
    // ilha) que fecha ao clicar fora
    PanelWindow {
        id: outsideCatcher
        screen: bar.screen
        visible: bar.typingOpen
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-catcher"
        color: "transparent"
        mask: Region {
            width: outsideCatcher.width; height: outsideCatcher.height
            Region {
                intersection: Intersection.Subtract
                x: pill.x; y: pill.y; width: pill.width; height: pill.height
            }
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: { bar.launcherOpen = false; bar.webappOpen = false; bar.clipOpen = false; bar.emojiOpen = false }
        }
    }

    // Esc fecha
    Item {
        focus: bar.anyOpen
        Keys.onEscapePressed: bar.closeAll()
    }

    // Sombras de verdade (bar/FloatShadow): sobem quando o painel abre ou com o mouse em cima
    FloatShadow { target: pill; screenWidth: bar.width; lift: bar.pillOpen ? 1 : pillHover.hovered ? 0.35 : 0 }
    Rectangle {
        id: pill
        // No Mac: o calendário desce do relógio (direita); o resto, do centro
        x: bar.mac && (bar.open || bar.styleOpen || bar.themesOpen || bar.powerOpen) ? bar.width - width - 8 : (bar.width - width) / 2
        y: bar.mac ? bar.panelTop : bar.topGap
        z: 2   // por cima das bolinhas quando aberta
        // No Mac a ilha fechada some (a barra de menu faz o papel dela); só
        // aparece com painel aberto ou atividade ao vivo
        opacity: !bar.mac || bar.pillOpen || bar.closing || bar.activityShown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        width:  bar.themesOpen ? themesPanel.implicitWidth + 40
              : bar.sysOpen ? sysPanel.implicitWidth + 40
              : bar.emojiOpen ? emoji.implicitWidth + 32
              : bar.switcherOpen ? winSwitcher.implicitWidth + 36
              : bar.clipOpen ? clip.implicitWidth + 32
              : bar.powerOpen ? power.implicitWidth + 44
              : bar.webappOpen ? webapp.implicitWidth + 36
              : bar.styleOpen ? style.implicitWidth + 36
              : bar.launcherOpen ? launcher.implicitWidth + 32
              : bar.open ? calendar.implicitWidth + 48 : bar.restPillWidth
        height: bar.themesOpen ? themesPanel.implicitHeight + 40
              : bar.sysOpen ? sysPanel.implicitHeight + 40
              : bar.emojiOpen ? emoji.implicitHeight + 28
              : bar.switcherOpen ? winSwitcher.implicitHeight + 36
              : bar.clipOpen ? clip.implicitHeight + 32
              : bar.powerOpen ? power.implicitHeight + 40
              : bar.webappOpen ? webapp.implicitHeight + 36
              : bar.styleOpen ? style.implicitHeight + 36
              : bar.launcherOpen ? launcher.implicitHeight + 32
              : bar.open ? calendar.implicitHeight + 32 : bar.islandHeight
        radius: Math.min(height / 2, ShellState.panelRadius)
        color: ShellState.panel
        // Vidro líquido (só no estilo Vidro)
        GlassRim { anchors.fill: parent; radius: parent.radius; z: 10 }

        Behavior on width {
            NumberAnimation {
                duration: bar.closing ? 300 : 420
                easing.type: bar.closing ? Easing.OutCubic : Easing.OutBack
                easing.overshoot: 1.1
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: bar.closing ? 300 : 460
                easing.type: bar.closing ? Easing.OutCubic : Easing.OutBack
                easing.overshoot: 0.9
            }
        }


        TapHandler {
            enabled: !bar.pillOpen
            onTapped: bar.activityShown ? bar.activityTapped() : Recorder.recording ? Recorder.stop() : bar.open = true
        }
        TapHandler {
            enabled: !bar.pillOpen
            acceptedButtons: Qt.RightButton
            onTapped: bar.styleOpen = true
        }
        // Arquivos soltos na ilha vão para o celular (KDE Connect)
        DropArea {
            anchors.fill: parent
            keys: ["text/uri-list"]
            onEntered: drag => {
                if (Devices.connected) Island.show("dropHint", { name: Devices.phone.name }, 0)
                else drag.accepted = false
            }
            onExited: if (Island.activity?.kind === "dropHint") Island.dismiss()
            onDropped: drop => {
                if (Island.activity?.kind === "dropHint") Island.dismiss()
                const paths = drop.urls.map(u => decodeURIComponent(String(u).replace(/^file:\/\//, "")))
                if (Devices.share(paths)) drop.accept(Qt.CopyAction)
            }
        }

        // Mãozinha no cursor e "pulo" ao passar o mouse (só fechada)
        HoverHandler {
            id: pillHover
            enabled: !bar.pillOpen
            cursorShape: Qt.PointingHandCursor
        }
        transformOrigin: Item.Top
        scale: pillHover.hovered && !bar.pillOpen && !bar.mac ? 1.12 : 1
        Behavior on scale { HopScale {} }

        // Recorta o conteúdo no formato da ilha enquanto ela anima (o clip da
        // própria ilha não vale por causa do efeito de sombra)
        Item {
            anchors.fill: parent
            clip: true

            // Conteúdo fechado: hora
            Row {
                id: closedRow
                anchors.horizontalCenter: parent.horizontalCenter
                y: (bar.islandHeight - height) / 2
                spacing: 8
                LiveChip {
                    visible: Island.timerActive
                    glyph: "󰔟"
                    label: Island.fmt(Island.timerLeft + 999)
                    paused: Island.timerPaused
                }
                // Gravando a tela: pontinho vermelho e o tempo (clique na ilha para)
                LiveChip {
                    visible: Recorder.recording
                    glyph: "󰑊"
                    label: Island.fmt(Recorder.elapsed)
                    tint: "#ff453a"
                }
                // Compromisso acontecendo: quanto falta (laranja nos últimos 5 min)
                LiveChip {
                    visible: Info.current !== null && !Island.timerActive && Focus.mode !== "pomodoro"
                    glyph: "󰃭"
                    label: Info.currentLeft > 60 ? Math.floor(Info.currentLeft / 60) + " h " + (Info.currentLeft % 60) : Info.currentLeft + " min"
                    tint: Info.currentLeft <= 5 ? "#ff9f0a" : (ShellState.mono ? "#ffffff" : ShellState.accent)
                }
                // Lupa ligada
                LiveChip {
                    visible: Zoom.active
                    glyph: "󰍉"
                    label: Zoom.factor.toLocaleString(I18n.locale, "f", Zoom.factor % 1 ? 1 : 0) + "×"
                }
                // Tela compartilhada (o que é pessoal está escondido)
                LiveChip {
                    visible: ScreenShare.active
                    glyph: "󰍹"
                    label: ""
                    tint: "#0a84ff"
                }
                LiveChip {
                    visible: Updates.updating
                    glyph: "󰚰"
                    label: I18n.t("Atualizando")
                }
                LiveChip {
                    visible: Island.swActive
                    glyph: "󰔛"
                    label: Island.fmt(Island.swElapsed)
                    paused: !Island.swRunning
                }
                // Modo jogo ligado (aparece se o jogo sair da tela cheia)
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: GameMode.active
                    text: "󰊴"
                    color: ShellState.mono ? ShellState.fg : ShellState.accent
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 14
                }
                // Modo de foco ligado: só o ícone, discreto
                // Música tocando: 4 barrinhas que seguem o som (services/Music)
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Music.playing
                    spacing: 2
                    height: 14
                    Repeater {
                        model: 4
                        Rectangle {
                            required property int index
                            anchors.bottom: parent.bottom
                            width: 3
                            radius: 1.5
                            height: 3 + 11 * (Music.levels[index] ?? 0)
                            color: ShellState.mono ? "#ffffff" : ShellState.accent
                            Behavior on height { NumberAnimation { duration: 90 } }
                        }
                    }
                }
                // Pomodoro: fase e tempo (verde na pausa)
                LiveChip {
                    visible: Focus.mode === "pomodoro"
                    glyph: Focus.pomoPhase === "work" ? "󱎫" : "󰅶"
                    label: Island.fmt(Focus.pomoLeft + 999)
                    tint: Focus.pomoPhase === "work" ? (ShellState.mono ? "#ffffff" : ShellState.accent) : "#34c759"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Focus.active && Focus.mode !== "pomodoro"
                    text: Focus.glyph
                    color: ShellState.mono ? ShellState.fg : ShellState.accent
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 13
                }
                Clock { anchors.verticalCenter: parent.verticalCenter }
                // Privacidade: câmera (verde) e microfone (laranja) em uso
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    visible: Island.camShown || Island.micOn
                    Rectangle { visible: Island.camShown; width: 7; height: 7; radius: 3.5; color: ShellState.green }
                    Rectangle { visible: Island.micOn; width: 7; height: 7; radius: 3.5; color: ShellState.orange }
                }
            }

            // Atividade ao vivo (volume, carregador, notificação...)
            IslandActivity {
                id: activityView
                anchors.centerIn: parent
                act: bar.activity ?? lastAct
                // Guarda a última para o conteúdo não sumir antes da ilha encolher
                property var lastAct: null
                Connections {
                    target: bar
                    function onActivityChanged() { if (bar.activity) activityView.lastAct = bar.activity }
                }
                opacity: bar.activityShown ? 1 : 0
                scale: bar.activityShown ? 1 : 0.9
                Behavior on opacity { NumberAnimation { duration: bar.activityShown ? 260 : 100 } }
                Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
            }

            // Conteúdos abertos (entram com fade e leve zoom)
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 16
                transformOrigin: Item.Top
                shown: bar.open
                IslandCalendar {
                    id: calendar
                    active: bar.open
                    onCloseRequested: bar.open = false
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 16
                transformOrigin: Item.Top
                shown: bar.launcherOpen
                Launcher {
                    id: launcher
                    active: bar.launcherOpen
                    onCloseRequested: bar.launcherOpen = false
                    onWebAppRequested: url => bar.openWebApp(url)
                    // Ações da busca que abrem outro painel da ilha
                    onPanelRequested: name => { bar.launcherOpen = false; bar[name] = true }
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 18
                transformOrigin: Item.Top
                shown: bar.styleOpen
                StylePanel {
                    id: style
                    maxHeight: bar.maxPanel - 36
                    active: bar.styleOpen
                    onCloseRequested: bar.styleOpen = false
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 20
                transformOrigin: Item.Top
                shown: bar.themesOpen
                ThemesPanel {
                    id: themesPanel
                    active: bar.themesOpen
                    onCloseRequested: bar.themesOpen = false
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 20
                transformOrigin: Item.Top
                shown: bar.sysOpen
                SystemPanel {
                    id: sysPanel
                    active: bar.sysOpen
                    onCloseRequested: bar.sysOpen = false
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 16
                transformOrigin: Item.Top
                shown: bar.emojiOpen
                EmojiPanel {
                    id: emoji
                    active: bar.emojiOpen
                    onCloseRequested: bar.emojiOpen = false
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 18
                transformOrigin: Item.Top
                shown: bar.switcherOpen
                WindowSwitcher {
                    id: winSwitcher
                    active: bar.switcherOpen
                    onCloseRequested: bar.switcherOpen = false
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 16
                transformOrigin: Item.Top
                shown: bar.clipOpen
                ClipboardPanel {
                    id: clip
                    active: bar.clipOpen
                    onCloseRequested: bar.clipOpen = false
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 20
                transformOrigin: Item.Top
                shown: bar.powerOpen
                PowerPanel {
                    id: power
                    active: bar.powerOpen
                    onCloseRequested: bar.powerOpen = false
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 18
                transformOrigin: Item.Top
                shown: bar.webappOpen
                WebAppPanel {
                    id: webapp
                    active: bar.webappOpen
                    onCloseRequested: bar.webappOpen = false
                }
            }
        }
    }

    // Bolinha de status (Wi-Fi + bateria), colada à direita da ilha. Ela se
    // transforma no menu rápido (clique esquerdo) ou no de Wi-Fi (direito),
    // como a ilha vira o calendário, mas presa pela esquerda: cresce para a
    // direita e para baixo.
    FloatShadow { target: ballBox; screenWidth: bar.width; lift: bar.ballOpen ? 1 : ballHover.hovered ? 0.35 : 0 }
    Rectangle {
        id: ballBox
        // Ao lado da ilha; se o painel aberto não couber (tela estreita), encosta na
        // borda direita e desce para abrir logo abaixo da ilha, sem cobrir o relógio
        readonly property real sideX: bar.width / 2 + bar.restHalf + 8
        readonly property bool squeezed: bar.width - width - 10 < sideX
        x: bar.mac ? bar.width - width - 8 : squeezed ? bar.width - width - 10 : sideX
        y: bar.mac ? bar.panelTop : squeezed ? bar.topGap + bar.islandHeight + 8 : bar.topGap
        // No Mac a bolinha fica na barra de menu: aqui só o painel aberto
        // Atrás da ilha aberta (o vidro é transparente) ela some
        opacity: bar.mac ? (bar.ballOpen || bar.qsClosing ? 1 : 0) : (bar.pillOpen && !bar.ballOpen ? 0 : 1)
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        width:  bar.qsOpen ? qs.width * bar.qsScale : bar.wifiOpen ? wifi.width : bar.btOpen ? bt.width : ball.width
        height: bar.qsOpen ? qs.implicitHeight * bar.qsScale : bar.wifiOpen ? wifi.implicitHeight
              : bar.btOpen ? bt.implicitHeight : ball.height
        radius: Math.min(height / 2, ShellState.panelRadius)
        color: ShellState.panel
        // Vidro líquido (só no estilo Vidro)
        GlassRim { anchors.fill: parent; radius: parent.radius; z: 10 }

        Behavior on width {
            NumberAnimation {
                duration: bar.qsClosing ? 300 : 420
                easing.type: bar.qsClosing ? Easing.OutCubic : Easing.OutBack
                easing.overshoot: 1.1
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: bar.qsClosing ? 300 : 460
                easing.type: bar.qsClosing ? Easing.OutCubic : Easing.OutBack
                easing.overshoot: 0.9
            }
        }


        // Mãozinha no cursor e "pulo" enquanto é bolinha
        HoverHandler {
            id: ballHover
            enabled: !bar.ballOpen
            cursorShape: Qt.PointingHandCursor
        }
        transformOrigin: Item.Top
        scale: ballHover.hovered && !bar.ballOpen && !bar.mac ? 1.15 : 1
        Behavior on scale { HopScale {} }
        // Só com a bolinha fechada (aberta, os cliques são do painel)
        TapHandler {
            enabled: !bar.ballOpen
            acceptedButtons: Qt.LeftButton
            onTapped: bar.qsOpen = true
        }
        TapHandler {
            enabled: !bar.ballOpen
            acceptedButtons: Qt.RightButton
            onTapped: bar.wifiOpen = true
        }

        // Recorta o conteúdo no formato atual enquanto anima
        Item {
            anchors.fill: parent
            clip: true

            StatusBall { id: ball }

            Reveal {
                shown: bar.qsOpen
                QuickSettings {
                    id: qs
                    scale: bar.qsScale
                    transformOrigin: Item.TopLeft
                    maxHeight: bar.maxPanel / bar.qsScale
                    active: bar.qsOpen
                    height: implicitHeight
                    onCloseRequested: bar.qsOpen = false
                    onOpenWifi: bar.wifiOpen = true
                    onOpenBluetooth: bar.btOpen = true
                }
            }
            Reveal {
                shown: bar.wifiOpen
                WifiMenu {
                    id: wifi
                    active: bar.wifiOpen
                    height: implicitHeight
                    onCloseRequested: bar.wifiOpen = false
                }
            }
            Reveal {
                shown: bar.btOpen
                BluetoothMenu {
                    id: bt
                    active: bar.btOpen
                    height: implicitHeight
                    onCloseRequested: bar.btOpen = false
                }
            }
        }
    }

    // Bolinha do player, colada à esquerda da ilha. Vira o player completo
    // presa pela direita: cresce para a esquerda e para baixo (espelho da
    // bolinha de status).
    FloatShadow { target: mediaBox; screenWidth: bar.width; lift: bar.mediaOpen ? 1 : mediaHover.hovered ? 0.35 : 0 }
    Rectangle {
        id: mediaBox
        x: bar.mac ? bar.width - width - 8 : bar.width / 2 - bar.restHalf - 8 - width
        y: bar.mac ? bar.panelTop : bar.topGap
        opacity: bar.mac ? (bar.mediaOpen || bar.mediaClosing ? 1 : 0) : (bar.pillOpen && !bar.mediaOpen ? 0 : 1)
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        width:  bar.mediaOpen ? mediaPanel.width : mediaBall.width
        height: bar.mediaOpen ? mediaPanel.implicitHeight : mediaBall.height
        radius: Math.min(height / 2, ShellState.panelRadius)
        color: ShellState.panel
        // Vidro líquido (só no estilo Vidro)
        GlassRim { anchors.fill: parent; radius: parent.radius; z: 10 }

        Behavior on width {
            NumberAnimation {
                duration: bar.mediaClosing ? 300 : 420
                easing.type: bar.mediaClosing ? Easing.OutCubic : Easing.OutBack
                easing.overshoot: 1.1
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: bar.mediaClosing ? 300 : 460
                easing.type: bar.mediaClosing ? Easing.OutCubic : Easing.OutBack
                easing.overshoot: 0.9
            }
        }


        HoverHandler {
            id: mediaHover
            enabled: !bar.mediaOpen
            cursorShape: Qt.PointingHandCursor
        }
        transformOrigin: Item.Top
        scale: mediaHover.hovered && !bar.mediaOpen && !bar.mac ? 1.15 : 1
        Behavior on scale { HopScale {} }
        TapHandler {
            enabled: !bar.mediaOpen
            acceptedButtons: Qt.LeftButton
            onTapped: bar.mediaOpen = true
        }
        // Clique direito: play/pause direto (sem player, abre o painel)
        TapHandler {
            enabled: !bar.mediaOpen
            acceptedButtons: Qt.RightButton
            onTapped: Media.player ? Media.player.togglePlaying() : bar.mediaOpen = true
        }

        Item {
            anchors.fill: parent
            clip: true

            MediaBall { id: mediaBall; anchors.right: parent.right }

            Reveal {
                anchors.right: parent.right
                transformOrigin: Item.TopRight
                shown: bar.mediaOpen
                MediaPanel {
                    id: mediaPanel
                    active: bar.mediaOpen
                    height: implicitHeight
                    onCloseRequested: bar.mediaOpen = false
                }
            }
        }
    }

    // Estilo Mac: central à direita (como a Central de Notificações do macOS),
    // aberta pela data e hora da barra de menu: calendário e notificações
    FloatShadow { target: macCenter; screenWidth: bar.width; lift: 1 }
    Rectangle {
        id: macCenter
        opacity: bar.mac && bar.centerOpen ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        x: bar.width - width - 8 + (bar.centerOpen ? 0 : 28)
        Behavior on x { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
        y: bar.panelTop
        width: Math.max(372, macCal.implicitWidth + 24)
        height: Math.min(centerCol.implicitHeight + 24, bar.maxPanel + 90)
        radius: Math.min(ShellState.panelRadius, 24)
        color: ShellState.panel
        clip: true
        GlassRim { anchors.fill: parent; radius: parent.radius; z: 10 }
        Column {
            id: centerCol
            x: 12; y: 12
            width: parent.width - 24
            spacing: 10
            IslandCalendar {
                id: macCal
                anchors.horizontalCenter: parent.horizontalCenter
                active: bar.centerOpen
                onCloseRequested: bar.centerOpen = false
            }
            Rectangle { width: parent.width; height: 1; color: Qt.alpha(ShellState.fg, 0.08) }
            NotificationCenter {
                width: parent.width
                embedded: true
                active: bar.centerOpen
                maxListHeight: Math.max(160, bar.maxPanel + 90 - macCal.implicitHeight - 110)
                onCloseRequested: bar.centerOpen = false
            }
        }
    }

    NumberAnimation { id: mediaHideAnim; target: mediaBall; property: "opacity"; to: 0; duration: 90 }
    SequentialAnimation {
        id: mediaShowAnim
        PauseAnimation { duration: 180 }
        NumberAnimation { target: mediaBall; property: "opacity"; to: 1; duration: 160 }
    }

    // Troca de conteúdo da bolinha ↔ painel (mesma coreografia da ilha):
    // a bolinha some logo ao abrir e só volta depois que o painel fechou
    NumberAnimation { id: ballHideAnim; target: ball; property: "opacity"; to: 0; duration: 90 }
    SequentialAnimation {
        id: ballShowAnim
        PauseAnimation { duration: 180 }
        NumberAnimation { target: ball; property: "opacity"; to: 1; duration: 160 }
    }

    // Clique na ilha com uma atividade: cada uma leva a um lugar
    function activityTapped() {
        const a = activity
        Island.dismiss()
        switch (a?.kind) {
        case "timerDone": break                       // só para o alarme
        case "notif":     qsOpen = true; break        // central de notificações
        case "shot":      ShellState.launch(["xdg-open", a.path]); break
        case "updates":   Updates.run(); break
        case "recorded":  ShellState.launch(["xdg-open", a.path]); break
        case "focus":     qsOpen = true; break
        case "weekly":    Quickshell.execDetached(["qs", "ipc", "call", "settings", "openPage", "screentime"]); break
        case "health":
            if (!a.running) ShellState.launch(["kitty", "--title", "Orbe · " + I18n.t("Checagem"), "sh", "-c",
                "cat ~/.cache/orbe/health.txt; echo; read -r -p '" + I18n.t("Enter fecha") + "' _"])
            break
        case "event":     if (a.link && !a.ending) Info.openLink(a.link); else open = true; break
        case "sharing":   break
        case "recovered": break
        case "reminder":  break
        case "noteSaved": Quickshell.execDetached(["qs", "ipc", "call", "notes", "openPath", a.path, "-1"]); break
        case "display":   if (a.connected) Display.set(true); break
        case "doctor":    Quickshell.execDetached(["qs", "ipc", "call", "settings", "openPage", "doctor"]); break
        case "rain":      open = true; break
        case "updated":   break
        default:          open = true
        }
    }

    // Contador ao lado da hora (timer/cronômetro); apagado quando pausado
    component LiveChip: Row {
        property string glyph
        property string label
        property bool paused: false
        property color tint: ShellState.mono ? "#ffffff" : ShellState.accent
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        opacity: paused ? 0.5 : 1
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: parent.glyph
            color: parent.tint
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 13
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            text: parent.label
            color: parent.tint
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
            font.features: { "tnum": 1 }
        }
    }

    // "Pulo" da Dock do macOS: com o mouse em cima, cresce a partir do topo
    // com uma mola (passa um pouco do tamanho e assenta)
    component HopScale: SpringAnimation { spring: 4.5; damping: 0.2; epsilon: 0.002 }

    // Painel que entra com atraso, fade e leve zoom, e sai rápido
    component Reveal: Item {
        id: rv
        property bool shown: false
        implicitWidth: childrenRect.width
        implicitHeight: childrenRect.height
        visible: opacity > 0
        opacity: 0
        scale: 0.94
        transformOrigin: Item.TopLeft
        onShownChanged: {
            if (shown) { hide.stop(); show.restart() }
            else       { show.stop(); hide.restart() }
        }
        ParallelAnimation {
            id: show
            SequentialAnimation {
                PauseAnimation { duration: 140 }
                NumberAnimation { target: rv; property: "opacity"; to: 1; duration: 220 }
            }
            NumberAnimation { target: rv; property: "scale"; to: 1; duration: 380; easing.type: Easing.OutCubic }
        }
        ParallelAnimation {
            id: hide
            NumberAnimation { target: rv; property: "opacity"; to: 0; duration: 90 }
            NumberAnimation { target: rv; property: "scale"; to: 0.94; duration: 200 }
        }
    }

    // Hora pequena da ilha: some logo ao abrir e só volta depois que fechou
    NumberAnimation { id: clockHideAnim; target: closedRow; property: "opacity"; to: 0; duration: 90 }
    SequentialAnimation {
        id: clockShowAnim
        PauseAnimation { duration: 180 }
        NumberAnimation { target: closedRow; property: "opacity"; to: 1; duration: 160 }
    }
}
