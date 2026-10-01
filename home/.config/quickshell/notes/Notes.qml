// Notas rápidas (SUPER + N): abre na hora, já numa nota nova se a última
// estiver preenchida; salva sozinho enquanto você digita. A primeira linha
// vira o título. Notas vazias somem ao trocar de nota ou fechar.
// Arquivos em ~/Documents/Notes (hypr/scripts/orbe-notes), no backup do Drive.
//   qs ipc call notes toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Scope {
    id: root

    property bool shown: false
    property var notes: []
    property string current: ""           // caminho da nota aberta
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-notes"

    IpcHandler {
        target: "notes"
        function toggle(): void { root.shown ? root.close() : root.open() }
    }
    function open() {
        shown = true
        current = ""
        lister.then = () => {
            // Continua na última nota se ela ainda estiver vazia; senão, uma nova
            if (notes.length && !notes[0].title) select(notes[0].path)
            else newNote()
        }
        lister.running = true
    }
    function close() { flush(); dropIfEmpty(); shown = false }

    Process {
        id: lister
        property var then: null
        command: [root.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.notes = JSON.parse(text) } catch (e) {}
                if (lister.then) { const t = lister.then; lister.then = null; t() }
            }
        }
    }
    function relist() { if (!lister.running) lister.running = true }
    Process {
        id: creator
        command: [root.script, "new"]
        stdout: StdioCollector { onStreamFinished: { root.select(text.trim()); root.relist() } }
    }
    function newNote() { flush(); dropIfEmpty(); creator.running = true }

    // ---- Nota aberta ----
    FileView {
        id: noteFile
        path: root.current || Quickshell.statePath("notes-none")   // sem nota aberta: um caminho qualquer
        blockLoading: true
        printErrors: false
    }
    function select(p) {
        if (p === current) return
        flush(); dropIfEmpty()
        current = p
        editor.text = noteFile.text()
        editor.cursorPosition = editor.text.length
        editor.forceActiveFocus()
    }
    // Salva um instante depois de parar de digitar
    Timer { id: saveLater; interval: 600; onTriggered: root.flush() }
    property bool dirty: false
    function flush() {
        if (!dirty || !current) return
        noteFile.setText(editor.text)
        dirty = false
        relist()
    }
    function dropIfEmpty() {
        if (current && editor.text.trim() === "") Quickshell.execDetached(["rm", "-f", current])
    }
    function remove() {
        if (!current) return
        Quickshell.execDetached(["gio", "trash", current])
        current = ""; editor.text = ""; dirty = false
        lister.then = () => { if (notes.length) select(notes[0].path); else newNote() }
        relist()
    }
    function ago(t) {
        const d = new Date(t * 1000), today = new Date()
        return d.toDateString() === today.toDateString()
            ? d.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
            : d.toLocaleDateString(I18n.locale, "d MMM")
    }

    FloatingWindow {
        visible: root.shown
        title: I18n.t("Notas")
        implicitWidth: 860
        implicitHeight: 560
        color: "#000000"
        onVisibleChanged: if (!visible && root.shown) root.close()

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ---- Lista ----
            ColumnLayout {
                Layout.preferredWidth: 250
                Layout.maximumWidth: 250
                Layout.fillWidth: false
                Layout.fillHeight: true
                Layout.margins: 16
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        leftPadding: 6
                        text: I18n.t("Notas")
                        color: "#ffffff"
                        font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true
                    }
                    IconBtn { glyph: "󰎜"; onClicked: root.newNote() }
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    model: root.notes
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: modelData.path === root.current
                        width: ListView.view.width
                        height: 58; radius: 16
                        color: sel ? "#1c1c1e" : nArea.containsMouse ? "#121212" : "transparent"
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            x: 14; width: parent.width - 28
                            spacing: 3
                            Text {
                                width: parent.width
                                text: modelData.title || I18n.t("Nota nova")
                                elide: Text.ElideRight
                                color: modelData.title ? "#ffffff" : ShellState.textDim
                                font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                            }
                            Text {
                                width: parent.width
                                text: root.ago(modelData.mtime) + (modelData.preview ? "  " + modelData.preview : "")
                                elide: Text.ElideRight
                                color: ShellState.textDim
                                font.family: ShellState.uiFont; font.pixelSize: 11
                            }
                        }
                        MouseArea { id: nArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.select(parent.modelData.path) }
                    }
                }
            }
            Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: "#1c1c1e" }

            // ---- Editor ----
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Flickable {
                    id: flick
                    anchors.fill: parent
                    anchors.margins: 28
                    anchors.topMargin: 24
                    contentHeight: editor.contentHeight + 40
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    TextEdit {
                        id: editor
                        width: flick.width
                        wrapMode: TextEdit.Wrap
                        color: "#ffffff"
                        selectionColor: "#3a3a3c"
                        font.family: ShellState.uiFont; font.pixelSize: 15
                        textFormat: TextEdit.PlainText
                        onTextChanged: if (activeFocus) { root.dirty = true; saveLater.restart() }
                        Keys.onEscapePressed: root.close()
                        Text {
                            visible: !editor.text
                            text: I18n.t("Escreva aqui… a primeira linha vira o título")
                            color: ShellState.textFaint
                            font: editor.font
                        }
                    }
                }
                Row {
                    anchors.right: parent.right; anchors.bottom: parent.bottom
                    anchors.margins: 16
                    spacing: 6
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.dirty ? I18n.t("Salvando…") : I18n.t("Salvo")
                        color: ShellState.textFaint
                        font.family: ShellState.uiFont; font.pixelSize: 11
                        rightPadding: 6
                    }
                    IconBtn { glyph: "󰉋"; onClicked: { Quickshell.execDetached(["qs", "ipc", "call", "files", "open", root.current.replace(/\/[^\/]*$/, "")]) } }
                    IconBtn { glyph: "󰩹"; onClicked: root.remove() }
                }
            }
        }
    }

    component IconBtn: Rectangle {
        id: ib
        property string glyph
        signal clicked()
        width: 34; height: 34; radius: 17
        color: ibArea.containsMouse ? "#2c2c2e" : "transparent"
        Text { anchors.centerIn: parent; text: ib.glyph; color: "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
        MouseArea { id: ibArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ib.clicked() }
    }
}
