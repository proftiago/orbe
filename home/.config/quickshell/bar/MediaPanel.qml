// Player completo (clique na bolinha do player): capa, música, artista,
// barra de progresso (clique para pular) e controles. De fundo, a capa do
// álbum desfocada e escurecida.
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import "../services"
import "../kit"

Rectangle {
    id: root
    signal closeRequested()
    property bool active: false

    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property var p: Media.player

    width: 400
    implicitHeight: col.implicitHeight + 40
    radius: ShellState.panelRadius
    color: ShellState.panel

    // Atualiza a posição na hora de abrir (e o Media segue atualizando)
    onActiveChanged: if (active) { p?.positionChanged(); forceActiveFocus() }
    // A letra só acompanha a música com o player aberto
    Binding { target: Lyrics; property: "panelActive"; value: root.active }

    // Teclado: Espaço toca/pausa, ← → faixa anterior/próxima
    focus: true
    Keys.onSpacePressed: root.p?.togglePlaying()
    Keys.onLeftPressed: root.p?.previous()
    Keys.onRightPressed: root.p?.next()
    Keys.onEscapePressed: root.closeRequested()

    // ---- Fundo: capa do álbum ----
    ClippingRectangle {
        anchors.fill: parent
        anchors.margins: 4      // borda preta ao redor da capa
        radius: root.radius - 4
        color: "transparent"
        opacity: root.p !== null && bgArt.status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 350 } }
        Image {
            id: bgArt
            anchors.fill: parent
            anchors.margins: -24   // sobra para o desfoque não escurecer as bordas
            source: Media.artOf(root.p)
            sourceSize: Qt.size(480, 480)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }
        MultiEffect {
            anchors.fill: bgArt
            source: bgArt
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 0.45
            blurMax: 32
            saturation: 0.15
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#8c000000" }
                GradientStop { position: 1.0; color: "#d9000000" }
            }
        }
    }

    component Glyph: Text {
        font.family: root.iconFont
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    ColumnLayout {
        id: col
        x: 20; y: 20
        width: parent.width - 40
        spacing: 14

        // ---- Nada tocando ----
        ColumnLayout {
            Layout.fillWidth: true
            visible: root.p === null
            spacing: 12
            Glyph {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 4
                text: "󰎆"
                color: ShellState.s5
                font.pixelSize: 34
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: I18n.t("Nada tocando")
                color: ShellState.textDim
                font.family: root.font; font.pixelSize: 13
            }
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: 2
                implicitWidth: ytRow.implicitWidth + 28
                implicitHeight: 36
                radius: 18
                color: ytArea.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent
                Behavior on color { ColorAnimation { duration: Kit.durFast } }
                Row {
                    id: ytRow
                    anchors.centerIn: parent
                    spacing: 8
                    Glyph { text: "󰗃"; color: ShellState.onAccent; font.pixelSize: 18; anchors.verticalCenter: parent.verticalCenter }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.t("Abrir YouTube Music")
                        color: ShellState.onAccent
                        font.family: root.font; font.pixelSize: 12; font.bold: true
                    }
                }
                MouseArea {
                    id: ytArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: { Media.openYoutubeMusic(); root.closeRequested() }
                }
            }
        }

        // ---- Tocando ----
        RowLayout {
            Layout.fillWidth: true
            visible: root.p !== null
            spacing: 14

            ClippingRectangle {
                implicitWidth: 76; implicitHeight: 76
                radius: ShellState.rLg
                color: ShellState.s2
                Glyph {
                    anchors.centerIn: parent
                    visible: art.status !== Image.Ready
                    text: "󰎆"
                    color: ShellState.textFaint
                    font.pixelSize: 28
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source: Media.artOf(root.p)
                    sourceSize: Qt.size(152, 152)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: root.p?.trackTitle || I18n.t("Sem título")
                    color: ShellState.fg
                    font.family: root.font; font.pixelSize: 14; font.bold: true
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.p?.trackArtist ?? ""
                    color: ShellState.textDim
                    font.family: root.font; font.pixelSize: 12
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    text: root.p?.identity ?? ""
                    color: ShellState.textFaint
                    font.family: root.font; font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }
        }

        // Progresso (clique/arraste para pular, se o app deixar)
        ColumnLayout {
            Layout.fillWidth: true
            visible: root.p !== null && (root.p?.length ?? 0) > 0
            spacing: 6

            // Barra ondulada estilo Android: a parte tocada é uma onda que anda
            // enquanto toca e se achata ao pausar; o resto é uma linha reta
            Item {
                id: wave
                Layout.fillWidth: true
                implicitHeight: 24

                readonly property real wavelength: 22
                property real shown: Media.progress
                Behavior on shown { enabled: !seekArea.pressed; NumberAnimation { duration: 900; easing.type: Easing.Linear } }
                property real amp: Media.playing ? 3.2 : 0
                Behavior on amp { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
                property real phase: 0
                NumberAnimation on phase {
                    from: 0; to: 2 * Math.PI
                    duration: 1400
                    loops: Animation.Infinite
                    running: Media.playing && root.active
                }
                onShownChanged: canvas.requestPaint()
                onAmpChanged: canvas.requestPaint()
                onPhaseChanged: canvas.requestPaint()
                onWidthChanged: canvas.requestPaint()
                Connections { target: ShellState; function onAccentChanged() { canvas.requestPaint() } }

                Canvas {
                    id: canvas
                    anchors.fill: parent
                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        const w = width, cy = height / 2
                        const px = Math.max(0, Math.min(w, w * wave.shown))
                        ctx.lineWidth = 3
                        ctx.lineCap = "round"

                        // Parte que falta: reta apagada, com uma folga depois do marcador
                        if (px + 8 < w) {
                            ctx.strokeStyle = "#4dffffff"
                            ctx.beginPath()
                            ctx.moveTo(px + 8, cy)
                            ctx.lineTo(w - 1.5, cy)
                            ctx.stroke()
                        }
                        // Parte tocada: onda
                        if (px > 4) {
                            ctx.strokeStyle = String(ShellState.accent)
                            ctx.beginPath()
                            const k = 2 * Math.PI / wave.wavelength
                            for (let x = 1.5; x <= px - 4; x += 1) {
                                const y = cy + wave.amp * Math.sin(k * x - wave.phase)
                                if (x === 1.5) ctx.moveTo(x, y); else ctx.lineTo(x, y)
                            }
                            ctx.stroke()
                        }
                        // Marcador: tracinho vertical
                        ctx.fillStyle = String(ShellState.accent)
                        const tw = 4, th = seekArea.containsMouse || seekArea.pressed ? 18 : 14
                        ctx.beginPath()
                        ctx.roundedRect(px - tw / 2, cy - th / 2, tw, th, 2, 2)
                        ctx.fill()
                    }
                }
                MouseArea {
                    id: seekArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.p?.canSeek ?? false
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onContainsMouseChanged: canvas.requestPaint()
                    function seekTo(mx) {
                        if (!root.p) return
                        const f = Math.max(0, Math.min(1, mx / width))
                        wave.shown = f
                        root.p.position = f * root.p.length
                    }
                    onPressed: m => seekTo(m.x)
                    onPositionChanged: m => { if (pressed) seekTo(m.x) }
                    onReleased: canvas.requestPaint()
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: Media.fmt(root.p?.position ?? 0)
                    color: ShellState.textDim; font.family: root.font; font.pixelSize: 12
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: Media.fmt(root.p?.length ?? 0)
                    color: ShellState.textDim; font.family: root.font; font.pixelSize: 12
                }
            }
        }

        // Letra sincronizada (quando a LRCLIB tem): verso atual e o próximo
        Item {
            id: lyricsBox
            Layout.fillWidth: true
            visible: root.p !== null && Lyrics.available
            implicitHeight: 62
            clip: true
            property int shownIndex: -2
            readonly property int index: Lyrics.index
            onIndexChanged: lyricAnim.restart()
            SequentialAnimation {
                id: lyricAnim
                ParallelAnimation {
                    NumberAnimation { target: lyricCol; property: "opacity"; to: 0; duration: 120 }
                    NumberAnimation { target: lyricCol; property: "y"; to: -8; duration: 120 }
                }
                ScriptAction { script: { lyricCur.text = Lyrics.current || "♪"; lyricNext.text = Lyrics.next; lyricCol.y = 8 } }
                ParallelAnimation {
                    NumberAnimation { target: lyricCol; property: "opacity"; to: 1; duration: 220 }
                    NumberAnimation { target: lyricCol; property: "y"; to: 0; duration: 260; easing.type: Easing.OutCubic }
                }
            }
            Column {
                id: lyricCol
                width: parent.width
                spacing: 3
                Text {
                    id: lyricCur
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    text: Lyrics.current || "♪"
                    color: ShellState.fg
                    // Clique: volta ao começo deste verso
                    MouseArea { anchors.fill: parent; enabled: root.p?.canSeek ?? false; cursorShape: Qt.PointingHandCursor; onClicked: Lyrics.seekTo(Lyrics.index) }
                    font.family: root.font; font.pixelSize: 15; font.bold: true
                }
                Text {
                    id: lyricNext
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: Lyrics.next
                    color: nextVerseArea.containsMouse ? ShellState.fg : "#8cffffff"
                    // Clique: pula para o próximo verso
                    MouseArea { id: nextVerseArea; anchors.fill: parent; enabled: root.p?.canSeek ?? false; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Lyrics.seekTo(Lyrics.index + 1) }
                    font.family: root.font; font.pixelSize: 12
                }
            }
        }

        // Controles
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            visible: root.p !== null
            spacing: 22

            Glyph {
                Layout.preferredWidth: 40; Layout.preferredHeight: 40
                text: "󰒮"
                opacity: root.p?.canGoPrevious ? 1 : 0.3
                color: prevArea.containsMouse ? ShellState.fg : ShellState.fgSoft
                font.pixelSize: 26
                MouseArea { id: prevArea; anchors.fill: parent; hoverEnabled: true; onClicked: root.p?.previous() }
            }
            Rectangle {
                implicitWidth: 52; implicitHeight: 52
                radius: 26
                color: playArea.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent
                scale: playArea.pressed ? 0.92 : 1
                Behavior on scale { NumberAnimation { duration: 120 } }
                Behavior on color { ColorAnimation { duration: Kit.durFast } }
                Glyph {
                    anchors.centerIn: parent
                    text: Media.playing ? "󰏤" : "󰐊"
                    color: ShellState.onAccent
                    font.pixelSize: 26
                }
                MouseArea { id: playArea; anchors.fill: parent; hoverEnabled: true; onClicked: root.p?.togglePlaying() }
            }
            Glyph {
                Layout.preferredWidth: 40; Layout.preferredHeight: 40
                text: "󰒭"
                opacity: root.p?.canGoNext ? 1 : 0.3
                color: nextArea.containsMouse ? ShellState.fg : ShellState.fgSoft
                font.pixelSize: 26
                MouseArea { id: nextArea; anchors.fill: parent; hoverEnabled: true; onClicked: root.p?.next() }
            }
        }
    }
}
