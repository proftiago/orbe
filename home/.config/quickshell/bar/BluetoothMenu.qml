// Menu de Bluetooth (botão Bluetooth do menu rápido): liga/desliga, procura
// aparelhos, pareia e conecta. Enquanto aberto, a busca fica ligada e um
// `bluetoothctl` fica rodando como agente de pareamento (o BlueZ precisa de um
// para aceitar o pareamento; funciona com fones, caixas, mouses e teclados).
// Aparelho salvo: ⋯ (ou clique direito) mostra Esquecer / Conectar.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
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

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool enabled_: adapter?.enabled ?? false
    readonly property bool blocked: adapter?.state === BluetoothAdapterState.Blocked
    readonly property var devices: Bluetooth.devices.values
    // Seus aparelhos: pareados (conectados primeiro). Por perto: não pareados com nome
    readonly property var known: devices.filter(d => d.paired || d.bonded)
                                        .sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))
    readonly property var nearby: devices.filter(d => !d.paired && !d.bonded && d.deviceName !== "")
                                         .sort((a, b) => a.name.localeCompare(b.name))

    property string expanded: ""       // endereço do aparelho com a linha aberta
    property string busy: ""           // endereço pareando/conectando
    property string status: ""

    // Busca ligada só com o menu aberto
    onActiveChanged: {
        expanded = ""; status = ""
        agent.running = active
        if (adapter && enabled_) adapter.discovering = active
    }
    onEnabled_Changed: if (active && adapter && enabled_) adapter.discovering = true
    // Destruído aberto (ex.: fechando o app de Configurações): para a busca
    Component.onDestruction: if (active && adapter) adapter.discovering = false

    // Agente de pareamento (NoInputNoOutput: aceita sem pedir código)
    Process {
        id: agent
        command: ["bluetoothctl"]
        stdinEnabled: true
        onStarted: write("agent NoInputNoOutput\ndefault-agent\n")
    }

    function setPower(on) {
        run(on ? "rfkill unblock bluetooth; sleep 0.4; bluetoothctl power on" : "bluetoothctl power off")
    }
    function run(cmd) { Quickshell.execDetached(["sh", "-c", cmd]) }

    // Pareia, marca como confiável (reconecta sozinho depois) e conecta
    function pairAndConnect(d) {
        busy = d.address; status = ""
        d.pair()
        pairWatch.target = d
    }
    Connections {
        id: pairWatch
        target: null
        function onPairedChanged() {
            if (!target?.paired) return
            target.trusted = true
            target.connect()
            root.busy = ""
            target = null
        }
        function onPairingChanged() {
            // Pareamento terminou sem sucesso
            if (target && !target.pairing && !target.paired) {
                root.status = I18n.t("Não foi possível parear com ") + target.name
                root.busy = ""
                target = null
            }
        }
    }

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
        MouseArea { id: pbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pb.activated() }
    }

    // Uma linha de aparelho
    component DeviceRow: Rectangle {
        id: row
        property var dev
        readonly property bool open: root.expanded === dev.address
        readonly property bool working: root.busy === dev.address || dev.pairing
                                        || dev.state === BluetoothDeviceState.Connecting
                                        || dev.state === BluetoothDeviceState.Disconnecting
        signal activated()
        Layout.fillWidth: true
        implicitHeight: 48 + (open ? actions.implicitHeight + 8 : 0)
        radius: ShellState.rLg
        color: open ? ShellState.s2 : rowArea.containsMouse ? ShellState.s1 : "transparent"
        clip: true
        Behavior on implicitHeight { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }

        MouseArea {
            id: rowArea
            width: parent.width; height: 48
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: e => {
                if (e.button === Qt.RightButton && (row.dev.paired || row.dev.bonded))
                    root.expanded = root.expanded === row.dev.address ? "" : row.dev.address
                else row.activated()
            }
        }
        Image {
            id: devIcon
            x: 12; y: 12
            width: 24; height: 24
            source: Quickshell.iconPath(row.dev.icon || "bluetooth", "bluetooth")
            sourceSize: Qt.size(48, 48)
            opacity: row.dev.connected || !row.dev.paired ? 1 : 0.6
        }
        Column {
            anchors.left: devIcon.right; anchors.leftMargin: 12
            anchors.right: tail.left; anchors.rightMargin: 8
            y: (48 - height) / 2
            Text {
                width: parent.width; elide: Text.ElideRight
                text: row.dev.name
                color: ShellState.fg
                font.family: root.font; font.pixelSize: 13; font.bold: row.dev.connected
            }
            Text {
                width: parent.width; elide: Text.ElideRight
                visible: text !== ""
                text: row.working ? (row.dev.pairing || root.busy === row.dev.address ? I18n.t("Pareando...") : I18n.t("Conectando..."))
                    : row.dev.connected ? I18n.t("Conectado") + (row.dev.batteryAvailable ? "  ·  󰁹 " + Math.round(row.dev.battery * 100) + "%" : "")
                    : row.dev.paired ? I18n.t("Salvo") : ""
                color: row.dev.connected ? ShellState.green : ShellState.textDim
                font.family: root.font; font.pixelSize: 11
            }
        }
        Glyph {
            id: tail
            anchors.right: parent.right; anchors.rightMargin: 14
            y: 0; height: 48
            width: 24
            // Conectado: ✓. Salvo e desconectado: ⋯ abre Esquecer/Conectar
            text: row.dev.connected ? "󰄬" : row.dev.paired || row.dev.bonded ? "󰇘" : ""
            color: row.dev.connected ? ShellState.green : moreArea.containsMouse ? ShellState.fg : ShellState.textDim
            font.pixelSize: 15
            MouseArea {
                id: moreArea
                anchors.fill: parent
                anchors.margins: -6
                enabled: !row.dev.connected && (row.dev.paired || row.dev.bonded)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.expanded = root.expanded === row.dev.address ? "" : row.dev.address
            }
        }
        // Ações do aparelho salvo
        Row {
            id: actions
            anchors.right: parent.right; anchors.rightMargin: 12
            y: 52
            spacing: 8
            visible: row.open
            PillButton {
                label: I18n.t("Esquecer")
                onActivated: { root.expanded = ""; row.dev.forget() }
            }
            PillButton {
                primary: true
                label: row.dev.connected ? I18n.t("Desconectar") : I18n.t("Conectar")
                onActivated: { root.expanded = ""; row.dev.connected ? row.dev.disconnect() : row.dev.connect() }
            }
        }
    }

    ColumnLayout {
        id: col
        x: 16; y: 16
        width: parent.width - 32
        spacing: 6

        // Cabeçalho: título, busca e interruptor
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.bottomMargin: 4
            spacing: 8
            Text {
                Layout.fillWidth: true
                text: "Bluetooth"
                color: ShellState.fg
                font.family: root.font; font.pixelSize: 16; font.bold: true
            }
            Glyph {
                visible: root.enabled_
                width: 30; height: 30
                text: "󰑐"
                color: scanArea.containsMouse || root.adapter?.discovering ? ShellState.fg : ShellState.textDim
                RotationAnimation on rotation {
                    running: root.adapter?.discovering ?? false
                    loops: Animation.Infinite
                    from: 0; to: 360; duration: 1200
                    onRunningChanged: if (!running) parent.rotation = 0
                }
                MouseArea {
                    id: scanArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.adapter) root.adapter.discovering = !root.adapter.discovering
                }
            }
            Rectangle {
                implicitWidth: 44; implicitHeight: 26
                radius: 13
                color: root.enabled_ ? ShellState.accent : ShellState.s4
                Behavior on color { ColorAnimation { duration: 150 } }
                Rectangle {
                    width: 20; height: 20; radius: 10
                    anchors.verticalCenter: parent.verticalCenter
                    x: root.enabled_ ? parent.width - width - 3 : 3
                    color: root.enabled_ ? ShellState.onAccent : ShellState.textDim
                    Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutQuad } }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.setPower(!root.enabled_) }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.topMargin: 4; Layout.bottomMargin: 8
            visible: !root.enabled_
            horizontalAlignment: Text.AlignHCenter
            text: !root.adapter ? I18n.t("Nenhum adaptador Bluetooth") : root.blocked ? I18n.t("Bluetooth bloqueado (modo avião?)") : I18n.t("Bluetooth desligado")
            color: ShellState.textDim
            font.family: root.font; font.pixelSize: 12
        }

        // Seus aparelhos
        Text {
            Layout.leftMargin: 4
            visible: root.enabled_ && root.known.length > 0
            text: I18n.t("Seus aparelhos")
            color: ShellState.textDim
            font.family: root.font; font.pixelSize: 12
        }
        Repeater {
            model: root.enabled_ ? root.known : []
            DeviceRow {
                required property var modelData
                dev: modelData
                // Clique: conecta direto se desconectado; conectado abre as opções
                onActivated: {
                    if (!dev.connected && root.expanded !== dev.address) { dev.connect(); return }
                    root.expanded = root.expanded === dev.address ? "" : dev.address
                }
            }
        }

        // Por perto
        Text {
            Layout.leftMargin: 4
            Layout.topMargin: 6
            visible: root.enabled_
            text: root.nearby.length ? I18n.t("Aparelhos por perto")
                : (root.adapter?.discovering ? I18n.t("Procurando aparelhos por perto...") : I18n.t("Nenhum aparelho por perto"))
            color: ShellState.textDim
            font.family: root.font; font.pixelSize: 12
        }
        ListView {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 5 * 50)
            visible: root.enabled_ && root.nearby.length > 0
            clip: true
            spacing: 2
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            model: root.enabled_ ? root.nearby : []
            delegate: DeviceRow {
                required property var modelData
                width: ListView.view.width
                dev: modelData
                onActivated: root.pairAndConnect(dev)
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            visible: root.status !== ""
            text: root.status
            color: ShellState.red
            font.family: root.font; font.pixelSize: 11
            wrapMode: Text.Wrap
        }
    }
}
