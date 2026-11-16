// Barra no estilo "Dynamic Island": uma ilha preta centralizada no topo, o
// ponto de entrada de tudo. Fechada mostra a hora; com
// um clique vira o calendário e com SUPER + Space (`qs ipc call island launcher`)
// vira o lançador de apps (com o "+" dele, o criador de web apps); com clique
// direito vira o painel de estilo e cores; SUPER + Esc, o menu de energia;
// SUPER + Shift + V, o histórico da área de transferência; Alt + Tab, as janelas;
// SUPER + ., os emojis; CTRL + SHIFT + Esc, o monitor do sistema.
// Os painéis (lançador, menu rápido, Wi-Fi…) só são criados quando abrem
// (bar/PanelHost) e saem da memória um minuto depois de fechar.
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
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import "../services"

PanelWindow {
    id: bar
    required property var modelData
    screen: modelData

    // Barra "macOS" (Configurações › Aparência › Barra): faixa fina de ponta a
    // ponta no topo, com logo, nome do app, menus e status à direita
    readonly property bool mac: ShellState.barLayout === "mac"
    // SF Pro (a fonte da Apple) não pode ser usada fora dos aparelhos Apple: a Inter é a mais parecida
    readonly property string macFont: "Inter"
    // Painéis que abrem da barra macOS: o mesmo vidro fosco da barra (um pouco mais
    // denso para ler), cantos de 18 e um fio de luz em volta
    readonly property color menuBg: mac ? (ShellState.light ? Qt.rgba(1, 1, 1, 0.72) : Qt.rgba(0.10, 0.09, 0.14, 0.52)) : ShellState.panel
    readonly property int menuRadius: mac ? 18 : ShellState.panelRadius
    readonly property int topGap: mac ? 0 : 6
    // Barra "pill única" (Configurações › Aparência): áreas de trabalho, player,
    // ilha e status dentro de uma pill só, um pouco mais alta
    readonly property bool unified: ShellState.barLayout === "pill" || mac
    readonly property int islandHeight: mac ? 32 : 34
    readonly property int ballGap: unified ? 0 : 8                  // distância bolinha ↔ ilha
    readonly property int ballInset: (islandHeight - 34) / 2         // bolinhas centradas na pill
    // Menu rápido menor em telas baixas (notebook); no monitor externo, tamanho normal
    readonly property real qsScale: (screen?.height ?? 1080) < 900 ? 0.86 : 1
    readonly property int shadowPad: 40   // espaço para a sombra (FloatShadow) não ser cortada
    // Altura máxima de um painel aberto neste monitor (os maiores rolam por dentro)
    readonly property int maxPanel: (screen?.height ?? 1080) - topGap - shadowPad - 16
    // Texto guardado até o painel preguiçoso existir (busca, web app, Alt+Tab)
    property string pendingSearch: ""
    property string webQuery: ""
    property int switcherStep: 1

    // A mola só troca de alvo quando o painel já tem o tamanho real. Enquanto
    // mede, a ilha fica no tamanho atual — não cresce até um chute e corrige.
    readonly property bool pillContentReady:
           (!open || calendarHost.settled)
        && (!launcherOpen || launcherHost.settled)
        && (!styleOpen || styleHost.settled)
        && (!themesOpen || themesHost.settled)
        && (!sysOpen || sysHost.settled)
        && (!emojiOpen || emojiHost.settled)
        && (!switcherOpen || switcherHost.settled)
        && (!clipOpen || clipHost.settled)
        && (!powerOpen || powerHost.settled)
        && (!webappOpen || webHost.settled)
    readonly property real pillTargetW: !pillOpen ? restPillWidth
        : !pillContentReady ? -1
        : themesOpen ? themesHost.contentWidth + 40
        : sysOpen ? sysHost.contentWidth + 40
        : emojiOpen ? emojiHost.contentWidth + 32
        : switcherOpen ? switcherHost.contentWidth + 36
        : clipOpen ? clipHost.contentWidth + 32
        : powerOpen ? powerHost.contentWidth + 44
        : webappOpen ? webHost.contentWidth + 36
        : styleOpen ? styleHost.contentWidth + 36
        : launcherOpen ? launcherHost.contentWidth + (unified ? 56 : 32)
        : open ? calendarHost.contentWidth + 48
        : restPillWidth
    readonly property real pillTargetH: !pillOpen ? islandHeight
        : !pillContentReady ? -1
        : themesOpen ? themesHost.contentHeight + 40
        : sysOpen ? sysHost.contentHeight + 40
        : emojiOpen ? emojiHost.contentHeight + 28
        : switcherOpen ? switcherHost.contentHeight + 36
        : clipOpen ? clipHost.contentHeight + 32
        : powerOpen ? powerHost.contentHeight + 40
        : webappOpen ? webHost.contentHeight + 36
        : styleOpen ? styleHost.contentHeight + 36
        : launcherOpen ? launcherHost.contentHeight + (unified ? 52 : 32)
        : open ? calendarHost.contentHeight + 32
        : islandHeight
    readonly property real pillTargetY: !unified || !pillOpen ? topGap
        : !pillContentReady ? -1
        : launcherOpen ? Math.max(dropY + 4, Math.round(((screen?.height ?? 1080) - launcherHost.contentHeight - 52) / 2) - 40)
        : dropY

    readonly property bool ballContentReady:
           (!qsOpen || qsHost.settled)
        && (!wifiOpen || wifiHost.settled)
        && (!btOpen || btHost.settled)
        && (!phoneOpen || phoneHost.settled)
    readonly property real ballTargetW: !ballOpen || !ballContentReady ? -1
        : qsOpen ? qsHost.contentWidth * qsScale
        : wifiOpen ? wifiHost.contentWidth
        : btOpen ? btHost.contentWidth
        : phoneHost.contentWidth
    readonly property real ballTargetH: !ballOpen || !ballContentReady ? -1
        : qsOpen ? qsHost.contentHeight * qsScale
        : wifiOpen ? wifiHost.contentHeight
        : btOpen ? btHost.contentHeight
        : phoneHost.contentHeight

    readonly property bool mediaContentReady: !mediaOpen || mediaHost.settled
    readonly property real mediaTargetW: mediaOpen && mediaContentReady ? mediaHost.contentWidth : -1
    readonly property real mediaTargetH: mediaOpen && mediaContentReady ? mediaHost.contentHeight : -1

    // Ilha fechada: as bolinhas ficam presas a essa posição, e a ilha aberta
    // cresce por cima delas
    readonly property real restPillWidth: (activityShown ? activityView.implicitWidth : closedRow.implicitWidth) + (unified ? 28 : 36)
    // Metade da ilha fechada, animada: as bolinhas acompanham quando uma
    // atividade estica a ilha (mesma curva da ilha)
    property real restHalf: restPillWidth / 2
    Behavior on restHalf { SpringAnimation { spring: ShellState.springOpen; damping: ShellState.dampOpen; epsilon: 0.25 } }

    // Atividade ao vivo (services/Island): só no monitor em foco e com tudo fechado
    readonly property bool isFocused: screen?.name === Hyprland.focusedMonitor?.name
    readonly property var activity: isFocused && !anyOpen ? Island.activity : null
    readonly property bool activityShown: activity !== null
    // A hora some com painel aberto ou atividade na ilha
    readonly property bool clockHidden: (pillOpen && pillContentReady) || activityShown
    onClockHiddenChanged: {
        if (clockHidden) { clockShowAnim.stop(); clockHideAnim.restart() }
        else             { clockHideAnim.stop(); clockShowAnim.restart() }
    }

    property bool open: false         // calendário
    property bool launcherOpen: false // lançador de apps
    // Super+Espaço segue o estilo escolhido em Aparência › Launcher
    function toggleLauncher() {
        const st = ShellState.launcherStyle
        if (st === "vicinae") Quickshell.execDetached(["sh", "-c", "vicinae toggle || { systemctl --user start vicinae.service; sleep 1; vicinae open; }"])
        else if (st === "launchpad") { launcherOpen = false; LaunchpadState.toggle(bar.screen) }
        else if (st === "spotlight") { launcherOpen = false; LaunchpadState.toggleSpot(bar.screen) }
        else launcherOpen = !launcherOpen
    }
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
    property bool phoneOpen: false    // painel do celular (bar/PhoneMenu)
    property bool mediaOpen: false    // player
    readonly property bool pillOpen: open || launcherOpen || styleOpen || webappOpen || powerOpen || clipOpen || switcherOpen || emojiOpen || sysOpen || themesOpen
    readonly property bool ballOpen: qsOpen || wifiOpen || btOpen || phoneOpen
    readonly property bool anyOpen: pillOpen || ballOpen || mediaOpen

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
        if (name !== "phoneOpen") phoneOpen = false
        if (name !== "mediaOpen") mediaOpen = false
    }
    onLauncherOpenChanged: {
        if (launcherOpen) only("launcherOpen")
        launcherMove = true
        launcherMoveReset.restart()
    }
    // Lançador da pill única: abre no meio da tela sem viajar desde a barra e
    // sem quicar (só cresce rápido a partir do centro)
    property bool launcherMove: false
    readonly property bool calmLauncher: unified && (launcherOpen || launcherMove)
    Timer { id: launcherMoveReset; interval: 450; onTriggered: bar.launcherMove = false }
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
    function openWebApp(query) {
        bar.webQuery = query
        if (webHost.item) {
            webHost.item.initialQuery = query
            bar.webQuery = ""
        }
        bar.webappOpen = true
    }
    onQsOpenChanged: {
        if (qsOpen) only("qsOpen")
        ShellState.quickSettingsOpen = qsOpen
    }
    onWifiOpenChanged: if (wifiOpen) only("wifiOpen")
    onBtOpenChanged: if (btOpen) only("btOpen")
    onPhoneOpenChanged: if (phoneOpen) only("phoneOpen")

    // Bolinha do player ↔ player completo
    property bool mediaClosing: false
    onMediaOpenChanged: {
        if (mediaOpen) only("mediaOpen")
        mediaClosing = !mediaOpen
        mediaClosingReset.restart()
        syncMediaChrome()
    }
    onMediaContentReadyChanged: syncMediaChrome()
    function syncMediaChrome() {
        if (mediaOpen && mediaHost.settled) { mediaShowAnim.stop(); mediaHideAnim.restart() }
        else if (!mediaOpen) { mediaHideAnim.stop(); mediaShowAnim.restart() }
    }
    Timer { id: mediaClosingReset; interval: 450; onTriggered: bar.mediaClosing = false }

    // Bolinha ↔ painel: easing sem "quique" só quando ela está fechando
    property bool qsClosing: false
    onBallOpenChanged: {
        qsClosing = !ballOpen
        qsClosingReset.restart()
        syncBallChrome()
    }
    onBallContentReadyChanged: syncBallChrome()
    function syncBallChrome() {
        const ready = (qsOpen && qsHost.settled) || (wifiOpen && wifiHost.settled)
            || (btOpen && btHost.settled) || (phoneOpen && phoneHost.settled)
        if (ready) { ballShowAnim.stop(); ballHideAnim.restart() }
        else if (!ballOpen) { ballHideAnim.stop(); ballShowAnim.restart() }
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
    // Altura fixa o tempo todo. Se a superfície cresce na hora de abrir, a mola
    // da ilha quebra no meio (o layer shell muda de tamanho). O que não é ilha
    // é transparente e deixa os cliques passarem (mask).
    implicitHeight: screen?.height ?? 1080
    exclusiveZone: topGap + islandHeight  // janelas começam abaixo da ilha fechada
    WlrLayershell.namespace: "quickshell"
    // O lançador abre pelo teclado e precisa dele na hora: Exclusive. Os outros
    // painéis abrem com clique e ficam com o teclado ao serem clicados.
    WlrLayershell.keyboardFocus: typingOpen ? WlrKeyboardFocus.Exclusive
                               : anyOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    color: "transparent"

    // Só a ilha e a bolinha/menu recebem cliques
    mask: Region {
        item: pill
        Region { item: bar.unified && !bar.ballOpen ? null : ballBox }
        Region { item: bar.unified && !bar.mediaOpen ? null : mediaBox }
        Region { item: bar.unified ? pillBg : null }
    }


    // Cafeína: segura o bloqueio/apagar da tela enquanto ligada
    IdleInhibitor {
        window: bar
        enabled: ShellState.caffeine
    }

    // Comandos da ilha (`qs ipc call island …`): o IpcHandler fica no shell.qml
    // e chama os desta ilha quando o monitor dela está em foco (services/Bars)
    property alias api: islandApi
    Component.onCompleted: { Bars.add(bar); Qt.callLater(bar.updateWin) }
    Component.onDestruction: Bars.remove(bar)
    QtObject {
        id: islandApi
        function toggle(): void { bar.open = !bar.open }
        function launcher(): void { bar.toggleLauncher() }
        // Abre a busca já com um texto (ex.: qs ipc call island search ":email")
        function search(text: string): void {
            bar.pendingSearch = text
            if (launcherHost.item) {
                launcherHost.item.pending = text
                bar.pendingSearch = ""
            }
            bar.launcherOpen = false
            bar.launcherOpen = true
        }
        function style(): void { bar.styleOpen = !bar.styleOpen }
        function webapps(query: string): void { if (bar.webappOpen) bar.webappOpen = false; else bar.openWebApp(query) }
        function quickSettings(): void { bar.qsOpen = !bar.qsOpen }
        function notifications(): void { LaunchpadState.toggleNotif(bar.screen) }
        function wifi(): void { bar.wifiOpen = !bar.wifiOpen }
        function bluetooth(): void { bar.btOpen = !bar.btOpen }
        function phone(): void { bar.phoneOpen = !bar.phoneOpen }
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
            if (!bar.switcherOpen) {
                bar.switcherStep = step
                const had = switcherHost.item !== null
                bar.switcherOpen = true
                if (had && switcherHost.item) switcherHost.item.open(step)
            } else if (switcherHost.item) switcherHost.item.move(step)
        }
        function switcherDone(commit: int): void {
            if (commit && bar.switcherOpen && switcherHost.item) switcherHost.item.commit()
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

    // ---- Pill única (parecida com a do ML4W): uma pill larga no centro com
    // borda em degradê; à esquerda o lançador e as áreas de trabalho, no meio a
    // ilha (relógio e atividades) e à direita os botões dos menus. Os painéis
    // do player e do menu rápido abrem logo abaixo, presos à ponta direita.
    // Janela em foco neste monitor (para a pill única): guarda a última daqui
    readonly property var activeTop: Hyprland.activeToplevel
    readonly property string liveTitle: isFocused ? (activeTop?.title ?? "") : winTitle
    property string winTitle: ""
    property string winIcon: ""
    onLiveTitleChanged: updateWin()
    onActiveTopChanged: updateWin()
    function updateWin() {
        if (!isFocused) return
        const ws = Hyprland.monitorFor(screen)?.activeWorkspace
        const empty = !ws || ws.toplevels.values.length === 0
        winTitle = empty ? "" : (activeTop?.title ?? "")
        const cls = activeTop?.wayland?.appId || activeTop?.lastIpcObject?.class || ""
        const e = cls ? (DesktopEntries.heuristicLookup ? DesktopEntries.heuristicLookup(cls) : DesktopEntries.byId(cls)) : null
        winIcon = empty ? "" : (e?.icon ?? cls)
        // nome do app para a barra macOS (os do Orbe pelo título da janela)
        winApp = empty ? "" : cls === "org.quickshell" ? (activeTop?.title ?? "").replace(/^Orbe /, "") : (e?.name ?? cls)
    }
    property string winApp: ""
    Connections {
        target: Hyprland.monitorFor(bar.screen)
        function onActiveWorkspaceChanged() { bar.updateWin() }
    }
    property real dropX: -1
    function dropFrom(item) { dropX = item.mapToItem(null, item.width / 2, 0).x }
    function clampX(cx, w) { return Math.round(Math.max(10, Math.min(width - w - 10, cx - w / 2))) }
    readonly property real dropY: topGap + islandHeight + 8          // painéis abrem logo abaixo da pill
    onAnyOpenChanged: if (!anyOpen) dropReset.restart()
    Timer { id: dropReset; interval: 500; onTriggered: if (!bar.anyOpen) bar.dropX = -1 }
    readonly property real unifiedWidth: Math.min(width - 20, Math.max(680, 2 * Math.max(leftRow.implicitWidth, rightRow.implicitWidth) + restPillWidth + 64))
    PwObjectTracker { objects: [ Pipewire.defaultAudioSink ] }
    readonly property var sinkAudio: Pipewire.defaultAudioSink?.audio ?? null
    FloatShadow { target: pillBg; screenWidth: bar.width; visible: bar.unified; lift: bar.anyOpen ? 0.6 : unifiedHover.hovered ? 0.35 : 0 }
    Rectangle {
        id: pillBg
        visible: bar.unified
        x: bar.mac ? 0 : Math.round((bar.width - width) / 2)
        y: bar.topGap
        width: bar.mac ? bar.width : bar.unifiedWidth
        height: bar.islandHeight
        radius: bar.mac ? 0 : ShellState.rMd
        // Borda: degradê vertical na cor de destaque (mais forte em cima)
        gradient: bar.mac ? null : pillGrad
        color: "transparent"
        Gradient {
            id: pillGrad
            GradientStop { position: 0; color: Qt.alpha(ShellState.mono ? ShellState.fg : ShellState.accent, 0.85) }
            GradientStop { position: 1; color: Qt.alpha(ShellState.mono ? ShellState.fg : ShellState.accent, 0.15) }
        }
        Behavior on width { enabled: !bar.mac; SpringAnimation { spring: 4; damping: 0.4; epsilon: 0.25 } }
        Rectangle {
            anchors.fill: parent
            anchors.margins: bar.mac ? 0 : 2
            radius: bar.mac ? 0 : parent.radius - 2
            // macOS Tahoe: sem fundo (só o wallpaper); com "Mostrar fundo da barra", um véu suave
            // faixa de vidro fosco (o Hyprland borra o wallpaper atrás); sem fundo se desligado
            color: bar.mac ? (ShellState.macBarBg ? (ShellState.light ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0.08, 0.07, 0.12, 0.42)) : "transparent") : ShellState.panel
        }
        // fio de luz embaixo
        Rectangle { visible: bar.mac && ShellState.macBarBg; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, ShellState.light ? 0.5 : 0.10) }
        GlassRim { visible: !bar.mac; anchors.fill: parent; radius: parent.radius; z: 10 }
        HoverHandler { id: unifiedHover }
        // A ilha desce para virar painel: a hora continua aqui na pill
        Clock {
            visible: !bar.mac
            anchors.centerIn: parent
            opacity: bar.pillOpen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
        }

        // ---- Esquerda: lançador + áreas de trabalho ----
        Row {
            id: leftRow
            x: bar.mac ? 8 : 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: bar.mac ? 0 : 10
            // macOS: logo (menu do sistema), nome do app em foco e o menu Janela
            Item {
                visible: bar.mac
                width: 40; height: 26
                anchors.verticalCenter: parent.verticalCenter
                Rectangle { anchors.fill: parent; radius: 7; color: logoA.containsMouse || logoMenu.visible ? Qt.alpha(ShellState.fg, 0.16) : "transparent" }
                OrbDot { anchors.centerIn: parent; width: 15; height: 15 }   // o orbe do Orbe
                MouseArea { id: logoA; anchors.fill: parent; hoverEnabled: true; onClicked: { logoMenu.at = parent.mapToItem(bar.contentItem, 0, 0).x; logoMenu.visible = !logoMenu.visible } }
            }
            Repeater {
                model: bar.mac ? [{ t: bar.appName, bold: true, menu: "app" }, { t: I18n.t("Arquivo"), menu: "file" }, { t: I18n.t("Editar"), menu: "edit" },
                                  { t: I18n.t("Visualizar"), menu: "view" }, { t: I18n.t("Janela"), menu: "win" }, { t: I18n.t("Ajuda"), menu: "help" }] : []
                Item {
                    required property var modelData
                    width: mT.implicitWidth + 22; height: 26
                    anchors.verticalCenter: parent.verticalCenter
                    Rectangle { anchors.fill: parent; radius: 6; color: mA.containsMouse ? Qt.alpha(ShellState.fg, 0.16) : "transparent" }
                    Text {
                        id: mT
                        anchors.centerIn: parent
                        text: parent.modelData.t
                        color: ShellState.fg
                        font.family: bar.macFont; font.pixelSize: 14
                        font.weight: parent.modelData.bold ? Font.Bold : Font.Medium
                    }
                    MouseArea {
                        id: mA
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            const mm = ({ app: appMenu, file: fileMenu, edit: editMenu, view: viewMenu, win: winMenu, help: helpMenu })[parent.modelData.menu]
                            mm.at = parent.mapToItem(bar.contentItem, 0, 0).x
                            mm.visible = !mm.visible
                        }
                    }
                }
            }
            BarButton { visible: !bar.mac; glyph: "󰀻"; onClicked: { bar.dropX = -1; bar.toggleLauncher() } }
            Row {
                id: wsRow
                visible: !bar.mac
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                readonly property var monitor: Hyprland.monitorFor(bar.screen)
                Repeater {
                    model: 5
                    Rectangle {
                        required property int index
                        readonly property int wsId: index + 1 + (Quickshell.screens.length > 1 && !bar.screen.name.startsWith("eDP") ? 5 : 0)
                        readonly property var ws: Hyprland.workspaces.values.find(w => w.id === wsId)
                        readonly property bool focused: wsRow.monitor?.activeWorkspace?.id === wsId
                        readonly property bool occupied: ws !== undefined && ws.toplevels.values.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: focused ? 24 : 9
                        height: 9
                        radius: 4.5
                        color: focused ? (ShellState.mono ? ShellState.fg : ShellState.accent)
                             : occupied ? ShellState.textDim : ShellState.s4
                        Behavior on width { SpringAnimation { spring: 4; damping: 0.4; epsilon: 0.25 } }
                        Behavior on color { ColorAnimation { duration: 150 } }
                        TapHandler {
                            margin: 4
                            onTapped: Hyprland.dispatch("hl.dsp.focus({ workspace = " + parent.wsId + " })")
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                    }
                }
                WheelHandler {
                    onWheel: ev => Hyprland.dispatch(ev.angleDelta.y > 0
                        ? "hl.dsp.focus({ workspace = 'm-1' })"
                        : "hl.dsp.focus({ workspace = 'm+1' })")
                }
            }
        }

        // Janela em foco neste monitor: ícone do app e título
        Row {
            id: winRow
            anchors.left: leftRow.right
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            readonly property real room: pillBg.width / 2 - bar.restPillWidth / 2 - leftRow.x - leftRow.width - 22
            visible: !bar.mac && bar.winTitle !== "" && room > 60
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: 18; height: 18
                source: bar.winIcon !== "" ? ShellState.icon(bar.winIcon, "application-x-executable") : ""
                visible: source != ""
                sourceSize: Qt.size(36, 36)
                asynchronous: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, winRow.room - 26)
                elide: Text.ElideRight
                text: bar.winTitle
                color: ShellState.fgSoft
                font.family: ShellState.uiFont
                font.pixelSize: 13
            }
        }

        // ---- Direita: os menus ----
        Row {
            id: rightRow
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            BarButton {
                id: bMedia
                visible: !bar.mac
                glyph: "󰎆"
                lit: Music.playing
                onClicked: { bar.dropFrom(bMedia); bar.mediaOpen = true }
                onRightClicked: Media.player ? Media.player.togglePlaying() : bar.mediaOpen = true
            }
            BarButton {
                readonly property bool on: Bluetooth.defaultAdapter?.enabled ?? false
                glyph: on ? "󰂯" : "󰂲"
                id: bBt
                dim: !on
                onClicked: { bar.dropFrom(bBt); bar.btOpen = true }
            }
            BarButton {
                readonly property real v: bar.sinkAudio?.volume ?? 0
                readonly property bool muted: bar.sinkAudio?.muted ?? false
                glyph: muted ? "󰝟" : v > 0.6 ? "󰕾" : v > 0.2 ? "󰖀" : "󰕿"
                id: bVol
                visible: !bar.mac
                dim: muted
                onClicked: { bar.dropFrom(bVol); bar.qsOpen = true }
                onRightClicked: if (bar.sinkAudio) bar.sinkAudio.muted = !bar.sinkAudio.muted
                onWheeled: up => { if (bar.sinkAudio) bar.sinkAudio.volume = Math.max(0, Math.min(1, bar.sinkAudio.volume + (up ? 0.05 : -0.05))) }
            }
            // Bateria do Tahoe: "96%" + pilha deitada com contorno e nível
            Item {
                id: macBat
                visible: bar.mac && ball.hasBattery
                width: batRow.implicitWidth + 16; height: 26
                anchors.verticalCenter: parent.verticalCenter
                Rectangle { anchors.fill: parent; radius: 6; color: batA.containsMouse ? Qt.alpha(ShellState.fg, 0.16) : "transparent" }
                Row {
                    id: batRow
                    anchors.centerIn: parent
                    spacing: 5
                    Text { anchors.verticalCenter: parent.verticalCenter; text: Math.round(ball.level * 100) + "%"; color: ShellState.fg; font.family: bar.macFont; font.pixelSize: 13; font.weight: Font.Medium }
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 25; height: 12
                        Rectangle {
                            width: 23; height: 12; radius: 3.5
                            color: "transparent"
                            border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.5)
                            Rectangle {
                                x: 2; y: 2
                                width: Math.max(2, (parent.width - 4) * ball.level); height: parent.height - 4; radius: 1.8
                                color: !ball.plugged && ball.level <= 0.2 ? ShellState.red : ball.plugged ? "#30d158" : ShellState.fg
                            }
                            Text { visible: ball.plugged; anchors.centerIn: parent; text: "󱐋"; color: ShellState.bg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 9 }
                        }
                        Rectangle { x: 23.5; anchors.verticalCenter: parent.verticalCenter; width: 1.5; height: 4; radius: 0.75; color: Qt.alpha(ShellState.fg, 0.5) }
                    }
                }
                MouseArea { id: batA; anchors.fill: parent; hoverEnabled: true; onClicked: { bar.dropFrom(macBat); bar.qsOpen = true } }
            }
            BarButton {
                visible: ball.hasBattery && !bar.mac
                glyph: bar.mac ? (ball.plugged ? "󰢟" : ball.level > 0.85 ? "" : ball.level > 0.6 ? "" : ball.level > 0.35 ? "" : ball.level > 0.12 ? "" : "")
                     : ball.plugged ? "󰂄" : ball.level > 0.9 ? "󰁹" : ball.level > 0.6 ? "󰂀" : ball.level > 0.3 ? "󰁾" : ball.level > 0.15 ? "󰁼" : "󰂃"
                label: Math.round(ball.level * 100) + "%"
                id: bBat
                warn: !ball.plugged && ball.level <= 0.2
                onClicked: { bar.dropFrom(bBat); bar.qsOpen = true }
            }
            BarButton {
                glyph: !ball.online ? "󰤮" : ["󰤟", "󰤟", "󰤢", "󰤨"][ball.bars]
                id: bWifi
                dim: !ball.online
                onClicked: { bar.dropFrom(bWifi); bar.wifiOpen = true }
            }
            BarButton {
                visible: !bar.mac
                glyph: Notifs.count > 0 ? "󰂚" : "󰂜"
                id: bBell
                badge: Notifs.count > 0
                onClicked: LaunchpadState.toggleNotif(bar.screen)   // Central de Notificações (como no macOS)
            }
            BarButton { id: bPower; visible: !bar.mac; glyph: "󰐥"; onClicked: { bar.dropFrom(bPower); bar.powerOpen = true } }
            // macOS: Central de Controle, Spotlight e data/hora (abre a Central de Notificações)
            BarButton { visible: bar.mac; glyph: "󰍉"; onClicked: { bar.dropX = -1; bar.toggleLauncher() } }
            Item {
                id: bCC
                visible: bar.mac
                width: 36; height: 26
                anchors.verticalCenter: parent.verticalCenter
                Rectangle { anchors.fill: parent; radius: 6; color: ccA.containsMouse || bar.qsOpen ? Qt.alpha(ShellState.fg, 0.16) : "transparent" }
                Column {
                    anchors.centerIn: parent
                    spacing: 2
                    Repeater {
                        model: [true, false]   // de cima ligado (bolinha à direita), de baixo desligado
                        Rectangle {
                            required property bool modelData
                            width: 18; height: 7; radius: 3.5
                            color: "transparent"
                            border.width: 1.2; border.color: ShellState.fg
                            Rectangle {
                                width: 5; height: 5; radius: 2.5
                                anchors.verticalCenter: parent.verticalCenter
                                x: parent.modelData ? parent.width - width - 1 : 1
                                color: ShellState.fg
                            }
                        }
                    }
                }
                MouseArea { id: ccA; anchors.fill: parent; hoverEnabled: true; onClicked: { bar.dropFrom(bCC); bar.qsOpen = !bar.qsOpen } }
            }
            Item {
                visible: bar.mac
                width: dateT.implicitWidth + 18; height: 26
                anchors.verticalCenter: parent.verticalCenter
                Rectangle { anchors.fill: parent; radius: 6; color: dateA.containsMouse ? Qt.alpha(ShellState.fg, 0.16) : "transparent" }
                Text {
                    id: dateT
                    anchors.centerIn: parent
                    property real now: Date.now()
                    Timer { interval: 10000; running: bar.mac; repeat: true; onTriggered: parent.now = Date.now() }
                    text: {
                        const d = new Date(now)
                        // "Dom 15 de nov 19:25" (pt) / "Sun 15 Nov 7:25 PM" (en), como no macOS
                        const pt = I18n.locale.name.startsWith("pt")
                        const day = d.toLocaleDateString(I18n.locale, pt ? "ddd d 'de' MMM" : "ddd d MMM").replace(/\./g, "")
                        return day.charAt(0).toUpperCase() + day.slice(1) + "  " + d.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
                    }
                    color: ShellState.fg
                    font.family: bar.macFont; font.pixelSize: 14; font.weight: Font.Medium
                }
                MouseArea { id: dateA; anchors.fill: parent; hoverEnabled: true; onClicked: LaunchpadState.toggleNotif(bar.screen) }
            }
        }
    }

    // ---- Menus da barra macOS ----
    // Nome do app em foco (o "Finder" da barra do macOS)
    readonly property string appName: winApp || "Orbe"
    function hl(cmd) { Hyprland.dispatch(cmd) }
    MacMenu {
        id: logoMenu
        win: bar
        items: [
            { t: I18n.t("Sobre este computador"), run: () => Quickshell.execDetached(["qs", "ipc", "call", "settings", "openPage", "about"]) },
            { sep: true },
            { t: I18n.t("Configurações do Sistema…"), run: () => Quickshell.execDetached(["qs", "ipc", "call", "settings", "open"]) },
            { t: I18n.t("Loja de apps…"), run: () => Quickshell.execDetached(["qs", "ipc", "call", "store", "toggle"]) },
            { sep: true },
            { t: I18n.t("Forçar encerramento…"), k: "Ctrl Shift Esc", run: () => Quickshell.execDetached(["qs", "ipc", "call", "monitor", "tab", "apps"]) },
            { sep: true },
            { t: I18n.t("Repouso"), run: () => Quickshell.execDetached(["systemctl", "suspend"]) },
            { t: I18n.t("Reiniciar…"), run: () => { bar.powerOpen = true } },
            { t: I18n.t("Desligar…"), run: () => { bar.powerOpen = true } },
            { sep: true },
            { t: I18n.t("Bloquear tela"), k: "Super L", run: () => Quickshell.execDetached(["loginctl", "lock-session"]) },
            { t: I18n.t("Encerrar sessão…"), run: () => { bar.powerOpen = true } }
        ]
    }
    MacMenu {
        id: appMenu
        win: bar
        items: [
            { t: I18n.t("Nova janela"), run: () => { const c = Hyprland.activeToplevel?.lastIpcObject?.class ?? ""; const e = c ? DesktopEntries.heuristicLookup(c) : null; if (e) ShellState.launch(e.command, e.workingDirectory) }, off: !Hyprland.activeToplevel },
            { sep: true },
            { t: I18n.t("Tela cheia"), k: "Super F", run: () => bar.hl("hl.dsp.window.fullscreen()") , off: !Hyprland.activeToplevel },
            { t: I18n.t("Janela flutuante"), k: "Super V", run: () => bar.hl("hl.dsp.window.float({ action = 'toggle' })"), off: !Hyprland.activeToplevel },
            { sep: true },
            { t: I18n.t("Fechar janela"), k: "Super W", run: () => bar.hl("hl.dsp.window.close()"), off: !Hyprland.activeToplevel }
        ]
    }
    // atalho de teclado mandado para a janela em foco (Copiar, Colar, Zoom…)
    function keys(mods, key) { hl(`hl.dsp.send_shortcut({ mods = "${mods}", key = "${key}" })`) }
    readonly property bool hasWin: !!Hyprland.activeToplevel
    MacMenu {
        id: fileMenu
        win: bar
        items: [
            { g: "󰐕", t: I18n.t("Nova janela"), k: "Ctrl N", run: () => bar.keys("CTRL", "N"), off: !bar.hasWin },
            { g: "󰐕", t: I18n.t("Nova aba"), k: "Ctrl T", run: () => bar.keys("CTRL", "T"), off: !bar.hasWin },
            { g: "󰈔", t: I18n.t("Abrir…"), k: "Ctrl O", run: () => bar.keys("CTRL", "O"), off: !bar.hasWin },
            { sep: true },
            { g: "󰆓", t: I18n.t("Salvar"), k: "Ctrl S", run: () => bar.keys("CTRL", "S"), off: !bar.hasWin },
            { g: "󰐪", t: I18n.t("Imprimir…"), k: "Ctrl P", run: () => bar.keys("CTRL", "P"), off: !bar.hasWin },
            { sep: true },
            { g: "󰅖", t: I18n.t("Fechar janela"), k: "Super W", run: () => bar.hl("hl.dsp.window.close()"), off: !bar.hasWin }
        ]
    }
    MacMenu {
        id: editMenu
        win: bar
        items: [
            { g: "󰕌", t: I18n.t("Desfazer"), k: "Ctrl Z", run: () => bar.keys("CTRL", "Z"), off: !bar.hasWin },
            { g: "󰑎", t: I18n.t("Refazer"), k: "Ctrl Shift Z", run: () => bar.keys("CTRL SHIFT", "Z"), off: !bar.hasWin },
            { sep: true },
            { g: "󰆐", t: I18n.t("Recortar"), k: "Ctrl X", run: () => bar.keys("CTRL", "X"), off: !bar.hasWin },
            { g: "󰆏", t: I18n.t("Copiar"), k: "Ctrl C", run: () => bar.keys("CTRL", "C"), off: !bar.hasWin },
            { g: "󰆒", t: I18n.t("Colar"), k: "Ctrl V", run: () => bar.keys("CTRL", "V"), off: !bar.hasWin },
            { g: "󰒆", t: I18n.t("Selecionar tudo"), k: "Ctrl A", run: () => bar.keys("CTRL", "A"), off: !bar.hasWin },
            { sep: true },
            { g: "󰍉", t: I18n.t("Buscar…"), k: "Ctrl F", run: () => bar.keys("CTRL", "F"), off: !bar.hasWin },
            { g: "󰞅", t: I18n.t("Emojis e símbolos"), k: "Super .", run: () => Quickshell.execDetached(["qs", "ipc", "call", "island", "emoji"]) }
        ]
    }
    MacMenu {
        id: viewMenu
        win: bar
        items: [
            { g: "󰛭", t: I18n.t("Aumentar zoom"), k: "Ctrl +", run: () => bar.keys("CTRL", "equal"), off: !bar.hasWin },
            { g: "󰛬", t: I18n.t("Diminuir zoom"), k: "Ctrl −", run: () => bar.keys("CTRL", "minus"), off: !bar.hasWin },
            { g: "󰍉", t: I18n.t("Tamanho real"), k: "Ctrl 0", run: () => bar.keys("CTRL", "0"), off: !bar.hasWin },
            { sep: true },
            { g: "󰊓", t: I18n.t("Entrar em tela cheia"), k: "Super F", run: () => bar.hl("hl.dsp.window.fullscreen()"), off: !bar.hasWin }
        ]
    }
    MacMenu {
        id: helpMenu
        win: bar
        items: [
            { g: "󰌌", t: I18n.t("Atalhos do teclado"), k: "Super K", run: () => Quickshell.execDetached(["qs", "ipc", "call", "keybinds", "toggle"]) },
            { g: "󰓙", t: I18n.t("Diagnóstico do sistema"), run: () => Quickshell.execDetached(["qs", "ipc", "call", "settings", "openPage", "doctor"]) },
            { g: "󰋼", t: I18n.t("Sobre o Orbe"), run: () => Quickshell.execDetached(["qs", "ipc", "call", "settings", "openPage", "about"]) }
        ]
    }
    MacMenu {
        id: winMenu
        win: bar
        items: [
            { t: I18n.t("Tela cheia"), run: () => bar.hl("hl.dsp.window.fullscreen()"), off: !Hyprland.activeToplevel },
            { t: I18n.t("Janela flutuante"), run: () => bar.hl("hl.dsp.window.float({ action = 'toggle' })"), off: !Hyprland.activeToplevel },
            { t: I18n.t("Fixar em todas as áreas"), run: () => bar.hl("hl.dsp.window.pin()"), off: !Hyprland.activeToplevel },
            { sep: true },
            { t: I18n.t("Mover para a área 1"), run: () => bar.hl("hl.dsp.window.move({ workspace = ORBE_WS(1) })"), off: !Hyprland.activeToplevel },
            { t: I18n.t("Mover para a área 2"), run: () => bar.hl("hl.dsp.window.move({ workspace = ORBE_WS(2) })"), off: !Hyprland.activeToplevel },
            { t: I18n.t("Mover para a área 3"), run: () => bar.hl("hl.dsp.window.move({ workspace = ORBE_WS(3) })"), off: !Hyprland.activeToplevel },
            { sep: true },
            { t: I18n.t("Visão geral das janelas"), k: "Super Tab", run: () => Quickshell.execDetached(["qs", "ipc", "call", "overview", "toggle"]) }
        ]
    }

    // Sombras de verdade (bar/FloatShadow): sobem quando o painel abre ou com o mouse em cima
    FloatShadow { target: pill; screenWidth: bar.width; visible: !bar.unified || bar.pillOpen; lift: bar.pillOpen ? 1 : pillHover.hovered ? 0.35 : 0 }
    Rectangle {
        id: pill
        x: bar.unified && bar.pillOpen && bar.dropX >= 0 && !bar.launcherOpen ? bar.clampX(bar.dropX, width) : Math.round((bar.width - width) / 2)
        y: bar.pillTargetY >= 0 ? bar.pillTargetY : bar.topGap
        Behavior on y {
            enabled: bar.unified && !bar.calmLauncher
            SpringAnimation { spring: bar.closing ? ShellState.springClose : ShellState.springOpen; damping: bar.closing ? ShellState.dampClose : ShellState.dampOpen; epsilon: 0.25 }
        }
        z: 2   // por cima das bolinhas quando aberta
        width: bar.pillTargetW > 0 ? bar.pillTargetW : bar.restPillWidth
        height: bar.pillTargetH > 0 ? bar.pillTargetH : bar.islandHeight
        radius: Math.min(height / 2, bar.menuRadius)
        readonly property bool bare: bar.unified && !bar.pillOpen   // dentro da pill única
        // barra macOS: a ilha só aparece com painel aberto ou atividade ao vivo
        visible: !(bar.mac && !bar.pillOpen && !bar.activityShown && !bar.closing)
        color: bare ? Qt.alpha(bar.menuBg, 0) : bar.menuBg
        Behavior on color { ColorAnimation { duration: 140 } }
        border.width: bare ? 0 : bar.mac ? 1 : ShellState.panelBorder
        border.color: bar.mac ? Qt.rgba(1, 1, 1, 0.12) : ShellState.panelEdge
        // Vidro líquido (só no estilo Vidro)
        GlassRim { anchors.fill: parent; radius: parent.radius; z: 10; visible: ShellState.style === "glass" && !pill.bare }

        Behavior on width {
            SpringAnimation {   // mola: abre com balanço, fecha firme
                spring: bar.calmLauncher ? 9 : bar.closing ? ShellState.springClose : ShellState.springOpen
                damping: bar.calmLauncher ? 1 : bar.closing ? ShellState.dampClose : ShellState.dampOpen
                epsilon: 0.25
            }
        }
        Behavior on height {
            SpringAnimation {   // mola: abre com balanço, fecha firme
                spring: bar.calmLauncher ? 9 : bar.closing ? ShellState.springClose : ShellState.springOpen
                damping: bar.calmLauncher ? 1 : bar.closing ? ShellState.dampClose : ShellState.dampOpen
                epsilon: 0.25
            }
        }


        TapHandler {
            enabled: !bar.pillOpen
            onTapped: { bar.dropX = -1; bar.activityShown ? bar.activityTapped() : Recorder.recording ? Recorder.stop() : LaunchpadState.toggleNotif(bar.screen) }   // relógio: Central de Notificações (como no macOS)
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
        scale: pillHover.hovered && !bar.pillOpen && !bar.unified ? 1.12 : 1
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
                    tint: ShellState.red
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
                    tint: ShellState.blue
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
                    tint: Focus.pomoPhase === "work" ? (ShellState.mono ? "#ffffff" : ShellState.accent) : ShellState.green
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
                    OrbDot { visible: Island.camShown; width: 7; height: 7; color: ShellState.green; anchors.verticalCenter: parent.verticalCenter }
                    OrbDot { visible: Island.micOn; width: 7; height: 7; color: ShellState.orange; anchors.verticalCenter: parent.verticalCenter }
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

            // Conteúdos abertos (entram com fade e leve zoom). Cada um só é
            // criado na primeira abertura (PanelHost).
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 16
                transformOrigin: Item.Top
                live: bar.open
                shown: bar.open && calendarHost.settled
                PanelHost {
                    id: calendarHost
                    open: bar.open
                    sourceComponent: Component {
                        IslandCalendar { onCloseRequested: bar.open = false }
                    }
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 16
                transformOrigin: Item.Top
                live: bar.launcherOpen
                shown: bar.launcherOpen && launcherHost.settled
                PanelHost {
                    id: launcherHost
                    open: bar.launcherOpen
                    sourceComponent: Component {
                        Launcher {
                            grand: bar.unified
                            look: ShellState.launcherStyle === "spotlight" ? "spotlight" : "classic"
                            onCloseRequested: bar.launcherOpen = false
                            onWebAppRequested: url => bar.openWebApp(url)
                            // Ações da busca que abrem outro painel da ilha
                            onPanelRequested: name => { bar.launcherOpen = false; bar[name] = true }
                        }
                    }
                    onReady: panel => {
                        if (bar.pendingSearch !== "") {
                            panel.pending = bar.pendingSearch
                            bar.pendingSearch = ""
                        }
                    }
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 18
                transformOrigin: Item.Top
                live: bar.styleOpen
                shown: bar.styleOpen && styleHost.settled
                PanelHost {
                    id: styleHost
                    open: bar.styleOpen
                    sourceComponent: Component {
                        StylePanel {
                            maxHeight: bar.maxPanel - 36
                            onCloseRequested: bar.styleOpen = false
                        }
                    }
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 20
                transformOrigin: Item.Top
                live: bar.themesOpen
                shown: bar.themesOpen && themesHost.settled
                PanelHost {
                    id: themesHost
                    open: bar.themesOpen
                    sourceComponent: Component {
                        ThemesPanel { onCloseRequested: bar.themesOpen = false }
                    }
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 20
                transformOrigin: Item.Top
                live: bar.sysOpen
                shown: bar.sysOpen && sysHost.settled
                PanelHost {
                    id: sysHost
                    open: bar.sysOpen
                    sourceComponent: Component {
                        SystemPanel { onCloseRequested: bar.sysOpen = false }
                    }
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 16
                transformOrigin: Item.Top
                live: bar.emojiOpen
                shown: bar.emojiOpen && emojiHost.settled
                PanelHost {
                    id: emojiHost
                    open: bar.emojiOpen
                    sourceComponent: Component {
                        EmojiPanel { onCloseRequested: bar.emojiOpen = false }
                    }
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 18
                transformOrigin: Item.Top
                live: bar.switcherOpen
                shown: bar.switcherOpen && switcherHost.settled
                PanelHost {
                    id: switcherHost
                    open: bar.switcherOpen
                    sourceComponent: Component {
                        WindowSwitcher { onCloseRequested: bar.switcherOpen = false }
                    }
                    onReady: panel => panel.open(bar.switcherStep)
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 16
                transformOrigin: Item.Top
                live: bar.clipOpen
                shown: bar.clipOpen && clipHost.settled
                PanelHost {
                    id: clipHost
                    open: bar.clipOpen
                    sourceComponent: Component {
                        ClipboardPanel { onCloseRequested: bar.clipOpen = false }
                    }
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 20
                transformOrigin: Item.Top
                live: bar.powerOpen
                shown: bar.powerOpen && powerHost.settled
                PanelHost {
                    id: powerHost
                    open: bar.powerOpen
                    sourceComponent: Component {
                        PowerPanel { onCloseRequested: bar.powerOpen = false }
                    }
                }
            }
            Reveal {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 18
                transformOrigin: Item.Top
                live: bar.webappOpen
                shown: bar.webappOpen && webHost.settled
                PanelHost {
                    id: webHost
                    open: bar.webappOpen
                    sourceComponent: Component {
                        WebAppPanel { onCloseRequested: bar.webappOpen = false }
                    }
                    onReady: panel => {
                        if (bar.webQuery !== "") {
                            panel.initialQuery = bar.webQuery
                            bar.webQuery = ""
                        }
                    }
                }
            }
        }
    }

    // Bolinha de status (Wi-Fi + bateria), colada à direita da ilha. Ela se
    // transforma no menu rápido (clique esquerdo) ou no de Wi-Fi (direito),
    // como a ilha vira o calendário, mas presa pela esquerda: cresce para a
    // direita e para baixo.
    FloatShadow { target: ballBox; screenWidth: bar.width; visible: !bar.unified || bar.ballOpen; lift: bar.ballOpen ? 1 : ballHover.hovered ? 0.35 : 0 }
    Rectangle {
        id: ballBox
        // Ao lado da ilha; se o painel aberto não couber (tela estreita), encosta na
        // borda direita e desce para abrir logo abaixo da ilha, sem cobrir o relógio
        readonly property real sideX: bar.width / 2 + bar.restHalf + bar.ballGap
        readonly property bool squeezed: bar.width - width - 10 < sideX
        x: bar.unified ? bar.clampX(bar.dropX >= 0 ? bar.dropX : pillBg.x + pillBg.width - 30, width)
         : squeezed ? bar.width - width - 10 : sideX
        y: bar.unified ? (bar.ballOpen ? bar.dropY : bar.topGap + 5)
         : squeezed ? bar.topGap + bar.islandHeight + 8 : bar.topGap
        // Atrás da ilha aberta (o vidro é transparente) ela some; na pill única só aparece aberta
        opacity: bar.unified ? (bar.ballOpen || bar.qsClosing ? 1 : 0) : bar.pillOpen && !bar.ballOpen ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        Behavior on y {
            SpringAnimation {
                spring: bar.unified && !bar.qsClosing ? 3.5 : 6
                damping: bar.unified && !bar.qsClosing ? 0.32 : 0.7
                epsilon: 0.25
            }
        }
        width: bar.ballTargetW > 1 ? bar.ballTargetW : ball.width
        height: bar.ballTargetH > 1 ? bar.ballTargetH : ball.height
        radius: Math.min(height / 2, bar.menuRadius)
        readonly property bool bare: bar.unified && !bar.ballOpen
        color: bare ? Qt.alpha(bar.menuBg, 0) : bar.menuBg
        Behavior on color { ColorAnimation { duration: 140 } }
        border.width: bare ? 0 : bar.mac ? 1 : ShellState.panelBorder
        border.color: bar.mac ? Qt.rgba(1, 1, 1, 0.12) : ShellState.panelEdge
        // Vidro líquido (só no estilo Vidro)
        GlassRim { anchors.fill: parent; radius: parent.radius; z: 10; visible: ShellState.style === "glass" && !ballBox.bare }

        Behavior on width {
            SpringAnimation {   // mola: abre com balanço, fecha firme
                spring: bar.qsClosing ? ShellState.springClose : ShellState.springOpen
                damping: bar.qsClosing ? ShellState.dampClose : ShellState.dampOpen
                epsilon: 0.25
            }
        }
        Behavior on height {
            SpringAnimation {   // mola: abre com balanço, fecha firme
                spring: bar.qsClosing ? ShellState.springClose : ShellState.springOpen
                damping: bar.qsClosing ? ShellState.dampClose : ShellState.dampOpen
                epsilon: 0.25
            }
        }


        // Mãozinha no cursor e "pulo" enquanto é bolinha
        HoverHandler {
            id: ballHover
            enabled: !bar.ballOpen && !bar.unified
            cursorShape: Qt.PointingHandCursor
        }
        transformOrigin: Item.Top
        scale: ballHover.hovered && !bar.ballOpen ? (bar.unified ? 1.08 : 1.15) : 1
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

            StatusBall { id: ball; color: ballBox.bare ? "transparent" : bar.menuBg }

            Reveal {
                live: bar.qsOpen
                shown: bar.qsOpen && qsHost.settled
                PanelHost {
                    id: qsHost
                    open: bar.qsOpen
                    sourceComponent: Component {
                        QuickSettings {
                            scale: bar.qsScale
                            transformOrigin: Item.TopLeft
                            maxHeight: bar.maxPanel / bar.qsScale
                            height: implicitHeight
                            onCloseRequested: bar.qsOpen = false
                            onOpenWifi: bar.wifiOpen = true
                            onOpenBluetooth: bar.btOpen = true
                            onOpenPhone: bar.phoneOpen = true
                        }
                    }
                }
            }
            Reveal {
                live: bar.wifiOpen
                shown: bar.wifiOpen && wifiHost.settled
                PanelHost {
                    id: wifiHost
                    open: bar.wifiOpen
                    sourceComponent: Component {
                        WifiMenu {
                            height: implicitHeight
                            onCloseRequested: bar.wifiOpen = false
                        }
                    }
                }
            }
            Reveal {
                live: bar.btOpen
                shown: bar.btOpen && btHost.settled
                PanelHost {
                    id: btHost
                    open: bar.btOpen
                    sourceComponent: Component {
                        BluetoothMenu {
                            height: implicitHeight
                            onCloseRequested: bar.btOpen = false
                        }
                    }
                }
            }
            Reveal {
                live: bar.phoneOpen
                shown: bar.phoneOpen && phoneHost.settled
                PanelHost {
                    id: phoneHost
                    open: bar.phoneOpen
                    sourceComponent: Component {
                        PhoneMenu {
                            height: implicitHeight
                            onCloseRequested: bar.phoneOpen = false
                        }
                    }
                }
            }
        }
    }

    // Bolinha do player, colada à esquerda da ilha. Vira o player completo
    // presa pela direita: cresce para a esquerda e para baixo (espelho da
    // bolinha de status).
    FloatShadow { target: mediaBox; screenWidth: bar.width; visible: !bar.unified || bar.mediaOpen; lift: bar.mediaOpen ? 1 : mediaHover.hovered ? 0.35 : 0 }
    Rectangle {
        id: mediaBox
        x: bar.unified ? bar.clampX(bar.dropX >= 0 ? bar.dropX : pillBg.x + pillBg.width - 30, width)
         : bar.width / 2 - bar.restHalf - bar.ballGap - width
        y: bar.unified ? (bar.mediaOpen ? bar.dropY : bar.topGap + 5) : bar.topGap
        Behavior on y {
            enabled: bar.unified
            SpringAnimation { spring: bar.mediaClosing ? ShellState.springClose : ShellState.springOpen; damping: bar.mediaClosing ? ShellState.dampClose : ShellState.dampOpen; epsilon: 0.25 }
        }
        opacity: bar.unified ? (bar.mediaOpen || bar.mediaClosing ? 1 : 0) : bar.pillOpen && !bar.mediaOpen ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        width: bar.mediaTargetW > 1 ? bar.mediaTargetW : mediaBall.width
        height: bar.mediaTargetH > 1 ? bar.mediaTargetH : mediaBall.height
        radius: Math.min(height / 2, bar.menuRadius)
        readonly property bool bare: bar.unified && !bar.mediaOpen
        color: bare ? Qt.alpha(bar.menuBg, 0) : bar.menuBg
        Behavior on color { ColorAnimation { duration: 140 } }
        border.width: bare ? 0 : bar.mac ? 1 : ShellState.panelBorder
        border.color: bar.mac ? Qt.rgba(1, 1, 1, 0.12) : ShellState.panelEdge
        // Vidro líquido (só no estilo Vidro)
        GlassRim { anchors.fill: parent; radius: parent.radius; z: 10; visible: ShellState.style === "glass" && !mediaBox.bare }

        Behavior on width {
            SpringAnimation {   // mola: abre com balanço, fecha firme
                spring: bar.mediaClosing ? ShellState.springClose : ShellState.springOpen
                damping: bar.mediaClosing ? ShellState.dampClose : ShellState.dampOpen
                epsilon: 0.25
            }
        }
        Behavior on height {
            SpringAnimation {   // mola: abre com balanço, fecha firme
                spring: bar.mediaClosing ? ShellState.springClose : ShellState.springOpen
                damping: bar.mediaClosing ? ShellState.dampClose : ShellState.dampOpen
                epsilon: 0.25
            }
        }


        HoverHandler {
            id: mediaHover
            enabled: !bar.mediaOpen && !bar.unified
            cursorShape: Qt.PointingHandCursor
        }
        transformOrigin: Item.Top
        scale: mediaHover.hovered && !bar.mediaOpen ? (bar.unified ? 1.08 : 1.15) : 1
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

            MediaBall { id: mediaBall; anchors.right: parent.right; color: mediaBox.bare ? "transparent" : bar.menuBg }

            Reveal {
                anchors.right: parent.right
                transformOrigin: Item.TopRight
                live: bar.mediaOpen
                shown: bar.mediaOpen && mediaHost.settled
                PanelHost {
                    id: mediaHost
                    open: bar.mediaOpen
                    sourceComponent: Component {
                        MediaPanel {
                            height: implicitHeight
                            onCloseRequested: bar.mediaOpen = false
                        }
                    }
                }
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
        case "notif":     LaunchpadState.toggleNotif(bar.screen); break        // central de notificações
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
        case "display":   if (a.connected) Display.set(true); break
        case "doctor":    Quickshell.execDetached(["qs", "ipc", "call", "settings", "openPage", "doctor"]); break
        case "rain":      open = true; break
        case "updated":   break
        case "usb":       // plugou: abre no Arquivos (criptografado: senha no menu rápido)
            if (a.removed || a.safe) break
            Usb.open(a.id)
            if (a.encrypted) qsOpen = true
            break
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
        property bool live: false   // aberto: o painel mede mesmo ainda invisível
        implicitWidth: childrenRect.width
        implicitHeight: childrenRect.height
        visible: opacity > 0 || live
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
