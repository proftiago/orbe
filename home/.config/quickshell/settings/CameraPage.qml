// Página Câmera: brilho, contraste, foco… da webcam, com prévia ao vivo
// (a câmera só liga com "Ver prévia"). Ficam salvos e voltam sozinhos toda
// vez que a câmera liga (hypr/scripts/orbe-webcam; Privacy.qml aplica).
import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Io
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-webcam"
    property var cams: []
    property string selected: ""
    readonly property var cam: cams.find(c => c.name === selected) ?? cams[0] ?? null
    property bool preview: false

    function reload() { if (!lister.running) { Island.quietCamera(); lister.running = true } }
    Component.onCompleted: reload()
    Process {
        id: lister
        command: [page.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { page.cams = JSON.parse(text) } catch (e) {}
                // A câmera USB (das aulas) primeiro, se houver
                if (!page.selected && page.cams.length)
                    page.selected = (page.cams.find(c => !/integrated/i.test(c.name)) ?? page.cams[0]).name
            }
        }
    }
    Process { id: setter; onExited: page.reload() }
    function set(ctrl, v) {
        if (!cam) return
        Island.quietCamera()
        setter.command = [script, "set", cam.name, ctrl, String(Math.round(v))]
        setter.running = true
    }
    function reset() {
        if (!cam) return
        Island.quietCamera()
        setter.command = [script, "reset", cam.name]
        setter.running = true
    }

    readonly property var labels: ({
        brightness: I18n.t("Brilho"), contrast: I18n.t("Contraste"), saturation: I18n.t("Saturação"),
        sharpness: I18n.t("Nitidez"), gain: I18n.t("Ganho (luz baixa)"), backlight_compensation: I18n.t("Contraluz"),
        white_balance_automatic: I18n.t("Balanço de branco automático"), white_balance_temperature: I18n.t("Temperatura da cor"),
        auto_exposure: I18n.t("Exposição"), exposure_time_absolute: I18n.t("Tempo de exposição"),
        focus_automatic_continuous: I18n.t("Foco automático"), focus_absolute: I18n.t("Foco"),
        power_line_frequency: I18n.t("Frequência da rede (evita tremido)")
    })
    function menuLabel(ctrl, item) {
        if (ctrl === "auto_exposure") return item.value === 1 ? I18n.t("Manual") : I18n.t("Automática")
        if (ctrl === "power_line_frequency") return item.value === 0 ? I18n.t("Desligado") : item.label
        return item.label
    }

    // ---- Câmera e prévia ----
    Card {
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: page.cams
                Rectangle {
                    required property var modelData
                    readonly property bool sel: page.cam?.name === modelData.name
                    implicitWidth: camText.implicitWidth + 28; implicitHeight: 34; radius: 17
                    color: sel ? ShellState.accent : camArea.containsMouse ? ShellState.s3 : ShellState.s2
                    Text {
                        id: camText
                        anchors.centerIn: parent
                        text: parent.modelData.name
                        color: parent.sel ? ShellState.onAccent : ShellState.fg
                        font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: parent.sel
                    }
                    MouseArea { id: camArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { page.preview = false; page.selected = parent.modelData.name } }
                }
            }
            Item { Layout.fillWidth: true }
            PillButton {
                label: page.preview ? I18n.t("Parar prévia") : I18n.t("Ver prévia")
                icon: page.preview ? "󰗟" : "󰄀"
                onActivated: page.preview = !page.preview
            }
        }
        Rectangle {
            visible: page.preview
            Layout.fillWidth: true
            implicitHeight: width * 9 / 16
            radius: 18
            color: ShellState.s0
            clip: true
            // Só existe com a prévia ligada (senão a câmera acende à toa)
            Loader {
                anchors.fill: parent
                active: page.preview
                sourceComponent: Item {
                    MediaDevices { id: devices }
                    CaptureSession {
                        camera: Camera {
                            active: true
                            cameraDevice: devices.videoInputs.find(d => page.cam && d.description.includes(page.cam.name)) ?? devices.defaultVideoInput
                        }
                        videoOutput: output
                    }
                    VideoOutput { id: output; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectCrop }
                }
            }
        }
    }

    // ---- Ajustes ----
    Card {
        title: I18n.t("Imagem")
        visible: page.cam !== null
        Repeater {
            model: page.cam?.controls ?? []
            ColumnLayout {
                id: row
                required property var modelData
                readonly property var c: modelData
                Layout.fillWidth: true
                spacing: 8
                // Valor manual com o automático ligado não vale: esconde
                visible: !c.inactive
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: page.labels[row.c.name] ?? row.c.name
                        color: ShellState.fg
                        font.family: ShellState.uiFont; font.pixelSize: 14
                    }
                    Text {
                        visible: row.c.type === "int"
                        text: row.c.value
                        color: ShellState.textDim
                        font.family: ShellState.uiFont; font.pixelSize: 12
                        font.features: { "tnum": 1 }
                    }
                    // Liga/desliga
                    Rectangle {
                        visible: row.c.type === "bool"
                        implicitWidth: 48; implicitHeight: 28; radius: 14
                        color: row.c.value ? ShellState.accent : ShellState.s4
                        Rectangle {
                            width: 22; height: 22; radius: 11; y: 3
                            x: row.c.value ? parent.width - width - 3 : 3
                            color: row.c.value ? ShellState.onAccent : "#ffffff"
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.set(row.c.name, row.c.value ? 0 : 1) }
                    }
                }
                // Escolha (exposição, frequência)
                Flow {
                    visible: row.c.type === "menu"
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: row.c.type === "menu" ? row.c.menu.filter(m => row.c.name !== "auto_exposure" || m.value === 1 || m.value === 3) : []
                        Rectangle {
                            required property var modelData
                            readonly property bool sel: modelData.value === row.c.value
                            width: mText.implicitWidth + 26; height: 32; radius: 16
                            color: sel ? ShellState.accent : mArea.containsMouse ? ShellState.s3 : ShellState.s2
                            Text {
                                id: mText
                                anchors.centerIn: parent
                                text: page.menuLabel(row.c.name, parent.modelData)
                                color: parent.sel ? ShellState.onAccent : ShellState.fg
                                font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                            MouseArea { id: mArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.set(row.c.name, parent.modelData.value) }
                        }
                    }
                }
                // Controle deslizante
                Item {
                    id: slider
                    visible: row.c.type === "int"
                    Layout.fillWidth: true
                    implicitHeight: 20
                    property real frac: (row.c.value - row.c.min) / Math.max(1, row.c.max - row.c.min)
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 10; radius: 5; color: ShellState.s4 }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(height, parent.width * slider.frac); height: 10; radius: 5
                        color: ShellState.accent
                    }
                    // Marca do padrão de fábrica
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: parent.width * (row.c.default - row.c.min) / Math.max(1, row.c.max - row.c.min) - 1
                        width: 2; height: 16; radius: 1
                        color: ShellState.textFaint
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        function valueAt(x) {
                            const f = Math.max(0, Math.min(1, x / width))
                            return Math.round((row.c.min + f * (row.c.max - row.c.min)) / row.c.step) * row.c.step
                        }
                        onPressed: m => slider.frac = (valueAt(m.x) - row.c.min) / Math.max(1, row.c.max - row.c.min)
                        onPositionChanged: m => slider.frac = (valueAt(m.x) - row.c.min) / Math.max(1, row.c.max - row.c.min)
                        onReleased: m => page.set(row.c.name, valueAt(m.x))
                    }
                }
            }
        }
        PillButton {
            label: I18n.t("Voltar ao padrão")
            icon: "󰑓"
            onActivated: page.reset()
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        text: I18n.t("Os ajustes valem para o Meet, o Zoom e qualquer app, e voltam sozinhos toda vez que a câmera liga.")
        color: ShellState.textFaint
        wrapMode: Text.WordWrap
        font.family: ShellState.uiFont; font.pixelSize: 12
    }
}
