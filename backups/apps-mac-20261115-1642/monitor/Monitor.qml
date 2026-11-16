// Orbe Monitor: o monitor completo do sistema (a versão grande do painel da
// ilha). Gráficos dos últimos 2 minutos de CPU, memória, rede, disco,
// temperatura e consumo; uso de cada núcleo; e a lista de apps, com busca,
// ordem por CPU/memória/nome e "encerrar". Os dados vêm de
// hypr/scripts/orbe-monitor, uma leitura por segundo enquanto está aberto.
//   qs ipc call monitor toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Scope {
    id: root

    property bool shown: false
    property var now: null                 // última leitura
    property var hist: ({ cpu: [], mem: [], rx: [], tx: [], read: [], write: [], temp: [], watts: [] })
    readonly property int keep: 120
    property string tab: "overview"        // overview | apps
    property string sortBy: "cpu"          // cpu | mem | name
    property string query: ""
    property string armed: ""

    // Comandos (`qs ipc call monitor …`): o IpcHandler fica no shell.qml, que carrega
    // este app só quando é aberto (common/AppSlot)
    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown }
        function tab(name: string): void { root.shown = true; root.tab = name }
    }

    Process {
        id: feed
        running: root.shown
        command: [Paths.lib + "/orbe-monitor"]
        stdout: SplitParser {
            onRead: line => {
                let d
                try { d = JSON.parse(line) } catch (e) { return }
                root.now = d
                const h = root.hist
                const push = (k, v) => { const a = h[k].concat([v]); h[k] = a.length > root.keep ? a.slice(a.length - root.keep) : a }
                push("cpu", d.cpu); push("mem", d.mem.used / Math.max(1, d.mem.total) * 100)
                push("rx", d.rx); push("tx", d.tx); push("read", d.read); push("write", d.write)
                push("temp", d.temp); push("watts", d.watts)
                root.hist = Object.assign({}, h)
            }
        }
    }
    onShownChanged: if (!shown) { hist = ({ cpu: [], mem: [], rx: [], tx: [], read: [], write: [], temp: [], watts: [] }); now = null }

    function bytes(b) {
        if (b >= 1073741824) return (b / 1073741824).toLocaleString(I18n.locale, "f", 1) + " GB"
        if (b >= 1048576) return (b / 1048576).toLocaleString(I18n.locale, "f", 1) + " MB"
        if (b >= 1024) return Math.round(b / 1024) + " KB"
        return b + " B"
    }
    function rate(b) { return bytes(b) + "/s" }
    function uptime(s) {
        const d = Math.floor(s / 86400), h = Math.floor(s / 3600) % 24, m = Math.floor(s / 60) % 60
        return (d ? d + " d " : "") + (h ? h + " h " : "") + m + " min"
    }
    readonly property var apps: {
        const l = (now?.apps ?? []).filter(a => !query || a.name.toLowerCase().includes(query.toLowerCase()))
        if (sortBy === "mem") return l.slice().sort((a, b) => b.mem - a.mem)
        if (sortBy === "name") return l.slice().sort((a, b) => a.name.localeCompare(b.name))
        return l
    }
    function kill(a) {
        if (armed !== a.name) { armed = a.name; disarm.restart(); return }
        Quickshell.execDetached(["kill", "-TERM"].concat(a.pids.map(String)))
        armed = ""
    }
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Monitor")
        implicitWidth: 1100
        implicitHeight: 720
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false
        Shortcut { sequence: "Escape"; onActivated: root.shown = false }

        readonly property bool wide: width >= 900

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 16

            // ---- Topo: nome, abas, resumo ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { text: I18n.t("Monitor"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 24; font.bold: true }
                Item { implicitWidth: 8 }
                Tab { text: I18n.t("Visão geral"); selected: root.tab === "overview"; onClicked: root.tab = "overview" }
                Tab { text: I18n.t("Apps"); selected: root.tab === "apps"; onClicked: root.tab = "apps" }
                Item { Layout.fillWidth: true }
                Text {
                    visible: win.wide
                    text: root.now ? root.now.procs + " " + I18n.t("processos") + "  ·  " + I18n.t("ligado há") + " " + root.uptime(root.now.uptime) : ""
                    color: ShellState.textFaint
                    font.family: ShellState.uiFont; font.pixelSize: 12
                }
            }

            // ================= Visão geral =================
            Flickable {
                id: flick
                visible: root.tab === "overview"
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: grid.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                GridLayout {
                    id: grid
                    width: parent.width
                    columns: win.wide ? 2 : 1
                    columnSpacing: 14
                    rowSpacing: 14

                    GraphCard {
                        title: "CPU"
                        value: (root.now?.cpu ?? 0) + "%"
                        series: [root.hist.cpu]
                        fixedMax: 100
                        cores: root.now?.cores ?? []
                    }
                    GraphCard {
                        title: I18n.t("Memória")
                        value: root.now ? root.bytes(root.now.mem.used) + " / " + root.bytes(root.now.mem.total) : ""
                        sub: root.now && root.now.mem.swapUsed > 0 ? "swap " + root.bytes(root.now.mem.swapUsed) : I18n.t("em cache") + " " + (root.now ? root.bytes(root.now.mem.cache) : "")
                        series: [root.hist.mem]
                        fixedMax: 100
                    }
                    GraphCard {
                        title: I18n.t("Rede")
                        value: root.now ? "↓ " + root.rate(root.now.rx) + "   ↑ " + root.rate(root.now.tx) : ""
                        series: [root.hist.rx, root.hist.tx]
                    }
                    GraphCard {
                        title: I18n.t("Disco")
                        value: root.now ? I18n.t("lendo") + " " + root.rate(root.now.read) + "   " + I18n.t("gravando") + " " + root.rate(root.now.write) : ""
                        series: [root.hist.read, root.hist.write]
                    }
                    GraphCard {
                        title: I18n.t("Temperatura")
                        value: (root.now?.temp ?? 0) + "°C"
                        series: [root.hist.temp]
                        fixedMax: 100
                        warn: (root.now?.temp ?? 0) >= 85
                    }
                    GraphCard {
                        title: I18n.t("Energia")
                        value: !root.now ? "" : root.now.watts > 0 ? root.now.watts.toLocaleString(I18n.locale, "f", 1) + " W" : I18n.t("na tomada")
                        sub: root.now && root.now.battery >= 0 ? I18n.t("bateria") + " " + root.now.battery + "%" : ""
                        series: [root.hist.watts]
                    }
                }
            }

            // ================= Apps =================
            ColumnLayout {
                visible: root.tab === "apps"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 38; radius: 19
                        color: ShellState.s1
                        Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
                        TextInput {
                            id: search
                            anchors.fill: parent; anchors.leftMargin: 38; anchors.rightMargin: 14
                            verticalAlignment: TextInput.AlignVCenter
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                            clip: true
                            onTextChanged: root.query = text
                            Text { anchors.verticalCenter: parent.verticalCenter; visible: !search.text; text: I18n.t("Buscar app"); color: ShellState.textFaint; font: search.font }
                        }
                    }
                    Tab { text: "CPU"; selected: root.sortBy === "cpu"; onClicked: root.sortBy = "cpu" }
                    Tab { text: I18n.t("Memória"); selected: root.sortBy === "mem"; onClicked: root.sortBy = "mem" }
                    Tab { text: I18n.t("Nome"); selected: root.sortBy === "name"; onClicked: root.sortBy = "name" }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 2
                    model: root.apps
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: Rectangle {
                        id: arow
                        required property var modelData
                        readonly property bool isArmed: root.armed === modelData.name
                        width: ListView.view.width
                        height: 44; radius: ShellState.rMd
                        color: isArmed ? Qt.alpha(ShellState.red, 0.22) : rowArea.containsMouse ? ShellState.s1 : "transparent"
                        MouseArea { id: rowArea; anchors.fill: parent; hoverEnabled: true }
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 8
                            spacing: 12
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: arow.modelData.name + (arow.modelData.count > 1 ? "  ·  " + arow.modelData.count + " " + I18n.t("processos") : "")
                                color: ShellState.fg
                                font.family: ShellState.uiFont; font.pixelSize: 13
                            }
                            // Barra de CPU
                            Rectangle {
                                visible: win.wide
                                Layout.preferredWidth: 120; implicitHeight: 6; radius: 3
                                color: ShellState.s2
                                Rectangle {
                                    width: parent.width * Math.min(1, arow.modelData.cpu / 100)
                                    height: parent.height; radius: 3
                                    color: arow.modelData.cpu > 50 ? ShellState.orange : ShellState.accent
                                }
                            }
                            Text {
                                Layout.preferredWidth: 60
                                horizontalAlignment: Text.AlignRight
                                text: arow.modelData.cpu.toLocaleString(I18n.locale, "f", 1) + "%"
                                color: arow.modelData.cpu > 50 ? ShellState.orange : ShellState.fgSoft
                                font.family: ShellState.uiFont; font.pixelSize: 12; font.features: { "tnum": 1 }
                            }
                            Text {
                                Layout.preferredWidth: 80
                                horizontalAlignment: Text.AlignRight
                                text: root.bytes(arow.modelData.mem)
                                color: ShellState.textDim
                                font.family: ShellState.uiFont; font.pixelSize: 12; font.features: { "tnum": 1 }
                            }
                            // Encerrar (só os seus; pede um segundo clique)
                            Rectangle {
                                Layout.preferredWidth: arow.isArmed ? killText.implicitWidth + 22 : 30
                                implicitHeight: 30; radius: 15
                                visible: arow.modelData.mine && arow.modelData.pids.length > 0
                                opacity: rowArea.containsMouse || kArea.containsMouse || arow.isArmed ? 1 : 0
                                color: arow.isArmed ? ShellState.red : kArea.containsMouse ? ShellState.s4 : "transparent"
                                Text {
                                    id: killText
                                    anchors.centerIn: parent
                                    text: arow.isArmed ? I18n.t("Encerrar?") : "󰅖"
                                    color: ShellState.fg
                                    font.family: arow.isArmed ? ShellState.uiFont : "JetBrainsMono Nerd Font"
                                    font.pixelSize: arow.isArmed ? 12 : 14
                                }
                                MouseArea { id: kArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.kill(arow.modelData) }
                            }
                            Item { visible: !(arow.modelData.mine && arow.modelData.pids.length > 0); implicitWidth: 30 }
                        }
                    }
                }
            }
        }
    }

    // ---- Cartão com gráfico ----
    component GraphCard: Rectangle {
        id: card
        property string title
        property string value
        property string sub: ""
        property var series: []            // uma ou duas séries (a 2ª tracejada)
        property real fixedMax: 0
        property bool warn: false
        property var cores: []              // CPU: uma barrinha por núcleo
        Layout.fillWidth: true
        // Os cartões dividem a altura da janela (mínimo 170)
        implicitHeight: Math.max(170, (flick.height - 28) / (win.wide ? 3 : 2))
        radius: ShellState.rXl
        color: ShellState.s0

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                Text { text: card.title; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
                Item { Layout.fillWidth: true }
                Row {
                    spacing: 3
                    Repeater {
                        model: card.cores
                        Rectangle {
                            required property int modelData
                            width: 10; height: 28; radius: 3
                            color: ShellState.s2
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width; radius: 3
                                height: parent.height * Math.max(0.04, modelData / 100)
                                color: modelData > 85 ? ShellState.red : ShellState.accent
                                Behavior on height { NumberAnimation { duration: 400 } }
                            }
                        }
                    }
                }
            }
            Text {
                text: card.value
                color: card.warn ? ShellState.red : ShellState.fg
                font.family: ShellState.uiFont; font.pixelSize: 20; font.bold: true
                font.features: { "tnum": 1 }
            }
            Text { visible: card.sub !== ""; text: card.sub; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
            Canvas {
                id: cv
                Layout.fillWidth: true
                Layout.fillHeight: true
                property var data: card.series
                onDataChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    let max = card.fixedMax
                    if (!max) for (const s of card.series) for (const v of s) max = Math.max(max, v)
                    max = Math.max(max, 1) * (card.fixedMax ? 1 : 1.15)
                    const n = root.keep - 1
                    card.series.forEach((s, k) => {
                        if (s.length < 2) return
                        const x = i => width - (s.length - 1 - i) * width / n
                        const y = v => height - 2 - (height - 4) * v / max
                        const col = card.warn ? ShellState.red : ShellState.accent
                        ctx.beginPath()
                        ctx.moveTo(x(0), y(s[0]))
                        for (let i = 1; i < s.length; i++) ctx.lineTo(x(i), y(s[i]))
                        ctx.lineWidth = 2
                        ctx.strokeStyle = k === 0 ? col : "#8e8e93"
                        if (k === 1) ctx.setLineDash([4, 4]); else ctx.setLineDash([])
                        ctx.stroke()
                        if (k === 0) {
                            ctx.lineTo(x(s.length - 1), height); ctx.lineTo(x(0), height); ctx.closePath()
                            const g = ctx.createLinearGradient(0, 0, 0, height)
                            g.addColorStop(0, Qt.rgba(ShellState.accent.r, ShellState.accent.g, ShellState.accent.b, 0.28))
                            g.addColorStop(1, "transparent")
                            ctx.fillStyle = g
                            ctx.fill()
                        }
                    })
                }
            }
        }
    }
    component Tab: Rectangle {
        id: tb
        property string text
        property bool selected: false
        signal clicked()
        implicitWidth: tbText.implicitWidth + 28; implicitHeight: 32; radius: 16
        color: selected ? ShellState.accent : tbArea.containsMouse ? ShellState.s3 : ShellState.s1
        Text { id: tbText; anchors.centerIn: parent; text: tb.text; color: tb.selected ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: tb.selected }
        MouseArea { id: tbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tb.clicked() }
    }
}
