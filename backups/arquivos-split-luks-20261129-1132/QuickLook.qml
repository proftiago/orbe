// Visualização Rápida (Espaço, como no macOS): janela flutuante por cima com
// o arquivo inteiro, sem abrir outro app. Imagens com zoom (roda do mouse,
// duplo clique) e arrastar; vídeo e áudio com player; PDF com todas as
// páginas e texto selecionável; código/texto com cores; pasta com o resumo
// (tamanho, itens, data). Setas trocam de arquivo; Espaço/Esc fecham.
import QtQuick
import QtQuick.Layouts
import QtMultimedia
import QtQuick.Pdf
import "../services"

Item {
    id: ql
    property var fm
    visible: opacity > 0
    opacity: fm.quickLook && fm.focusEntry ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 160 } }
    z: 80
    readonly property var e: fm.quickLook ? fm.focusEntry : null
    readonly property string ext: (e?.name ?? "").split(".").pop().toLowerCase()
    readonly property bool isVideo: !!e && !e.dir && ((e.type || "").startsWith("video/") || /^(mp4|mkv|webm|mov|m4v|avi)$/.test(ext))
    readonly property bool isAudio: !!e && !e.dir && ((e.type || "").startsWith("audio/") || /^(mp3|flac|ogg|opus|m4a|wav|aac)$/.test(ext))
    readonly property bool isPdf: !!e && !e.dir && (e.type === "application/pdf" || ext === "pdf")
    readonly property bool isImage: !!e && (e.image ?? false)
    readonly property bool isCode: peek !== ""

    property string peek: ""
    property var summary: null
    onEChanged: {
        peek = ""; summary = null; zoom = 1; panX = 0; panY = 0
        if (!e) return
        if (e.dir && e.path.startsWith("/")) { const p = e.path; fm.request("folder_summary", { path: p }, r => { if (ql.e?.path === p) ql.summary = r }, () => {}) }
        else if (/^(text\/|application\/(json|xml|javascript|x-shellscript|toml|x-yaml|sql|x-php|x-perl|x-ruby))/.test(e.type) || /^(js|ts|tsx|jsx|py|md|json|html|css|scss|qml|sh|lua|rs|go|c|h|cpp|java|kt|yml|yaml|toml|ini|conf|txt|csv|sql|xml|svg)$/.test(ext))
            fm.request("peek", { path: e.path, limit: 60000 }, t => { if (t !== null) ql.peek = t }, () => {})
    }

    // ---- Realce de código simples (palavras-chave, textos, números, comentários) ----
    function esc(t) { return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
    readonly property var kw: ({
        js: "const let var function return if else for while do switch case break continue new class extends import from export default async await try catch finally throw typeof instanceof null undefined true false this of in",
        ts: "const let var function return if else for while switch case break continue new class extends import from export default async await try catch throw type interface enum implements public private readonly null undefined true false this of in",
        py: "def return if elif else for while in not and or is import from as class with try except finally raise lambda yield None True False pass break continue global self async await",
        qml: "import property readonly signal function return if else for while var const let true false null id component required alias",
        sh: "if then else elif fi for while do done case esac function return in export local echo exit",
        css: "", html: "", json: "true false null", md: ""
    })
    function highlight(t) {
        const lang = ({ jsx: "js", tsx: "ts", mjs: "js", lua: "py", rs: "ts", go: "ts", c: "ts", h: "ts", cpp: "ts", java: "ts", kt: "ts", bash: "sh", zsh: "sh", yml: "json", yaml: "json", toml: "json" })[ext] ?? ext
        const words = (kw[lang] ?? kw.js).split(" ").filter(x => x)
        const kwRe = words.length ? new RegExp("\\b(" + words.join("|") + ")\\b", "g") : null
        const c = Finder.light ? { k: "#AD3DA4", s: "#C41A16", n: "#1C00CF", c: "#5D6C79", t: "#3F6E74" }
                               : { k: "#FC5FA3", s: "#FC6A5D", n: "#D0BF69", c: "#7F8C98", t: "#5DD8FF" }
        const lines = t.split("\n").slice(0, 3000)
        const out = []
        for (let line of lines) {
            let h = esc(line)
            // comentário de linha
            const cm = h.match(/^(.*?)(\/\/.*|#(?!include).*|--.*)$/)
            let tail = ""
            if (cm && !/["'`]/.test(cm[1]) && lang !== "md" && lang !== "html" && lang !== "css") { h = cm[1]; tail = "<font color='" + c.c + "'>" + cm[2] + "</font>" }
            if (lang === "html" || ext === "xml" || ext === "svg" || ext === "qml" && false)
                h = h.replace(/(&lt;\/?)([\w.-]+)/g, "$1<font color='" + c.k + "'>$2</font>")
            h = h.replace(/("[^"]*"|'[^']*'|`[^`]*`)/g, "<font color='" + c.s + "'>$1</font>")
            h = h.replace(/\b(\d+(\.\d+)?)\b(?![^<]*>)/g, "<font color='" + c.n + "'>$1</font>")
            if (kwRe) h = h.replace(kwRe, m => "<font color='" + c.k + "'><b>" + m + "</b></font>")
            if (lang === "md" && /^#{1,6}\s/.test(line)) h = "<font color='" + c.t + "'><b>" + h + "</b></font>"
            out.push(h + tail)
        }
        return out.join("<br>").replace(/ {2}/g, "&nbsp;&nbsp;")
    }

    // Zoom e arraste das imagens
    property real zoom: 1
    property real panX: 0
    property real panY: 0

    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.35 }
    MouseArea { anchors.fill: parent; onClicked: ql.fm.quickLook = false }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, Math.max(520, parent.width * 0.8)); height: parent.height * 0.86
        radius: 22
        color: Finder.light ? Qt.rgba(0.97, 0.97, 0.98, 0.97) : Qt.rgba(0.14, 0.14, 0.15, 0.97)
        border.width: 1; border.color: Finder.sep
        scale: ql.fm.quickLook ? 1 : 0.94
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        clip: true
        MouseArea { anchors.fill: parent }          // clique no cartão não fecha

        // Barra de título: fechar e tela cheia à esquerda, nome, "Abrir com…" à direita
        Item {
            id: head
            width: parent.width; height: 46
            Row {
                x: 16; anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Rectangle {
                    width: 13; height: 13; radius: 6.5; color: Finder.tlRed
                    MouseArea { anchors.fill: parent; anchors.margins: -3; onClicked: ql.fm.quickLook = false }
                }
            }
            Text {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 260); elide: Text.ElideMiddle
                text: ql.fm.label(ql.e)
                color: Finder.fg; font.family: ql.fm.font; font.pixelSize: 13; font.weight: Font.DemiBold
            }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Rectangle {
                    visible: ql.isImage
                    width: 30; height: 26; radius: 7
                    color: rA.containsMouse ? Finder.s3 : "transparent"
                    Text { anchors.centerIn: parent; text: "󰑥"; color: Finder.fg; font.family: ql.fm.iconFont; font.pixelSize: 15 }
                    MouseArea { id: rA; anchors.fill: parent; hoverEnabled: true; onClicked: ql.fm.rotateSel(-90) }
                }
                Rectangle {
                    visible: ql.isImage
                    width: 30; height: 26; radius: 7
                    color: mA.containsMouse ? Finder.s3 : "transparent"
                    Text { anchors.centerIn: parent; text: "󰏫"; color: Finder.fg; font.family: ql.fm.iconFont; font.pixelSize: 15 }
                    MouseArea { id: mA; anchors.fill: parent; hoverEnabled: true; onClicked: ql.fm.markup(ql.e) }
                }
                Rectangle {
                    width: oT.implicitWidth + 22; height: 26; radius: 7
                    color: oArea.containsMouse ? Finder.s3 : Finder.s2
                    Text { id: oT; anchors.centerIn: parent; text: ql.e?.dir ? I18n.t("Abrir") : I18n.t("Abrir com o app"); color: Finder.fg; font.family: ql.fm.font; font.pixelSize: 12 }
                    MouseArea { id: oArea; anchors.fill: parent; hoverEnabled: true; onClicked: { const x = ql.e; ql.fm.quickLook = false; ql.fm.openItem(x) } }
                }
                Rectangle {
                    width: 30; height: 26; radius: 7
                    color: sA.containsMouse ? Finder.s3 : "transparent"
                    Text { anchors.centerIn: parent; text: "󰒖"; color: Finder.fg; font.family: ql.fm.iconFont; font.pixelSize: 15 }
                    MouseArea { id: sA; anchors.fill: parent; hoverEnabled: true; onClicked: ql.fm.sharePhone([ql.e]) }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Finder.sep }
        }

        Item {
            id: stage
            anchors.fill: parent
            anchors.topMargin: head.height
            clip: true

            // ---- Imagem com zoom ----
            Image {
                id: img
                visible: ql.isImage && status === Image.Ready
                width: stage.width; height: stage.height
                x: ql.panX; y: ql.panY
                scale: ql.zoom
                source: ql.isImage ? "file://" + ql.e.path : ""
                sourceSize: Qt.size(stage.width * 2, stage.height * 2)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                Behavior on scale { NumberAnimation { duration: 120 } }
            }
            MouseArea {
                anchors.fill: parent
                enabled: ql.isImage
                property point last
                cursorShape: ql.zoom > 1 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
                onWheel: w => { ql.zoom = Math.max(1, Math.min(8, ql.zoom * (w.angleDelta.y > 0 ? 1.15 : 1 / 1.15))); if (ql.zoom === 1) { ql.panX = 0; ql.panY = 0 } }
                onDoubleClicked: { if (ql.zoom > 1) { ql.zoom = 1; ql.panX = 0; ql.panY = 0 } else ql.zoom = 2.5 }
                onPressed: m => last = Qt.point(m.x, m.y)
                onPositionChanged: m => { if (pressed && ql.zoom > 1) { ql.panX += m.x - last.x; ql.panY += m.y - last.y; last = Qt.point(m.x, m.y) } }
            }

            // ---- Vídeo / áudio ----
            Loader {
                anchors.fill: parent
                active: ql.isVideo || ql.isAudio
                sourceComponent: Item {
                    MediaPlayer {
                        id: player
                        source: "file://" + ql.e.path
                        audioOutput: AudioOutput {}
                        videoOutput: vout
                        Component.onCompleted: play()
                    }
                    VideoOutput { id: vout; anchors.fill: parent; anchors.bottomMargin: 56; visible: ql.isVideo }
                    Column {
                        visible: ql.isAudio
                        anchors.centerIn: parent; anchors.verticalCenterOffset: -30
                        spacing: 12
                        FileIcon { anchors.horizontalCenter: parent.horizontalCenter; size: 200; e: ql.e }
                    }
                    // Controles
                    Rectangle {
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 10
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(parent.width - 40, 620); height: 40; radius: 20
                        color: Finder.light ? Qt.rgba(1, 1, 1, 0.9) : Qt.rgba(0.2, 0.2, 0.21, 0.92)
                        border.width: 1; border.color: Finder.sep
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 16
                            spacing: 10
                            Text {
                                text: player.playbackState === MediaPlayer.PlayingState ? "󰏤" : "󰐊"
                                color: Finder.fg; font.family: ql.fm.iconFont; font.pixelSize: 20
                                MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: player.playbackState === MediaPlayer.PlayingState ? player.pause() : player.play() }
                            }
                            Text {
                                function t(ms) { const s = Math.floor(ms / 1000); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }
                                text: t(player.position) + " / " + t(player.duration)
                                color: Finder.text2; font.family: ql.fm.font; font.pixelSize: 12; font.features: { "tnum": 1 }
                            }
                            Item {
                                Layout.fillWidth: true; height: 20
                                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Finder.s3 }
                                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: player.duration ? parent.width * player.position / player.duration : 0; height: 4; radius: 2; color: Finder.accent }
                                MouseArea {
                                    anchors.fill: parent
                                    function seek(x) { if (player.duration) player.position = Math.max(0, Math.min(1, x / width)) * player.duration }
                                    onPressed: m => seek(m.x)
                                    onPositionChanged: m => { if (pressed) seek(m.x) }
                                }
                            }
                        }
                    }
                }
            }

            // ---- PDF: todas as páginas, texto selecionável ----
            Loader {
                anchors.fill: parent
                active: ql.isPdf
                sourceComponent: PdfMultiPageView {
                    document: PdfDocument { source: "file://" + ql.e.path }
                }
            }

            // ---- Código e texto com cores ----
            Flickable {
                anchors.fill: parent; anchors.margins: 18
                visible: ql.isCode && !ql.isPdf
                contentHeight: codeText.implicitHeight
                contentWidth: width
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                TextEdit {
                    id: codeText
                    width: parent.width
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.RichText
                    wrapMode: TextEdit.WrapAnywhere
                    text: ql.isCode ? "<span style='white-space:pre-wrap'>" + ql.highlight(ql.peek) + "</span>" : ""
                    color: Finder.fg; font.family: "JetBrains Mono"; font.pixelSize: 13
                    selectionColor: Finder.accent; selectedTextColor: Finder.accentText
                }
            }

            // ---- Pasta e outros: ícone grande + resumo ----
            Column {
                anchors.centerIn: parent
                visible: !ql.isImage && !ql.isVideo && !ql.isAudio && !ql.isPdf && !ql.isCode
                spacing: 12
                FileIcon { anchors.horizontalCenter: parent.horizontalCenter; size: Math.min(256, stage.height * 0.45); e: ql.e }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: ql.fm.label(ql.e)
                    color: Finder.fg; font.family: ql.fm.font; font.pixelSize: 18; font.weight: Font.DemiBold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: !ql.e ? "" : ql.e.dir
                        ? (ql.summary ? ql.fm.human(ql.summary.size) + "  ·  " + ql.summary.files + I18n.t(" arquivos") + ", " + ql.summary.dirs + I18n.t(" pastas") : I18n.t("Calculando…"))
                          + "  ·  " + I18n.t("Modificado: ") + ql.fm.when(ql.e.mtime)
                        : ql.fm.kind(ql.e) + "  ·  " + ql.fm.human(ql.e.size) + "  ·  " + ql.fm.when(ql.e.mtime)
                    color: Finder.text2; font.family: ql.fm.font; font.pixelSize: 13; font.features: { "tnum": 1 }
                }
            }
        }
    }
}
