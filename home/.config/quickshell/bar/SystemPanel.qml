// Monitor do sistema que nasce da ilha (CTRL + SHIFT + Esc): anéis de CPU,
// memória e temperatura (como a bolinha da bateria), o consumo e os apps que
// mais usam o processador. O × encerra o app (pede um segundo clique).
// Dados de hypr/scripts/orbe-sys, a cada 2 segundos enquanto está aberto.
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import "../services"

Column {
    id: root
    signal closeRequested()
    property bool active: false

    width: 380
    spacing: 16

    property var info: null
    property string armed: ""      // app esperando o segundo clique para encerrar
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }

    onActiveChanged: { if (active) { armed = ""; sampler.running = true; batteryReport.running = true } }
    Timer {
        interval: 2000; repeat: true
        running: root.active
        onTriggered: if (!sampler.running) sampler.running = true
    }
    Process {
        id: sampler
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-sys"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.info = JSON.parse(text) } catch (e) {} }
        }
    }

    // Bateria por app desde que saiu da tomada (hypr/scripts/orbe-battery)
    property var battery: null
    Process {
        id: batteryReport
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-battery", "report"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.battery = JSON.parse(text) } catch (e) {} }
        }
    }

    function gb(b) { return (b / 1073741824).toLocaleString(I18n.locale, "f", 1) + " GB" }
    function hours(h) { return h < 1 ? Math.round(h * 60) + " min" : h.toLocaleString(I18n.locale, "f", 1) + " h" }
    function mb(b) { return b >= 1073741824 ? gb(b) : Math.round(b / 1048576) + " MB" }
    function kill(app) {
        if (armed !== app.name) { armed = app.name; disarm.restart(); return }
        Quickshell.execDetached(["kill", "-TERM"].concat(app.pids.map(String)))
        armed = ""
        sampler.running = true
    }

    // ---- Anéis ----
    component Gauge: Column {
        id: g
        property real value: 0           // 0..1
        property string text
        property string label
        property bool warn: value > 0.85
        spacing: 8
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 76; height: 76
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: ShellState.s3; strokeWidth: 6; fillColor: "transparent"
                    PathAngleArc { centerX: 38; centerY: 38; radiusX: 34; radiusY: 34; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    strokeColor: g.warn ? ShellState.red : ShellState.accent
                    strokeWidth: 6; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: 38; centerY: 38; radiusX: 34; radiusY: 34
                        startAngle: -90
                        sweepAngle: 360 * Math.max(0.01, Math.min(1, g.value))
                        Behavior on sweepAngle { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                text: g.text
                color: ShellState.fg
                font.family: Theme.font; font.pixelSize: 17
                font.features: { "tnum": 1 }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: g.label
            color: ShellState.textDim
            font.family: Theme.font; font.pixelSize: 12
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 34
        Gauge {
            value: (root.info?.cpu ?? 0) / 100
            text: (root.info?.cpu ?? 0) + "%"
            label: "CPU"
        }
        Gauge {
            value: root.info ? root.info.memUsed / root.info.memTotal : 0
            text: root.info ? Math.round(root.info.memUsed / root.info.memTotal * 100) + "%" : "0%"
            label: I18n.t("Memória")
        }
        Gauge {
            value: (root.info?.temp ?? 0) / 100
            warn: (root.info?.temp ?? 0) >= 85
            text: (root.info?.temp ?? 0) + "°"
            label: I18n.t("Temperatura")
        }
    }

    // Consumo e memória em números
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.info !== null
        text: root.info ? ("󱐋 " + (root.info.watts > 0 ? root.info.watts.toLocaleString(I18n.locale, "f", 1) + " W · " : "")
                           + (root.info.charging ? I18n.t("carregando") : root.info.plugged ? I18n.t("na tomada") : I18n.t("na bateria"))
                           + "   ·   " + root.gb(root.info.memUsed) + " / " + root.gb(root.info.memTotal)) : ""
        color: ShellState.textDim
        font.family: Theme.font; font.pixelSize: 12
    }

    // ---- Apps que mais usam CPU ----
    Column {
        width: parent.width
        spacing: 4
        Repeater {
            model: root.info?.apps ?? []
            Rectangle {
                id: appRow
                required property var modelData
                readonly property bool isArmed: root.armed === modelData.name
                width: parent.width; height: 40; radius: 20
                color: isArmed ? "#3a1512" : rowArea.containsMouse ? ShellState.s2 : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
                MouseArea { id: rowArea; anchors.fill: parent; hoverEnabled: true }
                Text {
                    x: 16; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 200
                    text: appRow.modelData.name
                    elide: Text.ElideRight
                    color: ShellState.fg
                    font.family: Theme.font; font.pixelSize: 13
                }
                Text {
                    anchors.right: memText.left; anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: appRow.modelData.cpu.toLocaleString(I18n.locale, "f", 1) + "%"
                    color: appRow.modelData.cpu > 50 ? ShellState.orange : ShellState.fgSoft
                    font.family: Theme.font; font.pixelSize: 12
                    font.features: { "tnum": 1 }
                }
                Text {
                    id: memText
                    anchors.right: killBtn.left; anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 62
                    horizontalAlignment: Text.AlignRight
                    text: root.mb(appRow.modelData.mem)
                    color: ShellState.textDim
                    font.family: Theme.font; font.pixelSize: 12
                    font.features: { "tnum": 1 }
                }
                Rectangle {
                    id: killBtn
                    anchors.right: parent.right; anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: appRow.isArmed ? killLabel.implicitWidth + 20 : 28
                    height: 28; radius: 14
                    opacity: rowArea.containsMouse || killArea.containsMouse || appRow.isArmed ? 1 : 0
                    color: appRow.isArmed ? ShellState.red : killArea.containsMouse ? ShellState.s4 : "transparent"
                    Behavior on width { NumberAnimation { duration: 150 } }
                    Text {
                        id: killLabel
                        anchors.centerIn: parent
                        text: appRow.isArmed ? I18n.t("Encerrar?") : "󰅖"
                        color: ShellState.fg
                        font.family: appRow.isArmed ? Theme.font : "JetBrainsMono Nerd Font"
                        font.pixelSize: appRow.isArmed ? 12 : 14
                    }
                    MouseArea {
                        id: killArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.kill(appRow.modelData)
                    }
                }
            }
        }
    }
    // ---- Bateria por app (desde que saiu da tomada) ----
    Column {
        width: parent.width
        spacing: 8
        visible: (root.battery?.items?.length ?? 0) > 0
        Text {
            x: 16
            text: I18n.t("Bateria") + "  ·  " + (root.battery?.onBattery
                  ? I18n.t("desde que saiu da tomada") + " (" + root.hours(root.battery?.hours ?? 0) + ")"
                  : I18n.t("última vez na bateria") + " (" + root.hours(root.battery?.hours ?? 0) + ")")
            color: ShellState.textDim
            font.family: Theme.font; font.pixelSize: 12
        }
        Repeater {
            model: root.battery?.items ?? []
            Item {
                id: batRow
                required property var modelData
                width: parent.width; height: 26
                Text {
                    id: batName
                    x: 16; anchors.verticalCenter: parent.verticalCenter
                    width: 150
                    text: batRow.modelData.system ? I18n.t("Tela e sistema") : batRow.modelData.name
                    elide: Text.ElideRight
                    color: ShellState.fg
                    font.family: Theme.font; font.pixelSize: 13
                }
                Rectangle {
                    anchors.left: batName.right; anchors.leftMargin: 10
                    anchors.right: batPct.left; anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    height: 6; radius: 3
                    color: ShellState.s2
                    Rectangle {
                        width: parent.width * batRow.modelData.pct / 100
                        height: parent.height; radius: 3
                        color: batRow.modelData.system ? ShellState.s5 : ShellState.accent
                    }
                }
                Text {
                    id: batPct
                    anchors.right: parent.right; anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    horizontalAlignment: Text.AlignRight
                    text: batRow.modelData.pct + "%"
                    color: ShellState.fgSoft
                    font.family: Theme.font; font.pixelSize: 12
                    font.features: { "tnum": 1 }
                }
            }
        }
    }
}
