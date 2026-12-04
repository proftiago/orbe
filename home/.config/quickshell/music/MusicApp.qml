// Orbe Música: o player em janela. Capa grande com o fundo borrado na cor
// dela, música/artista/álbum, barra de progresso (clique para pular),
// controles (aleatório, anterior, tocar, próxima, repetir), volume, escolha do
// player (YouTube Music, Spotify, navegador…), letra sincronizada rolando e o
// visualizador. Funciona com qualquer player que fale MPRIS (services/Media).
// Gaveta do YouTube Music (music/YtPanel): busca e toca sem navegador.
//   qs ipc call music toggle
//   qs ipc call music youtube "legião urbana"   (abre a gaveta já buscando)
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Widgets
import "../services"
import "../kit"

Scope {
    id: root

    property bool shown: false
    property bool ytOpen: false            // gaveta do YouTube Music
    property var chosen: null              // player escolhido à mão (senão o do Media)
    readonly property var p: chosen && Media.players.includes(chosen) ? chosen : Media.player
    // Player parado e sem música (ex.: uma aba do Chrome que já tocou): conta como nada tocando
    readonly property bool idle: p === null || (!p.trackTitle && !p.isPlaying)
    property var bars: []

    // Comandos (`qs ipc call music …`): o IpcHandler fica no shell.qml, que carrega
    // este app só quando é aberto (common/AppSlot)
    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown }
        function youtube(query: string): void {
            root.shown = true; root.ytOpen = true
            ytPanel.focusSearch()
            if (query) YtMusic.search(query)
        }
    }
    Binding { target: Lyrics; property: "appActive"; value: root.shown }

    // Visualizador: o próprio cava, com 48 barras, só com a janela aberta e tocando
    Process {
        running: root.shown && (root.p?.isPlaying ?? false)
        command: ["cava", "-p", Quickshell.shellPath("music/cava.conf")]
        stdout: SplitParser {
            onRead: line => { root.bars = line.split(";").filter(x => x !== "").map(x => Math.min(1, parseInt(x) / 100)) }
        }
        onRunningChanged: if (!running) root.bars = []
    }
    // Posição andando entre as atualizações do MPRIS
    property real pos: 0
    Timer {
        interval: 250; repeat: true
        running: root.shown && root.p !== null
        onTriggered: { root.p?.positionChanged(); root.pos = root.p?.position ?? 0 }
    }
    readonly property string art: Media.artOf(p)

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Música")
        implicitWidth: 1000
        implicitHeight: 640
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false
        Shortcut { sequence: "Escape"; onActivated: if (root.ytOpen) root.ytOpen = false; else root.shown = false }
        Shortcut { sequence: "Ctrl+F"; onActivated: { root.ytOpen = true; ytPanel.focusSearch() } }
        Shortcut { sequence: "Space"; onActivated: root.p?.togglePlaying() }
        Shortcut { sequence: "Right"; onActivated: root.p?.next() }
        Shortcut { sequence: "Left"; onActivated: root.p?.previous() }

        readonly property bool wide: width >= 860

        // Fundo: a capa bem borrada e escurecida
        Image {
            id: bg
            anchors.fill: parent
            source: root.art
            fillMode: Image.PreserveAspectCrop
            visible: false
            asynchronous: true
        }
        MultiEffect {
            anchors.fill: parent
            source: bg
            visible: root.art !== "" && !root.idle
            blurEnabled: true
            blur: 1.0
            blurMax: 64
            saturation: 0.3
            brightness: -0.55
        }

        // Nada tocando · versão B (2026-11-21): página inicial com cabeçalho e cartões
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 28
            anchors.topMargin: 24
            visible: root.idle
            spacing: 18
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Image { Layout.preferredWidth: 44; Layout.preferredHeight: 44; source: ShellState.icon("orbe-music", "audio-x-generic"); sourceSize: Qt.size(88, 88) }
                Column {
                    Text { text: I18n.t("Música"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 28; font.bold: true }
                    Text { text: I18n.t("Nada tocando agora"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13 }
                }
                Item { Layout.fillWidth: true }
            }
            // Busca grande
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 48; radius: 16
                color: ytArea.containsMouse ? ShellState.s2 : ShellState.s1
                border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
                Row {
                    x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                    Text { text: "󰍉"; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 17 }
                    Text { id: ytText; text: I18n.t("Buscar no YouTube Music"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 14 }
                }
                MouseArea { id: ytArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.ytOpen = true; ytPanel.focusSearch() } }
            }
            // Continuar a fila salva
            Rectangle {
                visible: YtMusic.queue.length > 0
                Layout.fillWidth: true
                implicitHeight: 64; radius: 18
                color: contA.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent
                Row {
                    x: 18; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "󰐊"; color: ShellState.onAccent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 24 }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        Text { text: I18n.t("Continuar de onde parou"); color: ShellState.onAccent; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                        Text { text: (YtMusic.queue[Math.max(0, YtMusic.pos)]?.title ?? "") + " · " + YtMusic.queue.length + " " + I18n.t("músicas"); color: Qt.alpha(ShellState.onAccent, 0.8); font.family: ShellState.uiFont; font.pixelSize: 12 }
                    }
                }
                MouseArea { id: contA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: YtMusic.togglePause() }
            }
            Text { text: I18n.t("Tocar agora"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 17; font.bold: true }
            GridLayout {
                id: mixes
                Layout.fillWidth: true
                columns: win.width > 760 ? 4 : 2
                rowSpacing: 12; columnSpacing: 12
                Repeater {
                    model: [
                        { t: I18n.t("Foco para estudar"), q: "lofi hip hop study", c1: "#7c83ff", c2: "#3730a3", g: "󰝚" },
                        { t: I18n.t("Pop brasileiro"), q: "pop brasileiro 2026", c1: "#ff7a9c", c2: "#c2184b", g: "󰎆" },
                        { t: I18n.t("Sertanejo"), q: "sertanejo mais tocadas", c1: "#ffb547", c2: "#e2541b", g: "󰋋" },
                        { t: I18n.t("MPB para relaxar"), q: "mpb acústico", c1: "#3ddc97", c2: "#0f8a5f", g: "󰎈" },
                        { t: I18n.t("Treino"), q: "workout motivation mix", c1: "#ff6f6f", c2: "#b5179e", g: "󰒘" },
                        { t: I18n.t("Inglês: músicas para aula"), q: "songs for english learners", c1: "#5ab2ff", c2: "#1c64e0", g: "󰗊" },
                        { t: I18n.t("Jazz tranquilo"), q: "smooth jazz", c1: "#c7a27c", c2: "#7a4f2b", g: "󰽴" },
                        { t: I18n.t("Para dormir"), q: "sleep music", c1: "#8b9cc8", c2: "#2b3557", g: "󰖔" }
                    ]
                    Rectangle {
                        id: mixCard
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 150; radius: 22
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: mixCard.modelData?.c1 ?? "#444" }
                            GradientStop { position: 1; color: mixCard.modelData?.c2 ?? "#222" }
                        }
                        scale: mixA.containsMouse ? 1.03 : 1
                        Behavior on scale { NumberAnimation { duration: 140 } }
                        Text { x: 18; y: 16; text: parent.modelData.g; color: Qt.rgba(1, 1, 1, 0.9); font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 30 }
                        Text { x: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 14; width: parent.width - 32; wrapMode: Text.WordWrap; text: parent.modelData.t; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                        MouseArea { id: mixA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: YtMusic.playQuery(parent.modelData.q) }
                    }
                }
            }
            Item { Layout.fillHeight: true }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: I18n.t("ou abrir no navegador")
                color: webA.containsMouse ? ShellState.fg : ShellState.textDim
                font.family: ShellState.uiFont; font.pixelSize: 12; font.underline: webA.containsMouse
                MouseArea { id: webA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Media.openYoutubeMusic() }
            }
        }

        RowLayout {
            visible: !root.idle
            anchors.fill: parent
            anchors.margins: 36
            spacing: 40

            // ============ Esquerda: capa, música, controles ============
            ColumnLayout {
                Layout.fillHeight: true
                Layout.preferredWidth: win.wide ? Math.min(420, win.width * 0.42) : win.width - 72
                Layout.maximumWidth: win.wide ? 420 : 99999
                spacing: 14

                // Players (quando há mais de um)
                Flow {
                    visible: Media.players.length > 1
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: Media.players
                        Rectangle {
                            required property var modelData
                            readonly property bool sel: modelData === root.p
                            width: plText.implicitWidth + 24; height: 28; radius: 8
                            color: sel ? Qt.rgba(1, 1, 1, 0.9) : plArea.containsMouse ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(1, 1, 1, 0.1)
                            Text { id: plText; anchors.centerIn: parent; text: parent.modelData.identity || "Player"; color: parent.sel ? "#000000" : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: parent.sel }
                            MouseArea { id: plArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.chosen = parent.modelData }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                // Capa
                ClippingRectangle {
                    Layout.alignment: Qt.AlignHCenter
                    readonly property real side: Math.min(parent.width, win.height - 330)
                    implicitWidth: side; implicitHeight: side
                    radius: ShellState.rXl
                    color: ShellState.s2
                    Image {
                        anchors.fill: parent
                        source: root.art
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize: Qt.size(800, 800)
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: root.art === ""
                        text: "󰝚"; color: ShellState.textFaint
                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 64
                    }
                }

                // Música e artista
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: root.p?.trackTitle || I18n.t("Sem título")
                        elide: Text.ElideRight
                        color: ShellState.fg
                        font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        text: [root.p?.trackArtist, root.p?.trackAlbum].filter(x => x).join("  ·  ")
                        elide: Text.ElideRight
                        color: Qt.rgba(1, 1, 1, 0.65)
                        font.family: ShellState.uiFont; font.pixelSize: 14
                    }
                }

                // Progresso (clique/arraste para pular)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 14
                        readonly property real frac: root.p && root.p.length > 0 ? Math.max(0, Math.min(1, root.pos / root.p.length)) : 0
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 5; radius: 2.5; color: Qt.rgba(1, 1, 1, 0.18) }
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width * parent.frac; height: 5; radius: 2.5; color: "#ffffff" }
                        MouseArea {
                            anchors.fill: parent
                            enabled: root.p?.canSeek ?? false
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: m => { if (root.p) root.p.position = root.p.length * Math.max(0, Math.min(1, m.x / width)) }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: Media.fmt(root.pos); color: Qt.rgba(1, 1, 1, 0.6); font.family: ShellState.uiFont; font.pixelSize: 12; font.features: { "tnum": 1 } }
                        Item { Layout.fillWidth: true }
                        Text { text: Media.fmt(root.p?.length ?? 0); color: Qt.rgba(1, 1, 1, 0.6); font.family: ShellState.uiFont; font.pixelSize: 12; font.features: { "tnum": 1 } }
                    }
                }

                // Controles
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 18
                    Ctl {
                        glyph: "󰒝"; size: 18
                        visible: root.p?.shuffleSupported ?? false
                        active: root.p?.shuffle ?? false
                        onClicked: root.p.shuffle = !root.p.shuffle
                    }
                    Ctl { glyph: "󰒮"; size: 26; enabled: root.p?.canGoPrevious ?? false; onClicked: root.p.previous() }
                    Rectangle {
                        implicitWidth: 64; implicitHeight: 64; radius: 32
                        color: "#ffffff"
                        Text {
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: root.p?.isPlaying ? 0 : 2
                            text: root.p?.isPlaying ? "󰏤" : "󰐊"
                            color: "#000000"
                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 30
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.p?.togglePlaying() }
                    }
                    Ctl { glyph: "󰒭"; size: 26; enabled: root.p?.canGoNext ?? false; onClicked: root.p.next() }
                    Ctl {
                        glyph: root.p?.loopState === MprisLoopState.Track ? "󰑘" : "󰑖"; size: 18
                        visible: root.p?.loopSupported ?? false
                        active: (root.p?.loopState ?? MprisLoopState.None) !== MprisLoopState.None
                        onClicked: root.p.loopState = root.p.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                                                    : root.p.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
                    }
                }

                // Volume do player
                RowLayout {
                    visible: root.p?.volumeSupported ?? false
                    Layout.fillWidth: true
                    spacing: 10
                    Text { text: "󰕿"; color: Qt.rgba(1, 1, 1, 0.6); font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 14
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, 0.18) }
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width * Math.min(1, root.p?.volume ?? 0); height: 4; radius: 2; color: Qt.rgba(1, 1, 1, 0.85) }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            function set(x) { if (root.p) root.p.volume = Math.max(0, Math.min(1, x / width)) }
                            onPressed: m => set(m.x)
                            onPositionChanged: m => { if (pressed) set(m.x) }
                        }
                    }
                    Text { text: "󰕾"; color: Qt.rgba(1, 1, 1, 0.6); font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                }

                Item { Layout.fillHeight: true }
            }

            // ============ Direita: letra e visualizador ============
            ColumnLayout {
                visible: win.wide
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 16

                // Letra sincronizada: o verso atual em destaque, rolando sozinho
                ListView {
                    id: lyricList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    interactive: false
                    model: Lyrics.lines
                    spacing: 14
                    preferredHighlightBegin: height * 0.35
                    preferredHighlightEnd: height * 0.35 + 40
                    highlightRangeMode: ListView.StrictlyEnforceRange
                    highlightMoveDuration: 500
                    currentIndex: Math.max(0, Lyrics.index)
                    delegate: Text {
                        required property var modelData
                        required property int index
                        width: ListView.view.width
                        wrapMode: Text.WordWrap
                        text: modelData[1] || "♪"
                        color: index === Lyrics.index || verseArea.containsMouse ? ShellState.fg : Qt.rgba(1, 1, 1, index < Lyrics.index ? 0.3 : 0.45)
                        font.family: ShellState.uiFont
                        font.pixelSize: index === Lyrics.index ? 26 : 22
                        font.bold: true
                        Behavior on color { ColorAnimation { duration: Kit.durSlow } }
                        // Clique: a música pula para este verso
                        MouseArea {
                            id: verseArea
                            anchors.fill: parent
                            enabled: root.p?.canSeek ?? false
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Lyrics.seekTo(parent.index)
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !Lyrics.available
                        text: Lyrics.loading ? I18n.t("Procurando a letra…") : I18n.t("Letra não encontrada")
                        color: Qt.rgba(1, 1, 1, 0.45)
                        font.family: ShellState.uiFont; font.pixelSize: 16
                    }
                }

                // Visualizador
                Row {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 70
                    spacing: 3
                    Repeater {
                        model: root.bars.length || 48
                        Rectangle {
                            required property int index
                            anchors.bottom: parent.bottom
                            width: (parent.width - 3 * 47) / 48
                            height: Math.max(3, 70 * (root.bars[index] ?? 0))
                            radius: 2
                            color: Qt.rgba(1, 1, 1, 0.55)
                            Behavior on height { NumberAnimation { duration: 80 } }
                        }
                    }
                }
            }
        }

        // Botão do YouTube Music (canto de cima) e a gaveta
        Rectangle {
            visible: !root.ytOpen
            anchors.top: parent.top; anchors.right: parent.right
            anchors.margins: 16
            z: 20
            width: ytBtnT.implicitWidth + 26; height: 28; radius: 8
            color: ytBtnA.containsMouse ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(1, 1, 1, 0.1)
            Text { id: ytBtnT; anchors.centerIn: parent; text: "󰗃  YouTube Music"; color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
            MouseArea { id: ytBtnA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.ytOpen = true; ytPanel.focusSearch() } }
        }
        YtPanel {
            id: ytPanel
            visible: root.ytOpen
            z: 20
            anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right
            anchors.margins: 16
            width: win.wide ? Math.min(460, win.width * 0.46) : win.width - 32
            onCloseRequested: root.ytOpen = false
        }
    }

    component Ctl: Text {
        id: ctl
        property string glyph
        property int size: 20
        property bool active: false
        signal clicked()
        text: glyph
        color: !enabled ? Qt.rgba(1, 1, 1, 0.25) : active ? ShellState.accent : ShellState.fg
        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: size
        MouseArea { anchors.fill: parent; anchors.margins: -8; enabled: ctl.enabled; cursorShape: Qt.PointingHandCursor; onClicked: ctl.clicked() }

    }
}
