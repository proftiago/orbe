// Menu de Wi-Fi (clique direito na bolinha de status): busca redes, conecta
// com um clique (conhecidas/abertas) ou pedindo a senha na própria linha.
// Na rede conectada: Desconectar / Esquecer. Tudo via nmcli, sem shell.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Rectangle {
    id: root
    signal closeRequested()
    property bool active: false

    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"

    width: 320
    implicitHeight: col.implicitHeight + 32
    radius: ShellState.panelRadius
    color: ShellState.panel

    property bool radioOn: true
    property bool scanning: false
    property var networks: []        // { ssid, signal, secure, inUse, known }
    property string expanded: ""     // rede com a linha aberta
    property string connecting: ""   // rede conectando agora
    property string error: ""

    onActiveChanged: {
        if (active) { expanded = ""; error = ""; refresh(false); rescanLater.restart() }
    }
    Timer { id: rescanLater; interval: 150; onTriggered: root.refresh(true) }

    // Divide uma linha do `nmcli -t` nos ":" não escapados; o que sobrar
    // depois de n-1 campos fica no último (o SSID pode ter ":")
    function splitFields(line, n) {
        const out = []; let cur = ""
        for (let i = 0; i < line.length; i++) {
            const c = line[i]
            if (c === "\\" && i + 1 < line.length) { cur += line[++i]; continue }
            if (c === ":" && out.length < n - 1) { out.push(cur); cur = ""; continue }
            cur += c
        }
        out.push(cur)
        return out
    }

    // ---------- Leitura ----------
    function refresh(rescan) {
        if (lister.running) return
        if (rescan) scanning = true
        lister.command = ["sh", "-c",
            "export LC_ALL=C; nmcli radio wifi; echo @@; " +
            "nmcli -t -f NAME,TYPE con show; echo @@; " +
            "nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID dev wifi list --rescan " + (rescan ? "yes" : "no")]
        lister.running = true
    }
    Process {
        id: lister
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("@@\n")
                root.radioOn = (parts[0] || "").trim() === "enabled"
                const known = {}
                for (const l of (parts[1] || "").split("\n")) {
                    if (!l.endsWith(":802-11-wireless")) continue
                    known[root.splitFields(l.slice(0, -":802-11-wireless".length), 1)[0]] = true
                }
                const bySsid = {}
                for (const l of (parts[2] || "").split("\n")) {
                    if (!l) continue
                    const f = root.splitFields(l, 4)
                    const ssid = f[3]
                    if (!ssid) continue
                    const n = { ssid: ssid, signal: parseInt(f[1]) || 0,
                                secure: f[2] !== "" && f[2] !== "--",
                                inUse: f[0] === "*", known: !!known[ssid] }
                    const prev = bySsid[ssid]
                    if (!prev || n.inUse || (!prev.inUse && n.signal > prev.signal)) bySsid[ssid] = n
                }
                root.networks = Object.values(bySsid).sort((a, b) =>
                    (b.inUse - a.inUse) || (b.known - a.known) || (b.signal - a.signal))
            }
        }
        onExited: root.scanning = false
    }

    // ---------- Ações ----------
    property string pendingSsid: ""
    property bool pendingNew: false
    function connect(net, password) {
        error = ""
        connecting = net.ssid
        pendingSsid = net.ssid
        pendingNew = !net.known
        if (password !== undefined)
            action.command = ["nmcli", "dev", "wifi", "connect", net.ssid, "password", password]
        else if (net.known)
            action.command = ["nmcli", "con", "up", "id", net.ssid]
        else
            action.command = ["nmcli", "dev", "wifi", "connect", net.ssid]
        action.running = true
    }
    function run(args) { error = ""; action.command = args; pendingSsid = ""; action.running = true }

    Process {
        id: action
        stderr: StdioCollector { id: actionErr }
        onExited: code => {
            const ssid = root.pendingSsid
            root.connecting = ""
            if (code === 0) {
                root.expanded = ""
            } else if (ssid !== "") {
                const msg = actionErr.text
                root.error = /secret|password|802-1x|psk/i.test(msg) ? I18n.t("Senha incorreta") : I18n.t("Não foi possível conectar")
                root.expanded = ssid   // abre a senha para tentar de novo
                // Conexão nova que falhou não deve ficar salva quebrada
                if (root.pendingNew) Quickshell.execDetached(["nmcli", "con", "delete", "id", ssid])
            }
            root.refresh(false)
        }
    }

    // ---------- Componentes ----------
    component Glyph: Text {
        font.family: root.iconFont
        font.pixelSize: 18
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    component PillButton: Rectangle {
        id: pb
        property string label
        property bool primary: false
        signal activated()
        implicitWidth: pbText.implicitWidth + 28
        implicitHeight: 32
        radius: 16
        color: primary ? (pbArea.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent)
                       : (pbArea.containsMouse ? ShellState.s5 : ShellState.s4)
        Behavior on color { ColorAnimation { duration: 120 } }
        Text {
            id: pbText
            anchors.centerIn: parent
            text: pb.label
            color: pb.primary ? ShellState.onAccent : ShellState.fg
            font.family: root.font; font.pixelSize: 12; font.bold: true
        }
        MouseArea { id: pbArea; anchors.fill: parent; hoverEnabled: true; onClicked: pb.activated() }
    }

    // ---------- Layout ----------
    ColumnLayout {
        id: col
        x: 16; y: 16
        width: parent.width - 32
        spacing: 10

        // Cabeçalho: título, buscar de novo e liga/desliga do rádio
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: "Wi-Fi"
                color: ShellState.fg
                font.family: root.font; font.pixelSize: 16; font.bold: true
            }
            Glyph {
                visible: root.radioOn
                width: 30; height: 30
                text: "󰑐"
                color: refArea.containsMouse ? ShellState.fg : ShellState.textDim
                RotationAnimation on rotation {
                    running: root.scanning
                    loops: Animation.Infinite
                    from: 0; to: 360; duration: 900
                    onRunningChanged: if (!running) parent.rotation = 0
                }
                MouseArea { id: refArea; anchors.fill: parent; hoverEnabled: true; onClicked: root.refresh(true) }
            }
            // Interruptor estilo Android
            Rectangle {
                implicitWidth: 44; implicitHeight: 26
                radius: 13
                color: root.radioOn ? ShellState.accent : ShellState.s4
                Behavior on color { ColorAnimation { duration: 150 } }
                Rectangle {
                    width: 20; height: 20; radius: 10
                    anchors.verticalCenter: parent.verticalCenter
                    x: root.radioOn ? parent.width - width - 3 : 3
                    color: root.radioOn ? ShellState.onAccent : ShellState.textDim
                    Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutQuad } }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        root.radioOn = !root.radioOn
                        root.run(["nmcli", "radio", "wifi", root.radioOn ? "on" : "off"])
                        if (root.radioOn) rescanLater.restart(); else root.networks = []
                    }
                }
            }
        }

        // Estados vazios
        Text {
            Layout.fillWidth: true
            Layout.topMargin: 4; Layout.bottomMargin: 4
            visible: !root.radioOn || root.networks.length === 0
            horizontalAlignment: Text.AlignHCenter
            text: !root.radioOn ? I18n.t("Wi-Fi desligado") : root.scanning ? I18n.t("Procurando redes...") : I18n.t("Nenhuma rede encontrada")
            color: ShellState.textDim
            font.family: root.font; font.pixelSize: 12
        }

        // Lista de redes (rola se passar de ~6)
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 320)
            visible: root.radioOn && root.networks.length > 0
            clip: true
            spacing: 4
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            model: root.networks

            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property var net: modelData
                readonly property bool open: root.expanded === net.ssid
                readonly property bool needsPassword: open && !net.inUse && (!net.known || root.error !== "") && net.secure

                width: list.width
                height: 48 + (open ? extra.implicitHeight + 10 : 0)
                radius: ShellState.rLg
                color: open ? ShellState.s2 : rowArea.containsMouse ? ShellState.s1 : "transparent"
                clip: true
                Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 120 } }

                MouseArea {
                    id: rowArea
                    width: parent.width; height: 48
                    hoverEnabled: true
                    onClicked: {
                        root.error = ""
                        const n = row.net
                        if (n.inUse || (n.secure && !n.known)) {
                            root.expanded = row.open ? "" : n.ssid
                        } else {
                            root.expanded = ""
                            root.connect(n)
                        }
                    }
                }

                Glyph {
                    id: bars
                    x: 12; y: 0; height: 48; width: 22
                    text: row.net.signal > 75 ? "󰤨" : row.net.signal > 50 ? "󰤥"
                        : row.net.signal > 25 ? "󰤢" : "󰤟"
                    color: ShellState.fg
                }
                Column {
                    anchors.left: bars.right; anchors.leftMargin: 12
                    anchors.right: tail.left; anchors.rightMargin: 8
                    y: (48 - height) / 2
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: row.net.ssid
                        color: ShellState.fg
                        font.family: root.font; font.pixelSize: 13; font.bold: row.net.inUse
                    }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        visible: text !== ""
                        text: root.connecting === row.net.ssid ? I18n.t("Conectando...")
                            : row.net.inUse ? I18n.t("Conectado")
                            : row.net.known ? I18n.t("Salva") : ""
                        color: row.net.inUse ? ShellState.green : ShellState.textDim
                        font.family: root.font; font.pixelSize: 11
                    }
                }
                Glyph {
                    id: tail
                    anchors.right: parent.right; anchors.rightMargin: 14
                    y: 0; height: 48
                    text: row.net.inUse ? "󰄬" : row.net.secure ? "󰌾" : ""
                    color: row.net.inUse ? ShellState.green : ShellState.textFaint
                    font.pixelSize: 15
                }

                // Parte que abre: senha ou ações da rede conectada
                Column {
                    id: extra
                    x: 12; y: 50
                    width: parent.width - 24
                    spacing: 8
                    visible: row.open
                    onVisibleChanged: if (visible && row.needsPassword) pw.forceActiveFocus()

                    Text {
                        visible: root.error !== "" && row.open
                        text: root.error
                        color: ShellState.red
                        font.family: root.font; font.pixelSize: 11
                    }

                    // Campo de senha
                    Rectangle {
                        visible: row.needsPassword
                        width: parent.width; height: 38
                        radius: ShellState.rSm
                        color: ShellState.bg
                        border.width: pw.activeFocus ? 1 : 0
                        border.color: ShellState.s5

                        TextInput {
                            id: pw
                            anchors.left: parent.left; anchors.leftMargin: 12
                            anchors.right: eye.left; anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            echoMode: showPw.checked ? TextInput.Normal : TextInput.Password
                            color: ShellState.fg
                            selectionColor: ShellState.s5
                            font.family: root.font; font.pixelSize: 13
                            clip: true
                            onAccepted: if (text.length > 0) root.connect(row.net, text)
                            Keys.onEscapePressed: { root.expanded = ""; root.error = "" }
                            Text {
                                visible: pw.text === ""
                                text: I18n.t("Senha")
                                color: ShellState.textFaint
                                font: pw.font
                            }
                        }
                        Glyph {
                            id: eye
                            QtObject { id: showPw; property bool checked: false }
                            anchors.right: parent.right; anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 26; height: 26
                            text: showPw.checked ? "󰈉" : "󰈈"
                            color: ShellState.textDim
                            font.pixelSize: 16
                            MouseArea { anchors.fill: parent; onClicked: showPw.checked = !showPw.checked }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        spacing: 8
                        // Rede conectada
                        PillButton {
                            visible: row.net.inUse
                            label: I18n.t("Esquecer")
                            onActivated: { root.expanded = ""; root.run(["nmcli", "con", "delete", "id", row.net.ssid]) }
                        }
                        PillButton {
                            visible: row.net.inUse
                            primary: true
                            label: I18n.t("Desconectar")
                            onActivated: { root.expanded = ""; root.run(["nmcli", "con", "down", "id", row.net.ssid]) }
                        }
                        // Pedindo senha
                        PillButton {
                            visible: row.needsPassword
                            label: I18n.t("Cancelar")
                            onActivated: { root.expanded = ""; root.error = "" }
                        }
                        PillButton {
                            visible: row.needsPassword
                            primary: true
                            label: root.connecting === row.net.ssid ? I18n.t("Conectando...") : I18n.t("Conectar")
                            onActivated: if (pw.text.length > 0) root.connect(row.net, pw.text)
                        }
                    }
                }
            }
        }
    }
}
