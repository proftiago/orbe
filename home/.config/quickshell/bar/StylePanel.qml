// Painel de estilo (clique direito na ilha): wallpaper atual e cores de
// destaque no estilo do Android — cores tiradas do wallpaper e cores básicas.
// A cor escolhida vale para toda a barra (ShellState.accent).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../services"
import "../kit"

Item {
    id: root
    signal closeRequested()
    property bool active: false

    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string scripts: Paths.lib + "/"

    width: 340
    implicitWidth: width
    // Não passa da altura do monitor: o conteúdo rola por dentro
    property real maxHeight: 10000
    implicitHeight: Math.min(col.implicitHeight, maxHeight)

    onActiveChanged: if (active) { ShellState.refreshPalette(); ShellState.refreshLive(); scroller.contentY = 0 }

    // Bolinha do Android: metade de cima na cor principal, embaixo dois tons
    component Swatch: Item {
        id: sw
        property var pal
        property bool selected: false
        signal picked()
        implicitWidth: 52; implicitHeight: 52

        // Anel de seleção
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: sw.pal?.primary ?? "#ffffff"
            opacity: sw.selected ? 1 : 0
            scale: sw.selected ? 1 : 0.85
            Behavior on opacity { NumberAnimation { duration: 180 } }
            Behavior on scale { SpringAnimation { spring: 5; damping: ShellState.reduceMotion ? 1 : 0.3 } }
        }
        ClippingRectangle {
            anchors.centerIn: parent
            width: 42; height: 42
            radius: 21
            color: "transparent"
            scale: swArea.pressed ? 0.9 : swArea.containsMouse ? 1.05 : 1
            Behavior on scale { NumberAnimation { duration: 140 } }
            Rectangle { width: parent.width; height: parent.height / 2; color: sw.pal?.primary ?? "#ffffff" }
            Rectangle { y: parent.height / 2; width: parent.width / 2; height: parent.height / 2; color: sw.pal?.secondary ?? ShellState.textDim }
            Rectangle { x: parent.width / 2; y: parent.height / 2; width: parent.width / 2; height: parent.height / 2; color: sw.pal?.tertiary ?? ShellState.s5 }
        }
        MouseArea {
            id: swArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sw.picked()
        }
    }

    component Label: Text {
        color: ShellState.textDim
        font.family: root.font
        font.pixelSize: 12
    }

    Flickable {
        id: scroller
        anchors.fill: parent
        contentHeight: col.implicitHeight
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds

    ColumnLayout {
        id: col
        width: scroller.width
        spacing: 10

        Text {
            Layout.leftMargin: 4
            text: I18n.t("Estilo e cores")
            color: ShellState.fg
            font.family: root.font; font.pixelSize: 16; font.bold: true
        }

        // Estilos do Orbe: miniatura de cada um (ilha + janela sobre o wallpaper)
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Repeater {
                model: ["black", "glass", "soft"]
                Column {
                    id: styleCard
                    required property string modelData
                    readonly property var spec: ShellState.styles[modelData]
                    readonly property bool current: ShellState.style === modelData
                    Layout.preferredWidth: (col.width - 20) / 3
                    spacing: 6
                    Item {
                        width: parent.width
                        height: width * 0.62
                        // Anel na cor de destaque no estilo atual
                        Rectangle {
                            anchors.fill: parent
                            radius: ShellState.rMd
                            color: "transparent"
                            border.width: 2
                            border.color: ShellState.accent
                            opacity: styleCard.current ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 180 } }
                        }
                        ClippingRectangle {
                            id: mini
                            anchors.fill: parent
                            anchors.margins: styleCard.current ? 4 : 0
                            radius: styleCard.current ? 12 : 16
                            color: ShellState.s2
                            scale: styleArea.pressed ? 0.94 : styleArea.containsMouse ? 1.03 : 1
                            Behavior on scale { NumberAnimation { duration: 140 } }
                            Image {
                                anchors.fill: parent
                                source: "file://" + ShellState.wallpaperPath + "?v=" + ShellState.wallpaperVersion
                                cache: false
                                fillMode: Image.PreserveAspectCrop
                                sourceSize: Qt.size(240, 150)
                                asynchronous: true
                            }
                            // Ilha
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 4
                                width: parent.width * 0.28; height: 7
                                radius: 3.5
                                color: styleCard.spec.panel
                            }
                            // Janela (cantos e espaço de cada estilo)
                            Rectangle {
                                readonly property real gap: styleCard.spec.gapsOut / 3
                                x: gap; y: 15
                                width: parent.width - 2 * gap
                                height: parent.height - 15 - gap
                                radius: styleCard.spec.rounding / 3.5
                                color: styleCard.spec.panel
                                opacity: styleCard.spec.active < 1 ? 0.85 : 1
                                // Menu aberto por cima
                                Rectangle {
                                    anchors.right: parent.right; anchors.top: parent.top
                                    anchors.margins: 5
                                    width: parent.width * 0.4; height: parent.height * 0.55
                                    radius: styleCard.spec.radius / 5
                                    color: Qt.lighter(styleCard.spec.panel, 1.9)
                                    opacity: 0.9
                                }
                            }
                        }
                        MouseArea {
                            id: styleArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ShellState.setStyle(styleCard.modelData)
                        }
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: styleCard.spec.name
                        color: styleCard.current ? ShellState.fg : ShellState.textDim
                    }
                }
            }
        }

        // Prévia do wallpaper com o botão de trocar por cima
        ClippingRectangle {
            Layout.fillWidth: true
            implicitHeight: Math.round(width * 9 / 16)
            radius: ShellState.rXl
            color: ShellState.s2
            Image {
                anchors.fill: parent
                // `?v=` força recarregar quando o wallpaper muda (mesmo caminho)
                source: "file://" + ShellState.wallpaperPath + "?v=" + ShellState.wallpaperVersion
                cache: false
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(680, 383)
                asynchronous: true
            }
            Rectangle {
                anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.margins: 10
                implicitWidth: newRow.implicitWidth + 24
                implicitHeight: 32
                radius: 16
                color: newArea.containsMouse ? ShellState.s3 : ShellState.bg
                opacity: 0.9
                Behavior on color { ColorAnimation { duration: Kit.durFast } }
                Row {
                    id: newRow
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰑐"
                        color: ShellState.fg
                        font.family: root.iconFont; font.pixelSize: 15
                        RotationAnimation on rotation {
                            running: wallJob.running
                            loops: Animation.Infinite
                            from: 0; to: 360; duration: 900
                            onRunningChanged: if (!running) parent.rotation = 0
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: wallJob.running ? I18n.t("Baixando...") : I18n.t("Novo wallpaper")
                        color: ShellState.fg
                        font.family: root.font; font.pixelSize: 12; font.bold: true
                    }
                }
                MouseArea {
                    id: newArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (!wallJob.running) wallJob.running = true
                }
            }
        }
        // O script troca o wallpaper e chama `qs ipc call theme refresh`
        Process { id: wallJob; command: [root.scripts + "wallhaven.sh"] }

        // Com mais de um monitor: em qual aplicar o wallpaper escolhido abaixo
        RowLayout {
            Layout.fillWidth: true
            visible: Quickshell.screens.length > 1
            spacing: 6
            Label { Layout.leftMargin: 4; text: I18n.t("Aplicar em") }
            Item { Layout.fillWidth: true }
            Repeater {
                model: [""].concat(Quickshell.screens.map(s => s.name))
                Rectangle {
                    required property string modelData
                    readonly property bool sel: ShellState.wallTarget === modelData
                    implicitWidth: tgtText.implicitWidth + 22
                    implicitHeight: 26
                    radius: 13
                    color: sel ? ShellState.accent : tgtArea.containsMouse ? ShellState.s4 : ShellState.s2
                    Behavior on color { ColorAnimation { duration: Kit.durFast } }
                    Text {
                        id: tgtText
                        anchors.centerIn: parent
                        text: parent.modelData === "" ? I18n.t("Todos")
                            : parent.modelData.startsWith("eDP") ? I18n.t("Notebook")
                            : (Quickshell.screens.find(s => s.name === parent.modelData)?.model || I18n.t("Monitor"))
                        color: parent.sel ? ShellState.onAccent : ShellState.fg
                        font.family: root.font; font.pixelSize: 12
                    }
                    MouseArea {
                        id: tgtArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.wallTarget = parent.modelData
                    }
                }
            }
        }

        // Recentes: os 5 últimos wallpapers baixados; clique aplica
        Label { Layout.leftMargin: 4; Layout.topMargin: 4; text: I18n.t("Recentes"); visible: ShellState.recentWallpapers.length > 0 }
        RowLayout {
            Layout.fillWidth: true
            visible: ShellState.recentWallpapers.length > 0
            spacing: 8
            Repeater {
                model: ShellState.recentWallpapers
                Item {
                    id: thumb
                    required property string modelData
                    readonly property bool current: modelData === ShellState.currentWallpaper
                    Layout.preferredWidth: (col.width - 4 * 8) / 5
                    Layout.preferredHeight: Layout.preferredWidth
                    // Anel na cor de destaque no wallpaper atual
                    Rectangle {
                        anchors.fill: parent
                        radius: ShellState.rMd
                        color: "transparent"
                        border.width: 2
                        border.color: ShellState.accent
                        opacity: thumb.current ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 180 } }
                    }
                    ClippingRectangle {
                        anchors.fill: parent
                        anchors.margins: thumb.current ? 4 : 0
                        radius: thumb.current ? 12 : 16
                        color: ShellState.s2
                        scale: tArea.pressed ? 0.92 : tArea.containsMouse ? 1.04 : 1
                        Behavior on anchors.margins { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 140 } }
                        Image {
                            anchors.fill: parent
                            source: "file://" + thumb.modelData
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(160, 160)
                            asynchronous: true
                        }
                    }
                    MouseArea {
                        id: tArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.setWallpaper(thumb.modelData)
                    }
                }
            }
        }

        // Galeria: cada subpasta de ~/Pictures/wallpapers é uma coleção
        // (ML4W, Big Linux, Wallhaven…). Miniaturas em cache pelo
        // hypr/scripts/orbe-wall-gallery; clique aplica.
        property var galleryFolders: []      // [{ name, count }]
        property string galleryFolder: ""
        property var galleryItems: []        // [{ path, thumb }]
        readonly property var galleryNames: ({ ml4w: "ML4W", biglinux: "Big Linux", wallhaven: "Wallhaven", orbe: "Orbe" })

        Process {
            id: galleryFoldersJob
            command: [root.scripts + "orbe-wall-gallery", "pastas"]
            running: root.active
            stdout: StdioCollector {
                onStreamFinished: {
                    const l = text.trim().split("\n").filter(x => x).map(x => { const p = x.split("\t"); return { name: p[0], count: parseInt(p[1]) } })
                    col.galleryFolders = l
                    if (l.length && !l.some(f => f.name === col.galleryFolder)) col.galleryFolder = l[0].name
                    else if (l.length) col.loadGallery()
                }
            }
        }
        Process {
            id: galleryListJob
            stdout: StdioCollector {
                onStreamFinished: {
                    col.galleryItems = text.trim().split("\n").filter(x => x).map(x => { const p = x.split("\t"); return { path: p[0], thumb: p[1] } })
                }
            }
        }
        // o comando é montado aqui (e não por binding) para nunca rodar com a pasta antiga
        function loadGallery() {
            if (!galleryFolder) return
            galleryListJob.running = false
            galleryListJob.command = [root.scripts + "orbe-wall-gallery", "lista", galleryFolder]
            galleryListJob.running = true
        }
        onGalleryFolderChanged: { galleryItems = []; loadGallery() }

        Label { Layout.leftMargin: 4; Layout.topMargin: 4; text: I18n.t("Galeria"); visible: col.galleryFolders.length > 0 }
        Flow {
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            visible: col.galleryFolders.length > 0
            spacing: 6
            Repeater {
                model: col.galleryFolders
                Rectangle {
                    required property var modelData
                    readonly property bool sel: col.galleryFolder === modelData.name
                    implicitWidth: fRow.implicitWidth + 22
                    implicitHeight: 26
                    radius: 13
                    color: sel ? ShellState.accent : fArea.containsMouse ? ShellState.s4 : ShellState.s2
                    Behavior on color { ColorAnimation { duration: Kit.durFast } }
                    Row {
                        id: fRow
                        anchors.centerIn: parent
                        spacing: 5
                        Text {
                            text: col.galleryNames[parent.parent.modelData.name] || parent.parent.modelData.name
                            color: parent.parent.sel ? ShellState.onAccent : ShellState.fg
                            font.family: root.font; font.pixelSize: 12; font.bold: parent.parent.sel
                        }
                        Text {
                            text: parent.parent.modelData.count
                            color: parent.parent.sel ? ShellState.onAccent : ShellState.textFaint
                            opacity: 0.8
                            font.family: root.font; font.pixelSize: 12
                        }
                    }
                    MouseArea {
                        id: fArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: col.galleryFolder = parent.modelData.name
                    }
                }
            }
        }
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: col.galleryFolders.length ? 262 : 0
            visible: col.galleryFolders.length > 0
            Text {
                anchors.centerIn: parent
                visible: galleryListJob.running && col.galleryItems.length === 0
                text: I18n.t("Preparando miniaturas…")
                color: ShellState.textDim
                font.family: root.font; font.pixelSize: 12
            }
            GridView {
                id: galleryGrid
                anchors.fill: parent
                clip: true
                model: col.galleryItems
                cellWidth: Math.floor(width / 3)
                cellHeight: Math.round(cellWidth * 10 / 16)
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: 400
                delegate: Item {
                    id: gThumb
                    required property var modelData
                    readonly property bool current: modelData.path === ShellState.currentWallpaper
                    width: galleryGrid.cellWidth
                    height: galleryGrid.cellHeight
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: ShellState.rMd
                        color: "transparent"
                        border.width: 2
                        border.color: ShellState.accent
                        opacity: gThumb.current ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 180 } }
                    }
                    ClippingRectangle {
                        anchors.fill: parent
                        anchors.margins: gThumb.current ? 6 : 3
                        radius: gThumb.current ? 8 : 10
                        color: ShellState.s2
                        scale: gArea.pressed ? 0.94 : gArea.containsMouse ? 1.04 : 1
                        Behavior on anchors.margins { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 140 } }
                        Image {
                            anchors.fill: parent
                            source: "file://" + gThumb.modelData.thumb
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(360, 225)
                            asynchronous: true
                        }
                    }
                    MouseArea {
                        id: gArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.setWallpaper(gThumb.modelData.path)
                    }
                }
            }
        }

        // Wallpapers animados (vídeos de ~/Videos/Wallpapers)
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Label { Layout.leftMargin: 4; text: I18n.t("Animados") }
            Item { Layout.fillWidth: true }
            // Parar: volta a imagem normal
            Rectangle {
                visible: ShellState.liveActive
                implicitWidth: stopRow.implicitWidth + 20
                implicitHeight: 26
                radius: 13
                color: stopArea.containsMouse ? ShellState.s4 : ShellState.s2
                Row {
                    id: stopRow
                    anchors.centerIn: parent
                    spacing: 6
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "󰏤"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Parar animação"); color: ShellState.fg; font.family: root.font; font.pixelSize: 12 }
                }
                MouseArea {
                    id: stopArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.stopLive()
                }
            }
        }
        Text {
            Layout.leftMargin: 4
            visible: ShellState.liveVideos.length === 0
            text: I18n.t("Coloque vídeos em ~/Videos/Wallpapers")
            color: ShellState.textFaint
            font.family: root.font; font.pixelSize: 12
        }
        RowLayout {
            Layout.fillWidth: true
            visible: ShellState.liveVideos.length > 0
            spacing: 8
            Repeater {
                model: ShellState.liveVideos.slice(0, 5)
                Item {
                    id: vthumb
                    required property var modelData
                    readonly property bool current: modelData.file === ShellState.liveFile
                    Layout.preferredWidth: (col.width - 4 * 8) / 5
                    Layout.preferredHeight: Layout.preferredWidth
                    Rectangle {
                        anchors.fill: parent
                        radius: ShellState.rMd
                        color: "transparent"
                        border.width: 2
                        border.color: ShellState.accent
                        opacity: vthumb.current ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 180 } }
                    }
                    ClippingRectangle {
                        anchors.fill: parent
                        anchors.margins: vthumb.current ? 4 : 0
                        radius: vthumb.current ? 12 : 16
                        color: ShellState.s2
                        scale: vArea.pressed ? 0.92 : vArea.containsMouse ? 1.04 : 1
                        Behavior on scale { NumberAnimation { duration: 140 } }
                        Image {
                            anchors.fill: parent
                            source: "file://" + vthumb.modelData.thumb
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(160, 160)
                            asynchronous: true
                            cache: false
                        }
                        // Selo de "vídeo"
                        Rectangle {
                            anchors.left: parent.left; anchors.bottom: parent.bottom
                            anchors.margins: 5
                            width: 18; height: 18; radius: 9
                            color: "#99000000"
                            Text { anchors.centerIn: parent; text: "󰐊"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                        }
                    }
                    MouseArea {
                        id: vArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.setLive(vthumb.modelData.file)
                    }
                }
            }
        }

        // Efeito profundidade da tela de bloqueio
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: [
                    { glyph: "󰋩", text: I18n.t("Profundidade"), on: WallDay.depth, toggle: () => WallDay.setDepth(!WallDay.depth) }
                ]
                Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 19
                    color: modelData.on ? ShellState.accent : dayArea.containsMouse ? ShellState.s4 : ShellState.s2
                    Behavior on color { ColorAnimation { duration: Kit.durBase } }
                    Row {
                        anchors.centerIn: parent
                        spacing: 7
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: parent.parent.modelData.glyph
                            color: parent.parent.modelData.on ? ShellState.onAccent : ShellState.fg
                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: parent.parent.modelData.text
                            color: parent.parent.modelData.on ? ShellState.onAccent : ShellState.fg
                            font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                    }
                    MouseArea {
                        id: dayArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: parent.modelData.toggle()
                    }
                }
            }
        }

        Label { Layout.leftMargin: 4; Layout.topMargin: 4; text: I18n.t("Cores do wallpaper") }
        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            Repeater {
                model: ShellState.wallpaperPalettes
                Item {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    implicitHeight: 52
                    Swatch {
                        anchors.centerIn: parent
                        pal: parent.modelData
                        selected: ShellState.choice.mode === "wallpaper" && ShellState.choice.index === parent.index
                        onPicked: ShellState.choose("wallpaper", parent.index)
                    }
                }
            }
        }

        Label { Layout.leftMargin: 4; Layout.topMargin: 4; text: I18n.t("Cores básicas") }
        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            Repeater {
                model: ShellState.basicPalettes
                Item {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    implicitHeight: 52
                    Swatch {
                        anchors.centerIn: parent
                        pal: parent.modelData
                        selected: ShellState.choice.mode === "basic" && ShellState.choice.index === parent.index
                        onPicked: ShellState.choose("basic", parent.index)
                    }
                }
            }
        }

        // Nome da cor básica escolhida
        Label {
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: 2
            text: ShellState.choice.mode === "wallpaper" ? I18n.t("Cor do wallpaper") : (ShellState.palette.name || "")
        }
    }
    }
}
