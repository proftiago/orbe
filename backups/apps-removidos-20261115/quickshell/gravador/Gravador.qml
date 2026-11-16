// Orbe Gravador: grava a aula (tela inteira ou uma área) com o microfone e o
// som do computador juntos e, se quiser, a câmera numa bolinha no canto (que
// entra na gravação). Salva em ~/Videos/Aulas/<aluno>/ — o aluno vem da aula
// da agenda que está acontecendo. Lista as gravações com miniatura; cortar o
// começo/fim, abrir, enviar ao celular e apagar. A ilha mostra o tempo
// gravando; clicar na ilha para (como na gravação de tela comum).
//   qs ipc call gravador toggle
import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import "../services"

Scope {
    id: root

    property bool shown: false
    property bool mic: true
    property bool system: true
    property bool camera: false
    property bool area: false
    property string student: Info.current && /^\s*aulas?\s/i.test(Info.current.title) ? Info.current.title.replace(/^\s*aulas?\s*(de\s+|com\s+)?/i, "").replace(/\(.*?\)/g, "").trim() : ""
    property var recs: []
    property var meta: ({})                // caminho → { thumb, duration }
    property var trimming: null
    property string toast: ""
    readonly property string script: Paths.lib + "/orbe-rec"

    // Escolhas lembradas para a próxima gravação
    FileView { id: optFile; path: Quickshell.statePath("gravador.json"); blockLoading: true; printErrors: false }
    Component.onCompleted: { try { const o = JSON.parse(optFile.text() || "{}"); for (const k of ["mic", "system", "camera", "area"]) if (o[k] !== undefined) root[k] = o[k] } catch (e) {} }
    function saveOpts() { optFile.setText(JSON.stringify({ mic: mic, system: system, camera: camera, area: area })) }
    onMicChanged: saveOpts()
    onSystemChanged: saveOpts()
    onCameraChanged: saveOpts()
    onAreaChanged: saveOpts()

    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown; if (root.shown) root.load() }
    }
    function say(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 2600; onTriggered: root.toast = "" }

    function record() {
        if (Recorder.recording) { Recorder.stop(); return }
        shown = false                        // a janela não entra na gravação
        Recorder.startLesson({ mic: mic, system: system, area: area, student: student })
    }
    Connections {
        target: Recorder
        function onRecordingChanged() { if (!Recorder.recording) { reloadLater.restart() } }
    }
    Timer { id: reloadLater; interval: 1500; onTriggered: root.load() }

    Process {
        id: lister
        command: [root.script, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.recs = JSON.parse(text) } catch (e) {} ; root.thumbNext() } }
    }
    function load() { if (!lister.running) lister.running = true }
    // Miniaturas uma de cada vez
    Process {
        id: thumber
        property string path: ""
        stdout: StdioCollector { onStreamFinished: { try { const m = Object.assign({}, root.meta); m[thumber.path] = JSON.parse(text); root.meta = m } catch (e) {} ; root.thumbNext() } }
    }
    function thumbNext() {
        if (thumber.running) return
        const r = recs.find(x => !meta[x.path])
        if (!r) return
        thumber.path = r.path
        thumber.command = [script, "thumb", r.path]
        thumber.running = true
    }
    Process {
        id: runner
        property var then: null
        stdout: StdioCollector { onStreamFinished: { const t = runner.then; runner.then = null; if (t) t(text.trim()) } }
    }
    function fmt(s) { s = Math.round(s || 0); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }
    function parseT(t) { const p = t.trim().split(":").map(Number); return p.length === 2 ? p[0] * 60 + p[1] : p[0] }

    // ---------- Câmera no canto (entra na gravação) ----------
    PanelWindow {
        visible: root.camera && (Recorder.recording || root.shown)
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { bottom: true; right: true }
        margins.bottom: 28; margins.right: 28
        implicitWidth: 220; implicitHeight: 220
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "orbe-camera-bubble"
        color: "transparent"
        mask: Region {}                      // cliques passam para os apps
        ClippingRectangle {
            anchors.fill: parent
            radius: width / 2
            color: ShellState.s2
            border.width: 3; border.color: "#ffffff"
            Loader {
                anchors.fill: parent
                active: parent.parent.visible
                sourceComponent: Item {
                    MediaDevices { id: devs }
                    CaptureSession {
                        camera: Camera { active: true; cameraDevice: devs.videoInputs.find(d => !/integrated/i.test(d.description)) ?? devs.defaultVideoInput }
                        videoOutput: vout
                    }
                    VideoOutput { id: vout; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectCrop }
                }
            }
        }
    }

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Gravador")
        implicitWidth: 980
        implicitHeight: 680
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false
        Shortcut { sequence: "Escape"; onActivated: root.trimming ? root.trimming = null : root.shown = false }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 16

            Text { text: I18n.t("Gravador"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 24; font.bold: true }

            // ---- Gravar ----
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: recCol.implicitHeight + 36
                radius: ShellState.rXl; color: ShellState.s0
                ColumnLayout {
                    id: recCol
                    x: 18; y: 18; width: parent.width - 36
                    spacing: 14
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 16
                        // Botão grande
                        Rectangle {
                            implicitWidth: 72; implicitHeight: 72; radius: 36
                            color: "transparent"
                            border.width: 4; border.color: "#ffffff"
                            Rectangle {
                                anchors.centerIn: parent
                                width: Recorder.recording ? 26 : 54; height: width
                                radius: Recorder.recording ? 6 : 27
                                color: ShellState.red
                                Behavior on width { NumberAnimation { duration: 160 } }
                                Behavior on radius { NumberAnimation { duration: 160 } }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.record() }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: Recorder.recording ? I18n.t("Gravando") + "  " + Island.fmt(Recorder.elapsed) : I18n.t("Gravar aula")
                                color: Recorder.recording ? ShellState.red : ShellState.fg
                                font.family: ShellState.uiFont; font.pixelSize: 20; font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: Recorder.recording ? I18n.t("Clique na ilha ou aqui para parar")
                                    : (root.student && !ScreenShare.active ? I18n.t("Vai para a pasta de") + " " + root.student : I18n.t("Vai para Vídeos/Aulas")) + "  ·  " + I18n.t("a janela some durante a gravação")
                                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                        }
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 8
                        enabled: !Recorder.recording
                        opacity: enabled ? 1 : 0.4
                        Opt { text: "󰍹  " + I18n.t("Tela inteira"); on: !root.area; onClicked: root.area = false }
                        Opt { text: "󰩬  " + I18n.t("Escolher área"); on: root.area; onClicked: root.area = true }
                        Item { width: 10; height: 1 }
                        Opt { text: "󰍬  " + I18n.t("Microfone"); on: root.mic; onClicked: root.mic = !root.mic }
                        Opt { text: "󰕾  " + I18n.t("Som do computador"); on: root.system; onClicked: root.system = !root.system }
                        Opt { text: "󰄀  " + I18n.t("Câmera no canto"); on: root.camera; onClicked: root.camera = !root.camera }
                    }
                }
            }

            // ---- Gravações ----
            Text { text: I18n.t("Gravações"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true }
            GridView {
                id: grid
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                cellWidth: width / Math.max(1, Math.round(width / 300))
                cellHeight: cellWidth * 9 / 16 + 70
                model: root.recs
                boundsBehavior: Flickable.StopAtBounds
                delegate: Item {
                    required property var modelData
                    readonly property var m: root.meta[modelData.path] ?? null
                    width: grid.cellWidth; height: grid.cellHeight
                    ClippingRectangle {
                        id: shot
                        x: 6; y: 6; width: parent.width - 12; height: width * 9 / 16
                        radius: ShellState.rMd; color: ShellState.s1
                        Image { anchors.fill: parent; source: parent.parent.m?.thumb ? "file://" + parent.parent.m.thumb : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                        Rectangle {
                            anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 8
                            visible: !!parent.parent.m; width: dT.implicitWidth + 14; height: 22; radius: 11; color: "#cc000000"
                            Text { id: dT; anchors.centerIn: parent; text: root.fmt(parent.parent.parent.m?.duration); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11 }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ShellState.launch(["xdg-open", parent.parent.modelData.path]) }
                    }
                    Column {
                        anchors.top: shot.bottom; anchors.topMargin: 6; x: 10
                        width: parent.width - 20
                        Text { width: parent.width; elide: Text.ElideRight; text: ScreenShare.active ? I18n.t("Gravação") : parent.parent.modelData.name.replace(/\.\w+$/, ""); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: true }
                        Row {
                            spacing: 2
                            Mini { glyph: "󰆐"; onClicked: { root.trimming = parent.parent.parent.modelData; trimA.text = "0:00"; trimB.text = root.fmt(parent.parent.parent.m?.duration) } }
                            Mini { glyph: "󰉋"; onClicked: Quickshell.execDetached(["qs", "ipc", "call", "files", "open", parent.parent.parent.modelData.path.replace(/\/[^\/]*$/, "")]) }
                            Mini { glyph: "󰄜"; onClicked: { if (Devices.connected) Devices.share([parent.parent.parent.modelData.path]); else root.say(I18n.t("Celular não conectado (KDE Connect)")) } }
                            Mini { glyph: "󰩹"; onClicked: { Quickshell.execDetached(["gio", "trash", parent.parent.parent.modelData.path]); reloadLater.restart() } }
                        }
                    }
                }
                Text { anchors.centerIn: parent; visible: parent.count === 0; text: I18n.t("Nenhuma gravação ainda"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 14 }
            }
        }

        // ---- Cortar ----
        Rectangle {
            anchors.fill: parent
            visible: root.trimming !== null
            color: "#aa000000"
            MouseArea { anchors.fill: parent; onClicked: root.trimming = null }
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(420, parent.width - 40); height: tCol.implicitHeight + 40
                radius: ShellState.rXl; color: ShellState.s1
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    id: tCol
                    x: 20; y: 20; width: parent.width - 40
                    spacing: 12
                    Text { text: I18n.t("Cortar a gravação"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 17; font.bold: true }
                    Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: I18n.t("Guarda só o trecho entre o início e o fim (minutos:segundos). A original continua."); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                    RowLayout {
                        spacing: 10
                        Rectangle { implicitWidth: 110; implicitHeight: 38; radius: ShellState.rMd; color: ShellState.s2; TextInput { id: trimA; anchors.fill: parent; anchors.margins: 10; verticalAlignment: TextInput.AlignVCenter; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 } }
                        Text { text: "→"; color: ShellState.textDim; font.pixelSize: 16 }
                        Rectangle { implicitWidth: 110; implicitHeight: 38; radius: ShellState.rMd; color: ShellState.s2; TextInput { id: trimB; anchors.fill: parent; anchors.margins: 10; verticalAlignment: TextInput.AlignVCenter; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 } }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Item { Layout.fillWidth: true }
                        Opt { text: I18n.t("Cancelar"); onClicked: root.trimming = null }
                        Opt {
                            text: I18n.t("Cortar"); on: true
                            onClicked: {
                                const p = root.trimming.path
                                root.trimming = null
                                root.say(I18n.t("Cortando…"))
                                runner.then = out => { root.say(out ? I18n.t("Salva como cópia cortada") : I18n.t("Não deu para cortar")); root.load() }
                                runner.command = [root.script, "trim", p, String(root.parseT(trimA.text)), String(root.parseT(trimB.text))]
                                runner.running = true
                            }
                        }
                    }
                }
            }
        }
        Rectangle {
            visible: root.toast !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            width: toT.implicitWidth + 32; height: 28; radius: 8
            color: ShellState.s2; z: 30
            Text { id: toT; anchors.centerIn: parent; text: root.toast; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        }
    }

    component Opt: Rectangle {
        id: op
        property string text
        property bool on: false
        signal clicked()
        width: opT.implicitWidth + 28; height: 28; radius: 8
        implicitWidth: width; implicitHeight: height
        color: on ? ShellState.accent : opA.containsMouse ? Qt.alpha(ShellState.fg, 0.12) : Qt.alpha(ShellState.fg, 0.07)
        Text { id: opT; anchors.centerIn: parent; text: op.text; color: op.on ? ShellState.onAccent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: op.on }
        MouseArea { id: opA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: op.clicked() }
    }
    component Mini: Rectangle {
        id: mn
        property string glyph
        signal clicked()
        width: 30; height: 30; radius: 15
        color: mnA.containsMouse ? ShellState.s4 : "transparent"
        Text { anchors.centerIn: parent; text: mn.glyph; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
        MouseArea { id: mnA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mn.clicked() }
    }
}
