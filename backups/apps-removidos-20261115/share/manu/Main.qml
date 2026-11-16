// Orbe Manu: conversa com o Claude Code numa janela, com um planeta de holograma girando.
// Enter envia · Shift+Enter quebra linha · Esc para a resposta · Ctrl+N nova conversa
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Controls.Basic

Window {
    id: win
    width: 1040
    height: 780
    minimumWidth: 560
    minimumHeight: 480
    visible: true
    title: "Manu"
    color: bg

    // ---- paleta (fixa de propósito: é a identidade da Manu) ----
    readonly property color bg: "#04080c"
    readonly property color panel: "#0a1218"
    readonly property color panel2: "#0e1a22"
    readonly property color line: "#163039"
    readonly property color cyan: "#5ff5ff"
    readonly property color cyanSoft: "#2bc4d9"
    readonly property color gold: "#ffc94d"
    readonly property color fg: "#d8f6fa"
    readonly property color dim: "#6f8f96"
    readonly property color faint: "#3f5960"
    readonly property color red: "#ff6b6b"
    readonly property color green: "#5af0a8"

    FontLoader { id: fTitle; source: "fonts/Orbitron.ttf" }
    FontLoader { id: fHud; source: "fonts/Rajdhani-SemiBold.ttf" }
    FontLoader { source: "fonts/Rajdhani-Medium.ttf" }
    FontLoader { source: "fonts/Rajdhani-Bold.ttf" }
    readonly property string hud: fHud.name || "Inter"
    readonly property string titleFont: fTitle.name || "Inter"
    readonly property string body: "Inter"

    property string mode: !backend.busy ? "idle" : (runningTools > 0 ? "tool" : "thinking")
    property int runningTools: 0
    property int pendingPerms: 0
    property string flash: ""          // expressão passageira: happy · concerned
    Timer { id: flashTimer; onTriggered: win.flash = "" }
    function showFlash(m, ms) { flash = m; flashTimer.interval = ms; flashTimer.restart() }
    readonly property string mood: pendingPerms > 0 ? "asking"
        : flash !== "" ? flash
        : backend.busy ? (talking ? "talking" : runningTools > 0 ? "working" : "thinking")
        : (input.activeFocus && input.text.length > 0) ? "listening" : "neutral"
    property bool talking: false
    Timer { id: talkTimer; interval: 380; onTriggered: win.talking = false }
    property real turnStart: 0
    property int elapsed: 0
    readonly property bool empty: msgs.count === 0

    function hour() { return new Date().getHours() }
    function greeting() { const h = hour(); return h < 12 ? "Bom dia" : h < 18 ? "Boa tarde" : "Boa noite" }
    function lastAssistant() {
        for (let i = msgs.count - 1; i >= 0; i--) if (msgs.get(i).kind === "assistant") return i
        return -1
    }
    function send() {
        const t = input.text.trim()
        if (!t || backend.busy || !backend.ready) return
        msgs.append({ kind: "user", text: t, tool: "", detail: "", status: "", rid: "", pdetail: "", answer: "" })
        input.text = ""
        turnStart = Date.now(); elapsed = 0
        backend.send(t)
        stickToEnd = true
    }
    property bool stickToEnd: true

    ListModel { id: msgs }

    Connections {
        target: backend
        function onAssistantBlock() {
            msgs.append({ kind: "assistant", text: "", tool: "", detail: "", status: "", rid: "", pdetail: "", answer: "" })
        }
        function onTextDelta(t) {
            let i = msgs.count - 1
            if (i < 0 || msgs.get(i).kind !== "assistant") {
                msgs.append({ kind: "assistant", text: "", tool: "", detail: "", status: "", rid: "", pdetail: "", answer: "" })
                i = msgs.count - 1
            }
            msgs.setProperty(i, "text", msgs.get(i).text + t)
            win.talking = true; talkTimer.restart()
        }
        function onToolStarted(id, tool, detail) {
            msgs.append({ kind: "tool", text: "", tool: tool, detail: detail, status: "run", rid: id, pdetail: "", answer: "" })
            win.runningTools++
        }
        function onToolFinished(id, isError) {
            for (let i = msgs.count - 1; i >= 0; i--) {
                const m = msgs.get(i)
                if (m.kind === "tool" && m.rid === id) {
                    if (m.status === "run") win.runningTools = Math.max(0, win.runningTools - 1)
                    msgs.setProperty(i, "status", isError ? "err" : "ok")
                    break
                }
            }
        }
        function onPermissionAsked(rid, tool, summary, detail) {
            msgs.append({ kind: "perm", text: "", tool: tool, detail: summary, status: "", rid: rid, pdetail: detail, answer: "" })
            win.pendingPerms++
            if (!win.active) backend.notify("A Manu precisa da sua autorização", tool + (summary ? ": " + summary : ""))
        }
        function onTurnDone(cost, ms) {
            win.runningTools = 0
            win.pendingPerms = 0
            if (win.flash !== "concerned") win.showFlash("happy", 2600)
            // remove blocos de texto vazios
            for (let i = msgs.count - 1; i >= 0; i--) if (msgs.get(i).kind === "assistant" && msgs.get(i).text.trim() === "") msgs.remove(i)
            if (!win.active) {
                const i = win.lastAssistant()
                const t = i >= 0 ? msgs.get(i).text.replace(/[#*_`>]/g, "").slice(0, 140) : "Pronto."
                backend.notify("Manu", t)
            }
        }
        function onErrorRaised(m) {
            win.showFlash("concerned", 4000)
            msgs.append({ kind: "error", text: m, tool: "", detail: "", status: "", rid: "", pdetail: "", answer: "" })
        }
        function onShowRequested() { win.show(); win.raise(); win.requestActivate() }
        function onBusyChanged() { if (!backend.busy) win.runningTools = 0 }
    }
    Timer { interval: 1000; repeat: true; running: backend.busy; onTriggered: win.elapsed = Math.round((Date.now() - win.turnStart) / 1000) }

    HoverHandler { id: hov }
    Shortcut { sequence: "Escape"; enabled: backend.busy; onActivated: { backend.stop(); win.pendingPerms = 0 } }
    Shortcut { sequence: "Ctrl+N"; onActivated: { msgs.clear(); backend.newConversation() } }

    // ---- fundo: grade fina e vinheta ----
    Canvas {
        anchors.fill: parent
        onPaint: {
            const c = getContext("2d")
            c.clearRect(0, 0, width, height)
            c.strokeStyle = "rgba(95,245,255,0.035)"
            c.lineWidth = 1
            for (let x = 0; x < width; x += 32) { c.beginPath(); c.moveTo(x + 0.5, 0); c.lineTo(x + 0.5, height); c.stroke() }
            for (let y = 0; y < height; y += 32) { c.beginPath(); c.moveTo(0, y + 0.5); c.lineTo(width, y + 0.5); c.stroke() }
            const g = c.createRadialGradient(width / 2, height * 0.35, 10, width / 2, height * 0.35, Math.max(width, height) * 0.75)
            g.addColorStop(0, "rgba(20,70,85,0.28)")
            g.addColorStop(1, "rgba(0,0,0,0)")
            c.fillStyle = g
            c.fillRect(0, 0, width, height)
        }
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- cabeçalho ----
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 64
            color: Qt.rgba(0.02, 0.05, 0.07, 0.85)
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.line }
            Rectangle {   // traço luminoso sob o título
                anchors.bottom: parent.bottom; x: 18; width: 180; height: 1
                gradient: Gradient { orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: win.cyan } GradientStop { position: 1; color: "transparent" } }
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14; anchors.rightMargin: 14
                spacing: 12
                Planet {
                    Layout.preferredWidth: 54; Layout.preferredHeight: 54
                    lite: true
                    mood: win.mood
                    gold: win.mode === "tool"
                    pointer: hov.hovered ? hov.point.position : Qt.point(-1, -1)
                    opacity: win.empty ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 300 } }
                }
                Column {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 1
                    Text { text: "MANU"; color: win.cyan; font.family: win.titleFont; font.pixelSize: 18; font.weight: Font.DemiBold; font.letterSpacing: 6 }
                    Text {
                        text: !backend.ready ? "INICIALIZANDO SISTEMAS…"
                            : win.mode === "idle" ? "ONLINE · PRONTA PARA AJUDAR"
                            : win.mode === "tool" ? "EXECUTANDO" + (win.turnStart ? " · " + win.elapsed + "s" : "")
                            : "PROCESSANDO" + (win.turnStart ? " · " + win.elapsed + "s" : "")
                        color: win.mode === "tool" ? win.gold : win.mode === "idle" ? win.dim : win.cyanSoft
                        font.family: win.hud; font.pixelSize: 12; font.letterSpacing: 2.2
                    }
                }
                Item { Layout.fillWidth: true }
                Chip { visible: backend.model !== ""; label: backend.model.replace("claude-", "").toUpperCase() }
                Chip { visible: backend.cost > 0; label: "US$ " + backend.cost.toFixed(2) }
                HudButton { label: "RETOMAR"; visible: win.empty && backend.canResume && backend.ready; onPicked: backend.resumeLast() }
                HudButton { label: "NOVA CONVERSA"; enabled: !win.empty || backend.busy; onPicked: { msgs.clear(); backend.newConversation() } }
            }
        }

        // ---- conversa ----
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Tela inicial: reator grande e saudação
            Column {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -20
                visible: win.empty
                spacing: 22
                Planet {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(420, win.height * 0.5); height: width
                    mood: win.mood
                    gold: win.mode === "tool"
                    pointer: hov.hovered ? hov.point.position : Qt.point(-1, -1)
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.greeting() + ", Tiago."
                    color: win.fg; font.family: win.titleFont; font.pixelSize: 24; font.letterSpacing: 1.5
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: backend.ready ? "Como posso ajudar hoje?" : "Conectando ao Claude Code…"
                    color: win.dim; font.family: win.hud; font.pixelSize: 17; font.letterSpacing: 1
                }
                Flow {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(640, win.width - 80)
                    spacing: 10
                    Repeater {
                        model: ["Quais são minhas aulas de hoje?", "Quem ainda não pagou a mensalidade?", "Como está minha internet?", "Prepare o material da próxima aula"]
                        Rectangle {
                            required property string modelData
                            width: sugT.implicitWidth + 28; height: 34; radius: 3
                            color: sugA.containsMouse ? Qt.rgba(0.37, 0.96, 1, 0.12) : Qt.rgba(0.37, 0.96, 1, 0.04)
                            border.color: sugA.containsMouse ? win.cyanSoft : win.line
                            Text { id: sugT; anchors.centerIn: parent; text: parent.modelData; color: win.fg; font.family: win.hud; font.pixelSize: 15 }
                            MouseArea { id: sugA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { input.text = parent.modelData; win.send() } }
                        }
                    }
                }
            }

            ListView {
                id: list
                anchors.fill: parent
                anchors.topMargin: 8
                visible: !win.empty
                clip: true
                model: msgs
                spacing: 10
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; contentItem: Rectangle { implicitWidth: 4; radius: 2; color: win.line } }
                onMovementEnded: win.stickToEnd = atYEnd
                onContentHeightChanged: if (win.stickToEnd) Qt.callLater(positionViewAtEnd)
                onCountChanged: if (win.stickToEnd) Qt.callLater(positionViewAtEnd)
                footer: Item { width: 1; height: 16 }
                header: Item { width: 1; height: 8 }

                delegate: Item {
                    id: row
                    required property int index
                    required property string kind
                    required property string text
                    required property string tool
                    required property string detail
                    required property string status
                    required property string rid
                    required property string pdetail
                    required property string answer
                    readonly property real colW: Math.min(820, list.width - 48)
                    width: list.width
                    height: loader.item ? loader.item.height : 0
                    Loader {
                        id: loader
                        x: (row.width - row.colW) / 2
                        width: row.colW
                        sourceComponent: row.kind === "user" ? userC : row.kind === "assistant" ? botC
                                       : row.kind === "tool" ? toolC : row.kind === "perm" ? permC : errC
                    }

                    Component {
                        id: userC
                        Item {
                            width: row.colW; height: ub.height
                            Rectangle {
                                id: ub
                                anchors.right: parent.right
                                width: Math.min(row.colW * 0.78, ut.implicitWidth + 32)
                                height: ut.implicitHeight + 22
                                radius: 4
                                color: Qt.rgba(0.37, 0.96, 1, 0.07)
                                border.color: Qt.rgba(0.37, 0.96, 1, 0.35)
                                Rectangle { anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom; width: 2; color: win.cyan }
                                TextEdit {
                                    id: ut
                                    x: 16; y: 11; width: parent.width - 32
                                    text: row.text; readOnly: true; selectByMouse: true; wrapMode: TextEdit.Wrap
                                    color: win.fg; font.family: win.body; font.pixelSize: 14
                                    selectionColor: win.cyanSoft
                                }
                            }
                        }
                    }
                    Component {
                        id: botC
                        Item {
                            width: row.colW; height: bt.implicitHeight + 6
                            Rectangle { x: 0; y: 4; width: 2; height: parent.height - 6; color: win.line }
                            TextEdit {
                                id: bt
                                x: 14; width: parent.width - 14
                                text: row.text; readOnly: true; selectByMouse: true
                                textFormat: TextEdit.MarkdownText; wrapMode: TextEdit.Wrap
                                color: win.fg; font.family: win.body; font.pixelSize: 14
                                selectionColor: win.cyanSoft
                                onLinkActivated: l => Qt.openUrlExternally(l)
                            }
                        }
                    }
                    Component {
                        id: toolC
                        Item {
                            width: row.colW; height: 26
                            Row {
                                x: 14; anchors.verticalCenter: parent.verticalCenter
                                spacing: 9
                                Text {
                                    width: 12
                                    text: row.status === "run" ? "◐" : row.status === "ok" ? "✓" : "✕"
                                    color: row.status === "run" ? win.gold : row.status === "ok" ? win.cyanSoft : win.red
                                    font.pixelSize: 13; font.family: "JetBrainsMono Nerd Font"
                                    RotationAnimator on rotation { running: row.status === "run"; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                                    onTextChanged: if (row.status !== "run") rotation = 0
                                }
                                Text { text: row.tool.toUpperCase(); color: row.status === "run" ? win.gold : win.dim; font.family: win.hud; font.pixelSize: 13; font.letterSpacing: 1.5; font.weight: Font.DemiBold }
                                Text {
                                    width: row.colW - 160
                                    text: row.detail; elide: Text.ElideRight
                                    color: win.faint; font.family: win.body; font.pixelSize: 13
                                }
                            }
                        }
                    }
                    Component {
                        id: permC
                        Rectangle {
                            width: row.colW
                            height: pc.implicitHeight + 28
                            radius: 4
                            color: Qt.rgba(1, 0.79, 0.3, row.answer ? 0.03 : 0.07)
                            border.color: row.answer ? win.line : Qt.rgba(1, 0.79, 0.3, 0.55)
                            Column {
                                id: pc
                                x: 16; y: 14; width: parent.width - 32
                                spacing: 10
                                Text {
                                    text: row.answer === "" ? "AUTORIZAÇÃO NECESSÁRIA · " + row.tool.toUpperCase()
                                        : row.answer === "deny" ? "NEGADO · " + row.tool.toUpperCase() : "AUTORIZADO · " + row.tool.toUpperCase()
                                    color: row.answer === "deny" ? win.red : row.answer ? win.dim : win.gold
                                    font.family: win.hud; font.pixelSize: 13; font.letterSpacing: 2; font.weight: Font.Bold
                                }
                                Text { width: parent.width; visible: row.detail !== ""; text: row.detail; wrapMode: Text.Wrap; color: win.fg; font.family: win.body; font.pixelSize: 14 }
                                Rectangle {
                                    visible: row.pdetail !== "" && row.answer === ""
                                    width: parent.width; height: Math.min(180, pd.implicitHeight + 16); radius: 3
                                    color: "#060b0f"; border.color: win.line; clip: true
                                    Text { id: pd; x: 10; y: 8; width: parent.width - 20; text: row.pdetail; wrapMode: Text.WrapAnywhere; color: "#b9d8dd"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                                }
                                Row {
                                    visible: row.answer === ""
                                    spacing: 8
                                    HudButton { label: "PERMITIR"; primary: true; onPicked: { backend.answerPermission(row.rid, "allow"); msgs.setProperty(row.index, "answer", "allow"); win.pendingPerms = Math.max(0, win.pendingPerms - 1) } }
                                    HudButton { label: "SEMPRE NESTA CONVERSA"; onPicked: { backend.answerPermission(row.rid, "always"); msgs.setProperty(row.index, "answer", "always"); win.pendingPerms = Math.max(0, win.pendingPerms - 1) } }
                                    HudButton { label: "NEGAR"; danger: true; onPicked: { backend.answerPermission(row.rid, "deny"); msgs.setProperty(row.index, "answer", "deny"); win.pendingPerms = Math.max(0, win.pendingPerms - 1); win.showFlash("concerned", 2500) } }
                                }
                            }
                        }
                    }
                    Component {
                        id: errC
                        Rectangle {
                            width: row.colW; height: et.implicitHeight + 20; radius: 4
                            color: Qt.rgba(1, 0.42, 0.42, 0.07); border.color: Qt.rgba(1, 0.42, 0.42, 0.4)
                            Text { id: et; x: 14; y: 10; width: parent.width - 28; text: row.text; wrapMode: Text.Wrap; color: win.red; font.family: win.body; font.pixelSize: 13 }
                        }
                    }
                }
            }
        }

        // ---- campo de mensagem ----
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(220, Math.max(56, input.contentHeight + 26)) + 30
            Rectangle {
                id: box
                anchors.horizontalCenter: parent.horizontalCenter
                y: 8
                width: Math.min(840, parent.width - 32)
                height: parent.height - 30
                radius: 6
                color: win.panel
                border.color: input.activeFocus ? win.cyanSoft : win.line
                Behavior on border.color { ColorAnimation { duration: 150 } }
                ScrollView {
                    anchors.left: parent.left; anchors.right: sendBtn.left
                    anchors.top: parent.top; anchors.bottom: parent.bottom
                    anchors.margins: 6
                    TextArea {
                        id: input
                        objectName: "input"
                        placeholderText: backend.ready ? "Fale com a Manu…" : "Inicializando…"
                        placeholderTextColor: win.faint
                        color: win.fg
                        font.family: win.body; font.pixelSize: 14
                        wrapMode: TextArea.Wrap
                        background: null
                        selectionColor: win.cyanSoft
                        focus: true
                        Keys.onReturnPressed: e => { if (e.modifiers & Qt.ShiftModifier) e.accepted = false; else win.send() }
                        Keys.onEnterPressed: e => win.send()
                    }
                }
                Rectangle {
                    id: sendBtn
                    anchors.right: parent.right; anchors.rightMargin: 9
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 9
                    width: 38; height: 38; radius: 19
                    color: backend.busy ? Qt.rgba(1, 0.42, 0.42, sbA.containsMouse ? 0.3 : 0.18)
                         : input.text.trim() ? (sbA.containsMouse ? win.cyan : win.cyanSoft) : win.panel2
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Text {
                        anchors.centerIn: parent
                        text: backend.busy ? "■" : "➤"; font.family: "JetBrainsMono Nerd Font"
                        color: backend.busy ? win.red : input.text.trim() ? "#00151a" : win.faint
                        font.pixelSize: backend.busy ? 13 : 16
                    }
                    MouseArea { id: sbA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: backend.busy ? backend.stop() : win.send() }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                text: backend.busy ? "Esc para interromper" : "Enter envia · Shift+Enter nova linha · Ctrl+N nova conversa"
                color: win.faint; font.family: win.hud; font.pixelSize: 12; font.letterSpacing: 0.8
            }
        }
    }

    component Chip: Rectangle {
        property string label
        height: 24; width: ct.implicitWidth + 16; radius: 3
        color: "transparent"; border.color: win.line
        Text { id: ct; anchors.centerIn: parent; text: parent.label; color: win.dim; font.family: win.hud; font.pixelSize: 12; font.letterSpacing: 1.2 }
    }
    component HudButton: Rectangle {
        id: hb
        property string label
        property bool primary: false
        property bool danger: false
        signal picked()
        height: 30; width: hbT.implicitWidth + 24; radius: 3
        opacity: enabled ? 1 : 0.35
        readonly property color tone: danger ? win.red : primary ? win.gold : win.cyanSoft
        color: hbA.containsMouse && enabled ? Qt.rgba(tone.r, tone.g, tone.b, 0.18) : Qt.rgba(tone.r, tone.g, tone.b, primary ? 0.1 : 0.04)
        border.color: Qt.rgba(tone.r, tone.g, tone.b, hbA.containsMouse ? 0.9 : 0.5)
        Text { id: hbT; anchors.centerIn: parent; text: hb.label; color: hb.tone; font.family: win.hud; font.pixelSize: 13; font.weight: Font.Bold; font.letterSpacing: 1.6 }
        MouseArea { id: hbA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (hb.enabled) hb.picked() }
    }
}
