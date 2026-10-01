// Notas do Orbe (SUPER + N). Editor "ao vivo", como o Obsidian/Typora: cada
// linha aparece formatada (títulos, negrito, itálico, riscado, código, listas,
// citações, blocos de código, links, imagens) e só a linha em edição mostra o
// texto cru. Checklists ("- [ ]") marcam com um clique. Enter continua listas,
// Tab/Shift+Tab recuam, Ctrl+B/Ctrl+I formatam, Ctrl+V cola imagens.
// Organização: busca no conteúdo, pastas, notas fixadas e, durante uma aula da
// agenda, o atalho para a nota do aluno (uma seção por dia).
// Arquivos .md em ~/Documents/Notes (hypr/scripts/orbe-notes), no backup do Drive.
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
    property var folders: []
    property string dir: ""
    property string folder: ""            // "" todas | "__pinned" fixadas | pasta
    property string query: ""
    property string current: ""           // nota aberta
    property int editIndex: -1            // linha em edição (-1 nenhuma)
    property int pendingCursor: 0
    property bool dirty: false
    property var codeMask: []             // linhas dentro de ``` … ```
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-notes"
    readonly property string mono: "JetBrainsMono Nerd Font"
    readonly property var currentNote: notes.find(n => n.path === current) ?? null

    IpcHandler {
        target: "notes"
        function toggle(): void { root.shown ? root.close() : root.open() }
        // Testes: abre uma nota e uma linha
        function openPath(path: string, line: int): void { root.shown = true; root.relist(); root.select(path, line) }
    }

    // ---------- Abrir / fechar ----------
    function open() {
        shown = true
        relist(() => {
            if (current) return
            const first = shownNotes[0]
            if (first && !first.title) select(first.path, 0)
            else newNote()
        })
    }
    function close() { flush(); dropIfEmpty(); editIndex = -1; shown = false; current = ""; blocks.clear() }

    // ---------- Lista de notas ----------
    Process {
        id: lister
        property var then: null
        command: [root.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const d = JSON.parse(text); root.notes = d.notes; root.folders = d.folders; root.dir = d.dir } catch (e) {}
                if (lister.then) { const t = lister.then; lister.then = null; t() }
            }
        }
    }
    function relist(then) {
        if (then) lister.then = then
        if (!lister.running) lister.running = true
    }
    Timer { id: relistLater; interval: 1200; onTriggered: root.relist() }

    function plain(s) { return (s ?? "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase() }
    readonly property var shownNotes: notes.filter(n =>
        (folder === "" || (folder === "__pinned" ? n.pinned : n.folder === folder))
        && (!query || plain(n.title + " " + n.text).includes(plain(query))))

    // Comandos do script com resposta
    Process {
        id: runner
        property var then: null
        stdout: StdioCollector { onStreamFinished: { if (runner.then) { const t = runner.then; runner.then = null; t(text.trim()) } } }
    }
    function run(args, then) {
        if (runner.running) return
        runner.then = then ?? null
        runner.command = [script].concat(args)
        runner.running = true
    }
    function newNote() {
        flush(); dropIfEmpty()
        run(["new", folder === "__pinned" ? "" : folder], p => { select(p, 0); relist() })
    }

    // ---------- Nota aberta: uma linha por item ----------
    ListModel { id: blocks }
    FileView {
        id: noteFile
        path: root.current || Quickshell.statePath("notes-none")
        blockLoading: true
        printErrors: false
    }
    function select(p, line) {
        if (p !== current) {
            flush(); dropIfEmpty()
            editIndex = -1
            current = p
            blocks.clear()
            for (const l of noteFile.text().replace(/\n$/, "").split("\n")) blocks.append({ t: l })
            if (blocks.count === 0) blocks.append({ t: "" })
            updateCode()
        }
        if (line !== undefined && line >= 0) edit(Math.min(line, blocks.count - 1), 1e9)
        else if (blocks.count === 1 && blocks.get(0).t === "") edit(0, 0)
    }
    function textOf() {
        const out = []
        for (let i = 0; i < blocks.count; i++) out.push(blocks.get(i).t)
        return out.join("\n")
    }
    Timer { id: saveLater; interval: 600; onTriggered: root.flush() }
    function changed() { dirty = true; saveLater.restart(); relistLater.restart() }
    function flush() {
        if (!dirty || !current) return
        noteFile.setText(textOf() + "\n")
        dirty = false
    }
    function dropIfEmpty() {
        if (current && textOf().trim() === "") Quickshell.execDetached(["rm", "-f", current])
    }
    function removeNote() {
        if (!current) return
        Quickshell.execDetached(["gio", "trash", current])
        current = ""; blocks.clear(); dirty = false; editIndex = -1
        relist(() => { if (shownNotes.length) select(shownNotes[0].path); else newNote() })
    }
    function togglePin() { if (current) { flush(); run(["pin", current], () => relist()) } }
    function moveTo(f) { if (current) { flush(); run(["move", current, f], p => { current = p; relist() }) } }

    // Linhas de código (entre ```), para mostrar em fonte mono
    function updateCode() {
        const m = []
        let inside = false
        for (let i = 0; i < blocks.count; i++) {
            const fence = blocks.get(i).t.trim().startsWith("```")
            m.push(inside || fence)
            if (fence) inside = !inside
        }
        codeMask = m
    }

    // ---------- Edição ----------
    function edit(i, cursor) {
        pendingCursor = cursor
        editIndex = i
        blockList.positionViewAtIndex(i, ListView.Contain)
    }
    // Texto mudou na linha i (colar várias linhas vira várias linhas)
    function edited(i, text) {
        if (text.includes("\n")) {
            const parts = text.split("\n")
            blocks.setProperty(i, "t", parts[0])
            for (let k = 1; k < parts.length; k++) blocks.insert(i + k, { t: parts[k] })
            updateCode()
            edit(i + parts.length - 1, parts[parts.length - 1].length)
        } else {
            const was = blocks.get(i).t
            blocks.setProperty(i, "t", text)
            if (was.trim().startsWith("```") !== text.trim().startsWith("```")) updateCode()
        }
        changed()
    }
    readonly property var listRe: /^(\s*)(- \[[ xX]\] |[-*] |(\d+)\. |> )/
    function keyIn(e, ed, i) {
        const ctrl = e.modifiers & Qt.ControlModifier
        const pos = ed.cursorPosition
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
            e.accepted = true
            const before = ed.text.slice(0, pos), after = ed.text.slice(pos)
            const m = before.match(listRe)
            // Item de lista vazio + Enter: sai da lista
            if (m && before === m[0] && after === "") { ed.text = ""; return }
            let prefix = ""
            if (m) prefix = m[1] + (m[2].startsWith("- [") ? "- [ ] " : m[3] ? (parseInt(m[3]) + 1) + ". " : m[2])
            ed.text = before
            blocks.insert(i + 1, { t: prefix + after })
            updateCode(); changed()
            edit(i + 1, prefix.length)
        } else if (e.key === Qt.Key_Backspace && pos === 0 && ed.selectedText === "" && i > 0) {
            e.accepted = true
            const prev = blocks.get(i - 1).t
            blocks.setProperty(i - 1, "t", prev + ed.text)
            blocks.remove(i)
            updateCode(); changed()
            edit(i - 1, prev.length)
        } else if (e.key === Qt.Key_Backspace && ed.selectedText === "") {
            // Logo depois do marcador da lista: tira o marcador
            const m = ed.text.match(listRe)
            if (m && pos === m[0].length) { e.accepted = true; ed.text = m[1] + ed.text.slice(pos); ed.cursorPosition = m[1].length }
        } else if (e.key === Qt.Key_Up && i > 0 && ed.cursorRectangle.y < 4) {
            e.accepted = true; edit(i - 1, pos)
        } else if (e.key === Qt.Key_Down && i < blocks.count - 1 && ed.cursorRectangle.y + ed.cursorRectangle.height > ed.height - 4) {
            e.accepted = true; edit(i + 1, pos)
        } else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
            e.accepted = true
            if (e.key === Qt.Key_Backtab || (e.modifiers & Qt.ShiftModifier)) {
                if (ed.text.startsWith("  ")) { ed.text = ed.text.slice(2); ed.cursorPosition = Math.max(0, pos - 2) }
            } else { ed.text = "  " + ed.text; ed.cursorPosition = pos + 2 }
        } else if (ctrl && (e.key === Qt.Key_B || e.key === Qt.Key_I)) {
            e.accepted = true
            const mark = e.key === Qt.Key_B ? "**" : "*"
            const a = ed.selectionStart, b = ed.selectionEnd
            const sel = ed.text.slice(a, b)
            ed.remove(a, b); ed.insert(a, mark + sel + mark)
            ed.cursorPosition = sel ? a + sel.length + mark.length * 2 : a + mark.length
        } else if (ctrl && e.key === Qt.Key_V) {
            // Imagem na área de transferência vira um anexo; texto cola normal
            e.accepted = true
            paster.target = ed
            paster.running = true
        } else if (e.key === Qt.Key_Escape) {
            e.accepted = true
            editIndex = -1
        }
    }
    Process {
        id: paster
        property var target: null
        command: ["wl-paste", "--list-types"]
        stdout: StdioCollector {
            onStreamFinished: {
                const ed = paster.target
                if (!ed) return
                if (/image\/png/.test(text)) {
                    root.flush()
                    root.run(["attach", root.current], r => {
                        if (!r) return
                        const i = root.editIndex
                        blocks.insert(i + 1, { t: "![](" + r + ")" })
                        blocks.insert(i + 2, { t: "" })
                        root.changed()
                        root.edit(i + 2, 0)
                    })
                } else ed.paste()
            }
        }
    }
    // Clique na caixinha do checklist
    function toggleCheck(i) {
        const t = blocks.get(i).t
        blocks.setProperty(i, "t", t.replace(/- \[( |x|X)\]/, m => m === "- [ ]" ? "- [x]" : "- [ ]"))
        changed()
    }

    // ---------- Como cada linha aparece ----------
    function esc(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
    function inline(s) {
        let h = esc(s)
        h = h.replace(/`([^`]+)`/g, '<font face="JetBrainsMono Nerd Font" color="#ff9f0a">$1</font>')
        h = h.replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>").replace(/__([^_]+)__/g, "<b>$1</b>")
        h = h.replace(/(^|[^*])\*([^*]+)\*/g, "$1<i>$2</i>").replace(/(^|\W)_([^_]+)_(?=\W|$)/g, "$1<i>$2</i>")
        h = h.replace(/~~([^~]+)~~/g, "<s>$1</s>")
        h = h.replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, '<a href="$2">$1</a>')
        h = h.replace(/(^|[\s(])(https?:\/\/[^\s<)]+)/g, '$1<a href="$2">$2</a>')
        return h
    }
    // { kind, level, indent, html, checked, marker, src }
    function render(t, code) {
        if (code) return { kind: t.trim().startsWith("```") ? "fence" : "code", html: esc(t) }
        const indent = (t.match(/^\s*/)[0].length / 2) | 0
        let m
        if ((m = t.match(/^(#{1,3})\s+(.*)$/))) return { kind: "heading", level: m[1].length, html: inline(m[2]) }
        if ((m = t.match(/^\s*- \[( |x|X)\]\s?(.*)$/))) return { kind: "check", indent: indent, checked: m[1] !== " ", html: inline(m[2]) }
        if ((m = t.match(/^\s*[-*]\s+(.*)$/))) return { kind: "bullet", indent: indent, marker: "•", html: inline(m[1]) }
        if ((m = t.match(/^\s*(\d+)\.\s+(.*)$/))) return { kind: "bullet", indent: indent, marker: m[1] + ".", html: inline(m[2]) }
        if ((m = t.match(/^>\s?(.*)$/))) return { kind: "quote", html: inline(m[1]) }
        if (/^\s*(---|\*\*\*|___)\s*$/.test(t)) return { kind: "rule" }
        if ((m = t.match(/^\s*!\[[^\]]*\]\(([^)]+)\)\s*$/))) return { kind: "image", src: m[1] }
        return { kind: "text", html: inline(t) }
    }
    function imageUrl(src) {
        if (/^(https?|file):/.test(src)) return src
        if (src.startsWith("/")) return "file://" + src
        return "file://" + current.replace(/\/[^\/]*$/, "") + "/" + src
    }
    function sizeFor(level) { return level === 1 ? 28 : level === 2 ? 22 : level === 3 ? 18 : 15 }

    // ---------- Aula agora: nota do aluno ----------
    property real now: Date.now()
    Timer { interval: 30000; repeat: true; running: root.shown; onTriggered: root.now = Date.now() }
    readonly property var lesson: Info.events.find(e => !e.allDay && e.start - now < 10 * 60000 && e.end > now) ?? null
    readonly property string lessonName: lesson ? lesson.title.replace(/^\s*(aula|aulas|class|lesson)\s+(de\s+|com\s+|with\s+)?/i, "").trim() : ""
    function openLesson() {
        if (!lesson) return
        flush(); dropIfEmpty()
        run(["student", lesson.title], r => {
            try {
                const o = JSON.parse(r)
                current = ""          // força recarregar (a seção de hoje foi escrita agora)
                select(o.path, o.line)
                relist()
            } catch (e) {}
        })
    }

    // Data curta na lista
    function ago(t) {
        const d = new Date(t * 1000), today = new Date()
        return d.toDateString() === today.toDateString()
            ? d.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
            : d.toLocaleDateString(I18n.locale, "d MMM")
    }

    // =================================================================
    FloatingWindow {
        visible: root.shown
        title: I18n.t("Notas")
        implicitWidth: 1000
        implicitHeight: 640
        color: "#000000"
        onVisibleChanged: if (!visible && root.shown) root.close()

        Shortcut { sequence: "Ctrl+N"; onActivated: root.newNote() }
        Shortcut { sequence: "Ctrl+F"; onActivated: search.forceActiveFocus() }
        Shortcut { sequence: "Escape"; enabled: root.editIndex < 0; onActivated: root.close() }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ============ Coluna da esquerda: busca, pastas, notas ============
            ColumnLayout {
                Layout.preferredWidth: 300
                Layout.maximumWidth: 300
                Layout.fillWidth: false
                Layout.fillHeight: true
                Layout.margins: 16
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        leftPadding: 4
                        text: I18n.t("Notas")
                        color: "#ffffff"
                        font.family: ShellState.uiFont; font.pixelSize: 24; font.bold: true
                    }
                    IconBtn { glyph: "󰎜"; tip: I18n.t("Nova nota (Ctrl+N)"); onClicked: root.newNote() }
                }

                // Busca
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 38; radius: 19
                    color: "#121212"
                    Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: ShellState.textFaint; font.family: root.mono; font.pixelSize: 15 }
                    TextInput {
                        id: search
                        anchors.fill: parent; anchors.leftMargin: 38; anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#ffffff"
                        font.family: ShellState.uiFont; font.pixelSize: 13
                        clip: true
                        onTextChanged: root.query = text
                        Keys.onEscapePressed: { text = ""; focus = false }
                        Text { anchors.verticalCenter: parent.verticalCenter; visible: !search.text; text: I18n.t("Buscar nas notas"); color: ShellState.textFaint; font: search.font }
                    }
                }

                // Pastas
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Chip { label: I18n.t("Todas"); selected: root.folder === ""; onClicked: root.folder = "" }
                    Chip { label: "󰐃 " + I18n.t("Fixadas"); selected: root.folder === "__pinned"; onClicked: root.folder = "__pinned" }
                    Repeater {
                        model: root.folders
                        Chip {
                            required property string modelData
                            label: "󰉋 " + modelData
                            selected: root.folder === modelData
                            onClicked: root.folder = modelData
                        }
                    }
                    // Pasta nova
                    Rectangle {
                        id: newFolder
                        property bool typing: false
                        width: typing ? 140 : 32; height: 30; radius: 15
                        color: "#1c1c1e"
                        Text { visible: !newFolder.typing; anchors.centerIn: parent; text: "󰉗"; color: "#ffffff"; font.family: root.mono; font.pixelSize: 14 }
                        MouseArea { visible: !newFolder.typing; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { newFolder.typing = true; folderInput.forceActiveFocus() } }
                        TextInput {
                            id: folderInput
                            visible: newFolder.typing
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            color: "#ffffff"; font.family: ShellState.uiFont; font.pixelSize: 12
                            clip: true
                            onAccepted: {
                                const name = text.trim()
                                text = ""; newFolder.typing = false
                                if (name) root.run(["mkdir", name], n => { root.relist(); if (n) root.folder = n })
                            }
                            Keys.onEscapePressed: { text = ""; newFolder.typing = false }
                            onActiveFocusChanged: if (!activeFocus && !text) newFolder.typing = false
                            Text { anchors.verticalCenter: parent.verticalCenter; visible: !folderInput.text; text: I18n.t("Nova pasta"); color: ShellState.textFaint; font: folderInput.font }
                        }
                    }
                }

                // Aula acontecendo: atalho para a nota do aluno
                Rectangle {
                    visible: root.lesson !== null
                    Layout.fillWidth: true
                    implicitHeight: 44; radius: 16
                    color: lessonArea.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                        spacing: 8
                        Text { text: "󰑴"; color: ShellState.onAccent; font.family: root.mono; font.pixelSize: 16 }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: ScreenShare.active ? I18n.t("Nota da aula de agora") : I18n.t("Nota de") + " " + root.lessonName
                            color: ShellState.onAccent
                            font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                        }
                        Text { text: "󰁔"; color: ShellState.onAccent; font.family: root.mono; font.pixelSize: 14 }
                    }
                    MouseArea { id: lessonArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openLesson() }
                }

                ListView {
                    id: noteList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    model: root.shownNotes
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: modelData.path === root.current
                        width: ListView.view.width
                        height: 64; radius: 16
                        color: sel ? "#1c1c1e" : nArea.containsMouse ? "#0e0e0e" : "transparent"
                        MouseArea { id: nArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.select(parent.modelData.path) }
                        ColumnLayout {
                            anchors.verticalCenter: parent.verticalCenter
                            x: 14; width: parent.width - 28
                            spacing: 3
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Text { visible: modelData.pinned; text: "󰐃"; color: ShellState.accent; font.family: root.mono; font.pixelSize: 11 }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title || I18n.t("Nota nova")
                                    elide: Text.ElideRight
                                    color: modelData.title ? "#ffffff" : ShellState.textDim
                                    font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                                }
                                // Checklist: feitos / total
                                Rectangle {
                                    visible: modelData.total > 0
                                    implicitWidth: cText.implicitWidth + 12; implicitHeight: 18; radius: 9
                                    color: modelData.done === modelData.total ? "#1f3a26" : "#1c1c1e"
                                    Text {
                                        id: cText
                                        anchors.centerIn: parent
                                        text: "󰄬 " + modelData.done + "/" + modelData.total
                                        color: modelData.done === modelData.total ? "#30d158" : ShellState.textDim
                                        font.family: ShellState.uiFont; font.pixelSize: 10
                                    }
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.ago(modelData.mtime) + (modelData.folder && root.folder !== modelData.folder ? "  ·  " + modelData.folder : "")
                                      + (modelData.preview ? "  ·  " + modelData.preview : "")
                                elide: Text.ElideRight
                                color: ShellState.textDim
                                font.family: ShellState.uiFont; font.pixelSize: 11
                            }
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: root.shownNotes.length === 0
                        text: root.query ? I18n.t("Nada encontrado") : I18n.t("Nenhuma nota aqui")
                        color: ShellState.textFaint
                        font.family: ShellState.uiFont; font.pixelSize: 13
                    }
                }
            }
            Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: "#141414" }

            // ============ Editor ============
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Barra de cima: pasta, fixar, mover, apagar
                RowLayout {
                    id: topBar
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        leftPadding: 18
                        text: root.currentNote ? (root.currentNote.folder || I18n.t("Notas")) + "  ·  " + root.ago(root.currentNote.mtime) : ""
                        color: ShellState.textFaint
                        font.family: ShellState.uiFont; font.pixelSize: 11
                    }
                    Text {
                        text: root.dirty ? I18n.t("Salvando…") : I18n.t("Salvo")
                        color: ShellState.textFaint
                        font.family: ShellState.uiFont; font.pixelSize: 11
                        rightPadding: 6
                    }
                    IconBtn { glyph: root.currentNote?.pinned ? "󰐃" : "󰤰"; tip: I18n.t("Fixar no topo"); active: root.currentNote?.pinned ?? false; onClicked: root.togglePin() }
                    IconBtn { glyph: "󰉒"; tip: I18n.t("Mover para pasta"); onClicked: moveMenu.visible = !moveMenu.visible }
                    IconBtn { glyph: "󰩹"; tip: I18n.t("Apagar"); onClicked: root.removeNote() }
                }

                // Linhas
                ListView {
                    id: blockList
                    anchors.top: topBar.bottom; anchors.topMargin: 6
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    anchors.leftMargin: 40; anchors.rightMargin: 40; anchors.bottomMargin: 20
                    clip: true
                    model: blocks
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    cacheBuffer: 2000
                    delegate: Item {
                        id: row
                        required property int index
                        required property string t
                        readonly property bool editing: index === root.editIndex
                        readonly property var r: root.render(t, root.codeMask[index] ?? false)
                        width: ListView.view.width
                        height: Math.max(r.kind === "rule" ? 18 : 26, loader.item ? loader.item.implicitHeight + (r.kind === "heading" && !editing ? 8 : 0) : 26)

                        Loader {
                            id: loader
                            width: parent.width
                            y: row.r.kind === "heading" && !row.editing ? 6 : 0
                            sourceComponent: row.editing ? editorComp : viewComp
                        }

                        // ---- Linha em edição (texto cru) ----
                        Component {
                            id: editorComp
                            TextEdit {
                                id: ed
                                width: row.width
                                bottomPadding: 4
                                wrapMode: TextEdit.Wrap
                                textFormat: TextEdit.PlainText
                                color: "#ffffff"
                                selectionColor: Qt.rgba(ShellState.accent.r, ShellState.accent.g, ShellState.accent.b, 0.45)
                                selectedTextColor: "#ffffff"
                                font.family: row.r.kind === "code" || row.r.kind === "fence" ? root.mono : ShellState.uiFont
                                font.pixelSize: row.r.kind === "heading" ? root.sizeFor(row.r.level) : 15
                                font.bold: row.r.kind === "heading"
                                Component.onCompleted: {
                                    text = row.t
                                    cursorPosition = Math.min(root.pendingCursor, length)
                                    forceActiveFocus()
                                }
                                onTextChanged: if (text !== row.t) root.edited(row.index, text)
                                Keys.onPressed: e => root.keyIn(e, ed, row.index)
                                onActiveFocusChanged: if (!activeFocus && root.editIndex === row.index && !moveMenu.visible) editLater.restart()
                                // Perdeu o foco para fora das notas: termina a edição
                                Timer { id: editLater; interval: 150; onTriggered: if (!ed.activeFocus && root.editIndex === row.index) root.editIndex = -1 }
                            }
                        }

                        // ---- Linha formatada ----
                        Component {
                            id: viewComp
                            Item {
                                width: row.width
                                implicitHeight: row.r.kind === "image" ? img.height + 6
                                              : Math.max(26, body.implicitHeight + (row.r.kind === "code" || row.r.kind === "fence" ? 6 : 2))

                                // Fundo dos blocos de código
                                Rectangle {
                                    visible: row.r.kind === "code" || row.r.kind === "fence"
                                    anchors.fill: parent
                                    anchors.topMargin: -1; anchors.bottomMargin: -1
                                    color: "#0d0d0d"
                                }
                                // Barra da citação
                                Rectangle {
                                    visible: row.r.kind === "quote"
                                    x: 2; width: 3; height: parent.height; radius: 1.5
                                    color: ShellState.accent
                                }
                                // Linha horizontal
                                Rectangle {
                                    visible: row.r.kind === "rule"
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width; height: 1
                                    color: "#2c2c2e"
                                }
                                // Caixinha do checklist
                                Rectangle {
                                    id: box
                                    visible: row.r.kind === "check"
                                    x: (row.r.indent ?? 0) * 22
                                    y: 4
                                    width: 18; height: 18; radius: 6
                                    color: row.r.checked ? ShellState.accent : "transparent"
                                    border.width: row.r.checked ? 0 : 1.5
                                    border.color: ShellState.textDim
                                    Text { anchors.centerIn: parent; visible: row.r.checked ?? false; text: "󰄬"; color: ShellState.onAccent; font.family: root.mono; font.pixelSize: 12 }
                                    MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleCheck(row.index) }
                                }
                                // Marcador da lista
                                Text {
                                    id: marker
                                    visible: row.r.kind === "bullet"
                                    x: (row.r.indent ?? 0) * 22 + 4
                                    y: 2
                                    text: row.r.marker ?? ""
                                    color: ShellState.accent
                                    font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true
                                }
                                // Imagem
                                Image {
                                    id: img
                                    visible: row.r.kind === "image"
                                    source: row.r.kind === "image" ? root.imageUrl(row.r.src) : ""
                                    width: Math.min(parent.width, sourceSize.width > 0 ? sourceSize.width : parent.width)
                                    height: visible && sourceSize.width > 0 ? width * sourceSize.height / sourceSize.width : 0
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                }
                                Text {
                                    id: body
                                    visible: row.r.kind !== "rule" && row.r.kind !== "image"
                                    x: row.r.kind === "check" ? box.x + 28 : row.r.kind === "bullet" ? marker.x + marker.implicitWidth + 10
                                       : row.r.kind === "quote" ? 16 : row.r.kind === "code" || row.r.kind === "fence" ? 12 : 0
                                    y: row.r.kind === "code" || row.r.kind === "fence" ? 3 : 1
                                    width: parent.width - x
                                    text: row.r.kind === "fence" ? "" : (row.r.html ?? "")
                                    textFormat: Text.StyledText
                                    wrapMode: Text.Wrap
                                    linkColor: ShellState.accent
                                    color: row.r.checked ? ShellState.textFaint : row.r.kind === "quote" ? "#c7c7c7" : "#ffffff"
                                    font.strikeout: row.r.checked ?? false
                                    font.family: row.r.kind === "code" || row.r.kind === "fence" ? root.mono : ShellState.uiFont
                                    font.pixelSize: row.r.kind === "heading" ? root.sizeFor(row.r.level) : row.r.kind === "code" ? 13 : 15
                                    font.bold: row.r.kind === "heading"
                                    font.italic: row.r.kind === "quote"
                                }
                                // Clique fora da caixinha: edita a linha (no link, abre)
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.leftMargin: row.r.kind === "check" ? box.x + 24 : 0
                                    hoverEnabled: true
                                    readonly property string link: body.linkAt(mouseX - body.x + anchors.leftMargin, mouseY - body.y)
                                    cursorShape: link ? Qt.PointingHandCursor : Qt.IBeamCursor
                                    onClicked: {
                                        if (link) { ShellState.launch(["xdg-open", link]); return }
                                        root.edit(row.index, 1e9)
                                    }
                                }
                            }
                        }
                    }
                    // Clique abaixo da última linha: continua escrevendo no fim
                    footer: Item {
                        width: ListView.view.width
                        height: 240
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.IBeamCursor
                            onClicked: {
                                const last = blocks.count - 1
                                if (last < 0) return
                                if (blocks.get(last).t !== "") { blocks.append({ t: "" }); root.changed(); root.edit(last + 1, 0) }
                                else root.edit(last, 0)
                            }
                        }
                    }
                    // Nota vazia: a dica
                    Text {
                        visible: blocks.count === 1 && root.editIndex !== 0 && (blocks.get(0)?.t ?? "") === ""
                        y: 2
                        text: I18n.t("Escreva aqui… a primeira linha vira o título")
                        color: ShellState.textFaint
                        font.family: ShellState.uiFont; font.pixelSize: 15
                    }
                }

                // Menu "mover para pasta"
                Rectangle {
                    id: moveMenu
                    visible: false
                    anchors.right: parent.right; anchors.rightMargin: 56
                    y: topBar.y + topBar.height + 4
                    width: 200
                    height: moveCol.implicitHeight + 16
                    radius: 16
                    color: "#121212"
                    z: 10
                    Column {
                        id: moveCol
                        x: 8; y: 8
                        width: parent.width - 16
                        Repeater {
                            model: [""].concat(root.folders)
                            Rectangle {
                                required property string modelData
                                width: moveCol.width; height: 34; radius: 12
                                color: mArea.containsMouse ? "#1c1c1e" : "transparent"
                                Text {
                                    x: 12; anchors.verticalCenter: parent.verticalCenter
                                    text: (parent.modelData ? "󰉋  " + parent.modelData : "󰈙  " + I18n.t("Sem pasta"))
                                          + ((root.currentNote?.folder ?? "") === parent.modelData ? "  ✓" : "")
                                    color: "#ffffff"
                                    font.family: ShellState.uiFont; font.pixelSize: 13
                                }
                                MouseArea { id: mArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { moveMenu.visible = false; root.moveTo(parent.modelData) } }
                            }
                        }
                    }
                }
            }
        }
    }

    component IconBtn: Rectangle {
        id: ib
        property string glyph
        property string tip
        property bool active: false
        signal clicked()
        implicitWidth: 34; implicitHeight: 34; radius: 17
        color: ibArea.containsMouse ? "#2c2c2e" : "transparent"
        Text { anchors.centerIn: parent; text: ib.glyph; color: ib.active ? ShellState.accent : "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
        MouseArea { id: ibArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ib.clicked() }
    }
    component Chip: Rectangle {
        id: ch
        property string label
        property bool selected: false
        signal clicked()
        width: chText.implicitWidth + 24; height: 30; radius: 15
        color: selected ? ShellState.accent : chArea.containsMouse ? "#262626" : "#1c1c1e"
        Text {
            id: chText
            anchors.centerIn: parent
            text: ch.label
            color: ch.selected ? ShellState.onAccent : "#ffffff"
            font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: ch.selected
        }
        MouseArea { id: chArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ch.clicked() }
    }
}
