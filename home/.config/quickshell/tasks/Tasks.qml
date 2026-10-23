// Orbe Tarefas: lista de tarefas com datas, prioridade e listas.
// Escreva do jeito que fala: "Corrigir redações amanhã 15h !! #Aulas" vira
// uma tarefa para amanhã às 15h, prioridade alta, na lista Aulas. Tarefas com
// hora viram lembrete na ilha (e o lembrete some ao concluir). Visões: Hoje
// (com as atrasadas), Próximos 7 dias, Todas, Sem data, Feitas e as listas.
// Arquivo: ~/Documents/.orbe-tarefas.json (vai no backup do Drive).
//   qs ipc call tasks toggle | add "texto"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"
import "../common"

Scope {
    id: root

    property bool shown: false
    property var tasks: []                 // { id, text, notes, done, doneAt, due, hasTime, prio, list, created, rem }
    property string view: "today"          // today | week | all | nodate | done | list:Nome
    property var selected: null
    property real now: Date.now()
    readonly property var prioColors: ["#3a3a3c", "#0a84ff", "#ff9f0a", "#ff453a"]

    // Comandos (`qs ipc call tasks …`): o IpcHandler fica no shell.qml, que carrega
    // este app só quando é aberto (common/AppSlot)
    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown }
        function add(text: string): void { root.addFrom(text) }
        function list(): string { return JSON.stringify(root.tasks) }
        function view(v: string): void { root.shown = true; root.view = v; root.selected = root.shownTasks[0] ?? null }
    }
    Timer { interval: 30000; repeat: true; running: root.shown; onTriggered: root.now = Date.now() }

    // ---------- Arquivo ----------
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/Documents/.orbe-tarefas.json"
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.tasks = JSON.parse(text() || "[]") } catch (e) {} }
    }
    function save() { file.setText(JSON.stringify(tasks, null, 1)) }
    function update(t, patch) {
        const nt = Object.assign({}, t, patch)
        tasks = tasks.map(x => x.id === t.id ? nt : x)
        if (selected && selected.id === t.id) selected = nt
        syncReminder(nt)
        save()
        return nt
    }
    function remove(t) {
        if (t.rem) Reminders.remove(t.rem)
        tasks = tasks.filter(x => x.id !== t.id)
        if (selected && selected.id === t.id) selected = null
        save()
    }
    // Hora marcada e não feita: lembrete na ilha; senão, sem lembrete
    function syncReminder(t) {
        const want = t.hasTime && !t.done && t.due > Date.now()
        const has = t.rem && Reminders.list.some(r => r.id === t.rem && r.at === t.due && r.text === t.text)
        if (want && has) return
        if (t.rem) Reminders.remove(t.rem)
        const rem = want ? Reminders.add(t.text, t.due, true) : 0
        if (rem !== (t.rem ?? 0)) {
            tasks = tasks.map(x => x.id === t.id ? Object.assign({}, x, { rem: rem }) : x)
            if (selected && selected.id === t.id) selected = Object.assign({}, selected, { rem: rem })
        }
    }
    function toggleDone(t) { update(t, { done: !t.done, doneAt: t.done ? 0 : Date.now() }) }

    // ---------- Escrever do jeito que fala ----------
    function sod(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()) }
    function parse(s) {
        let text = " " + s + " ", due = 0, hasTime = false, prio = 0, list = ""
        const now = new Date()
        let day = null
        const take = re => { const m = text.match(re); if (m) text = text.replace(m[0], " "); return m }
        let m
        if ((m = take(/\s(!{1,3})(?=\s)/))) prio = m[1].length
        if ((m = take(/\s#([^\s#]+)/))) list = m[1]
        if ((m = take(/\s(hoje|today)(?=\s)/i))) day = sod(now)
        else if ((m = take(/\s(depois de amanh[ãa])(?=\s)/i))) { day = sod(now); day.setDate(day.getDate() + 2) }
        else if ((m = take(/\s(amanh[ãa]|tomorrow)(?=\s)/i))) { day = sod(now); day.setDate(day.getDate() + 1) }
        else if ((m = take(/\s(?:em|in)\s+(\d+)\s+(dias?|days?|semanas?|weeks?)(?=\s)/i))) { day = sod(now); day.setDate(day.getDate() + parseInt(m[1]) * (/^s|^w/i.test(m[2]) ? 7 : 1)) }
        else if ((m = take(/\s(semana que vem|pr[óo]xima semana|next week)(?=\s)/i))) { day = sod(now); day.setDate(day.getDate() + ((8 - day.getDay()) % 7 || 7)) }
        else if ((m = take(/\s(\d{1,2})\/(\d{1,2})(?:\/(\d{2,4}))?(?=\s)/))) {
            const y = m[3] ? (m[3].length === 2 ? 2000 + parseInt(m[3]) : parseInt(m[3])) : now.getFullYear()
            day = new Date(y, parseInt(m[2]) - 1, parseInt(m[1]))
            if (!m[3] && day < sod(now)) day.setFullYear(y + 1)
        } else {
            const names = [["domingo", "sunday"], ["segunda", "monday"], ["terça", "terca", "tuesday"], ["quarta", "wednesday"], ["quinta", "thursday"], ["sexta", "friday"], ["sábado", "sabado", "saturday"]]
            for (let k = 0; k < 7 && !day; k++) {
                const re = new RegExp("\\s(?:na |no |on )?(" + names[k].join("|") + ")(?:-feira)?(?=\\s)", "i")
                if ((m = take(re))) { day = sod(now); day.setDate(day.getDate() + (((k - day.getDay()) + 7) % 7 || 7)) }
            }
        }
        if ((m = take(/\s(?:às|as|at|à)?\s*(\d{1,2})(?:[:h](\d{2}))?\s*(h|am|pm)(?=\s)|\s(?:às|as|at)\s+(\d{1,2})(?::(\d{2}))?(?=\s)/i))) {
            let h = parseInt(m[1] ?? m[4]), mi = parseInt(m[2] ?? m[5] ?? "0")
            const ap = (m[3] || "").toLowerCase()
            if (ap === "pm" && h < 12) h += 12
            if (ap === "am" && h === 12) h = 0
            if (h < 24 && mi < 60) {
                if (!day) { day = sod(now); const t = new Date(day); t.setHours(h, mi); if (t < now) day.setDate(day.getDate() + 1) }
                day = new Date(day); day.setHours(h, mi, 0, 0)
                hasTime = true
            }
        }
        if (day) due = day.getTime()
        return { text: text.replace(/\s+/g, " ").trim(), due: due, hasTime: hasTime, prio: prio, list: list }
    }
    function addFrom(s) {
        const p = parse(s)
        if (!p.text) return
        if (!p.list && view.startsWith("list:")) p.list = view.slice(5)
        if (!p.due && view === "today") p.due = sod(new Date()).getTime()
        const t = Object.assign({ id: Date.now(), notes: "", done: false, doneAt: 0, created: Date.now(), rem: 0 }, p)
        tasks = tasks.concat([t])
        syncReminder(t)
        save()
    }

    // ---------- Visões ----------
    readonly property real todayEnd: sod(new Date(now)).getTime() + 864e5
    readonly property var lists: [...new Set(tasks.map(t => t.list).filter(l => l))].sort()
    function inView(t, v) {
        if (v === "done") return t.done
        if (t.done) return false
        if (v === "today") return t.due > 0 && t.due < todayEnd
        if (v === "week") return t.due > 0 && t.due < todayEnd + 6 * 864e5
        if (v === "nodate") return !t.due
        if (v.startsWith("list:")) return t.list === v.slice(5)
        return true
    }
    function count(v) { return tasks.filter(t => inView(t, v)).length }
    // Busca (Ctrl+F): procura em todas as tarefas, não só na visão aberta
    property string query: ""
    function matches(t) { const q = query.trim().toLowerCase(); return (t.text + " " + (t.notes ?? "") + " " + (t.list ?? "")).toLowerCase().includes(q) }
    readonly property var shownTasks: tasks.filter(t => query.trim() ? matches(t) : inView(t, view)).sort((a, b) =>
        view === "done" ? b.doneAt - a.doneAt
        : ((a.due || 9e15) - (b.due || 9e15)) || (b.prio - a.prio) || (a.created - b.created))
    function dueLabel(t) {
        if (!t.due) return ""
        const d = new Date(t.due), today = sod(new Date(now))
        const diff = Math.round((sod(d) - today) / 864e5)
        const day = diff === 0 ? I18n.t("Hoje") : diff === 1 ? I18n.t("Amanhã") : diff === -1 ? I18n.t("Ontem")
                  : diff > 1 && diff < 7 ? d.toLocaleDateString(I18n.locale, "dddd") : d.toLocaleDateString(I18n.locale, "d MMM")
        return day + (t.hasTime ? " " + d.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP") : "")
    }
    function overdue(t) { return !t.done && t.due > 0 && (t.hasTime ? t.due < now : t.due < sod(new Date(now)).getTime()) }
    readonly property string viewName: ({ today: I18n.t("Hoje"), week: I18n.t("Próximos 7 dias"), all: I18n.t("Todas"), nodate: I18n.t("Sem data"), done: I18n.t("Feitas") })[view] ?? view.slice(5)

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Tarefas")
        implicitWidth: 1000
        implicitHeight: 680
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false
        Shortcut { sequence: "Escape"; onActivated: taskSearch.visible ? taskSearch.close() : root.selected ? root.selected = null : root.shown = false }
        Shortcut { sequence: "Ctrl+F"; onActivated: taskSearch.open() }
        Shortcut { sequence: "Ctrl+N"; onActivated: addInput.forceActiveFocus() }
        readonly property bool narrow: width < 760

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ---- Listas ----
            ColumnLayout {
                visible: !win.narrow
                Layout.preferredWidth: 240
                Layout.maximumWidth: 240
                Layout.fillWidth: false
                Layout.fillHeight: true
                Layout.margins: 16
                spacing: 4
                Text { text: I18n.t("Tarefas"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 24; font.bold: true; bottomPadding: 10; leftPadding: 4 }
                Nav { v: "today"; glyph: "󰃶"; label: I18n.t("Hoje") }
                Nav { v: "week"; glyph: "󰸗"; label: I18n.t("Próximos 7 dias") }
                Nav { v: "all"; glyph: "󰄱"; label: I18n.t("Todas") }
                Nav { v: "nodate"; glyph: "󰘬"; label: I18n.t("Sem data") }
                Nav { v: "done"; glyph: "󰄬"; label: I18n.t("Feitas") }
                Text { visible: root.lists.length > 0; text: I18n.t("Listas"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11; topPadding: 14; bottomPadding: 4; leftPadding: 8 }
                Repeater {
                    model: root.lists
                    Nav { required property string modelData; v: "list:" + modelData; glyph: "󰉋"; label: modelData }
                }
                Item { Layout.fillHeight: true }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    leftPadding: 8
                    text: I18n.t("Dica: \"amanhã 15h\", \"sexta\", \"12/10\", \"!!\" (prioridade) e \"#Lista\" ao escrever.")
                    color: ShellState.textFaint
                    font.family: ShellState.uiFont; font.pixelSize: 11
                }
            }
            Rectangle { visible: !win.narrow; Layout.fillHeight: true; implicitWidth: 1; color: ShellState.s1 }

            // ---- Tarefas ----
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 20
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: root.query.trim() ? I18n.t("Resultados") : root.viewName; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true }
                    Text { text: root.shownTasks.length; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 16; leftPadding: 6 }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        visible: !taskSearch.visible
                        width: 34; height: 34; radius: 17
                        color: taskSearchA.containsMouse ? ShellState.s3 : ShellState.s1
                        Text { anchors.centerIn: parent; text: "󰍉"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
                        MouseArea { id: taskSearchA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: taskSearch.open() }
                    }
                }
                // Visões em chips na janela estreita
                Flow {
                    visible: win.narrow
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: ["today", "week", "all", "nodate", "done"].concat(root.lists.map(l => "list:" + l))
                        Rectangle {
                            required property string modelData
                            readonly property bool sel: root.view === modelData
                            width: cT.implicitWidth + 22; height: 28; radius: 14
                            color: sel ? ShellState.accent : ShellState.s1
                            Text { id: cT; anchors.centerIn: parent; text: ({ today: I18n.t("Hoje"), week: I18n.t("7 dias"), all: I18n.t("Todas"), nodate: I18n.t("Sem data"), done: I18n.t("Feitas") })[parent.modelData] ?? parent.modelData.slice(5); color: parent.sel ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.view = parent.modelData }
                        }
                    }
                }

                SearchBar {
                    id: taskSearch
                    hint: I18n.t("Buscar tarefas")
                    onTextChanged: root.query = text
                }

                // Nova tarefa
                Rectangle {
                    visible: root.view !== "done" && !taskSearch.searching
                    Layout.fillWidth: true
                    implicitHeight: 46; radius: 23
                    color: ShellState.s1
                    Text { x: 16; anchors.verticalCenter: parent.verticalCenter; text: "󰐕"; color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 17 }
                    TextInput {
                        id: addInput
                        anchors.fill: parent; anchors.leftMargin: 44; anchors.rightMargin: 16
                        verticalAlignment: TextInput.AlignVCenter
                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14
                        clip: true
                        onAccepted: { root.addFrom(text); text = "" }
                        Text { anchors.verticalCenter: parent.verticalCenter; visible: !addInput.text; text: I18n.t("Nova tarefa… (ex.: Corrigir redações amanhã 15h !! #Aulas)"); color: ShellState.textFaint; font: addInput.font }
                    }
                    // Prévia do que foi entendido
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                        visible: addInput.text !== ""
                        readonly property var p: root.parse(addInput.text)
                        text: [p.due ? "󰃭 " + root.dueLabel(p) : "", p.prio ? "!".repeat(p.prio) : "", p.list ? "#" + p.list : ""].filter(x => x).join("   ")
                        color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 12
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 2
                    model: root.shownTasks
                    boundsBehavior: Flickable.StopAtBounds
                    add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 180 } }
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        readonly property var t: modelData
                        width: ListView.view.width
                        height: 52; radius: ShellState.rMd
                        color: root.selected?.id === t.id ? ShellState.s1 : rArea.containsMouse ? ShellState.s0 : "transparent"
                        MouseArea { id: rArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selected = row.t }
                        // Caixinha (na cor da prioridade)
                        Rectangle {
                            id: box
                            x: 12; anchors.verticalCenter: parent.verticalCenter
                            width: 22; height: 22; radius: 11
                            color: row.t.done ? ShellState.accent : "transparent"
                            border.width: row.t.done ? 0 : 2
                            border.color: row.t.prio ? root.prioColors[row.t.prio] : ShellState.textDim
                            Text { anchors.centerIn: parent; visible: row.t.done; text: "󰄬"; color: ShellState.onAccent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleDone(row.t) }
                        }
                        Column {
                            anchors.left: box.right; anchors.leftMargin: 14
                            anchors.right: meta.left; anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Text {
                                width: parent.width; elide: Text.ElideRight
                                text: row.t.text
                                color: row.t.done ? ShellState.textFaint : ShellState.fg
                                font.strikeout: row.t.done
                                font.family: ShellState.uiFont; font.pixelSize: 14
                            }
                            Text {
                                visible: (row.t.notes ?? "") !== ""
                                width: parent.width; elide: Text.ElideRight
                                text: (row.t.notes ?? "").split("\n")[0]
                                color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11
                            }
                        }
                        Row {
                            id: meta
                            anchors.right: parent.right; anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10
                            Text { visible: row.t.list !== "" && !root.view.startsWith("list:"); text: "#" + row.t.list; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                            Text {
                                visible: row.t.due > 0 && row.t.hasTime && !row.t.done
                                text: "󰀠"
                                color: root.overdue(row.t) ? ShellState.red : ShellState.textDim
                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                            }
                            Text {
                                visible: row.t.due > 0
                                text: root.dueLabel(row.t)
                                color: root.overdue(row.t) ? ShellState.red : ShellState.textDim
                                font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                        }
                    }
                    Column {
                        anchors.centerIn: parent
                        visible: parent.count === 0
                        spacing: 8
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.view === "done" ? "󰄬" : "󰸞"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 40 }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.view === "today" ? I18n.t("Nada para hoje") : I18n.t("Nenhuma tarefa aqui"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 14 }
                    }
                }
            }

            // ---- Detalhes da tarefa ----
            Rectangle {
                visible: root.selected !== null && !win.narrow
                Layout.preferredWidth: 300
                Layout.fillHeight: true
                color: ShellState.s0
                Loader { anchors.fill: parent; active: parent.visible; sourceComponent: detail }
            }
        }
        // Janela estreita: os detalhes por cima
        Rectangle {
            anchors.fill: parent
            visible: root.selected !== null && win.narrow
            color: "#cc000000"
            MouseArea { anchors.fill: parent; onClicked: root.selected = null }
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(360, parent.width - 40); height: Math.min(520, parent.height - 40)
                radius: ShellState.rXl; color: ShellState.s0
                MouseArea { anchors.fill: parent }
                Loader { anchors.fill: parent; active: parent.parent.visible; sourceComponent: detail }
            }
        }
    }

    Component {
        id: detail
        ColumnLayout {
            readonly property var t: root.selected
            spacing: 12
            Item { implicitHeight: 6 }
            RowLayout {
                Layout.fillWidth: true; Layout.leftMargin: 18; Layout.rightMargin: 10
                Text { Layout.fillWidth: true; text: I18n.t("Detalhes"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                Small { glyph: "󰩹"; onClicked: root.remove(parent.parent.t) }
                Small { glyph: "󰅖"; onClicked: root.selected = null }
            }
            Rectangle {
                Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14
                implicitHeight: titleEd.contentHeight + 20; radius: ShellState.rMd; color: ShellState.s1
                TextEdit {
                    id: titleEd
                    anchors.fill: parent; anchors.margins: 10
                    wrapMode: TextEdit.Wrap
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 16; font.bold: true
                    text: parent.parent.t?.text ?? ""
                    onActiveFocusChanged: if (!activeFocus && parent.parent.t && text.trim() && text !== parent.parent.t.text) root.update(parent.parent.t, { text: text.trim() })
                }
            }
            // Data
            Text { Layout.leftMargin: 18; text: I18n.t("Data"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
            Flow {
                Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14
                spacing: 6
                Repeater {
                    model: [[I18n.t("Hoje"), 0], [I18n.t("Amanhã"), 1], [I18n.t("Próx. semana"), 7], [I18n.t("Sem data"), -1]]
                    Pill {
                        required property var modelData
                        text: modelData[0]
                        onClicked: {
                            const t = root.selected
                            if (modelData[1] < 0) { root.update(t, { due: 0, hasTime: false }); return }
                            const d = root.sod(new Date()); d.setDate(d.getDate() + modelData[1])
                            if (t.hasTime && t.due) { const o = new Date(t.due); d.setHours(o.getHours(), o.getMinutes()) }
                            root.update(t, { due: d.getTime() })
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 36; radius: ShellState.rSm; color: ShellState.s1
                    TextInput {
                        id: whenEd
                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                        text: root.selected ? root.dueLabel(root.selected) : ""
                        onAccepted: {
                            const p = root.parse(text)
                            if (p.due) root.update(root.selected, { due: p.due, hasTime: p.hasTime })
                            focus = false
                        }
                        Text { anchors.verticalCenter: parent.verticalCenter; visible: !whenEd.text; text: I18n.t("ex.: sexta 9h, 20/10 14:30"); color: ShellState.textFaint; font: whenEd.font }
                    }
                }
            }
            // Prioridade
            Text { Layout.leftMargin: 18; text: I18n.t("Prioridade"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
            Row {
                Layout.leftMargin: 14
                spacing: 6
                Repeater {
                    model: [I18n.t("Nenhuma"), "!", "!!", "!!!"]
                    Pill {
                        required property string modelData
                        required property int index
                        text: modelData
                        selected: (root.selected?.prio ?? 0) === index
                        tint: root.prioColors[index]
                        onClicked: root.update(root.selected, { prio: index })
                    }
                }
            }
            // Lista
            Text { Layout.leftMargin: 18; text: I18n.t("Lista"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
            Rectangle {
                Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14
                implicitHeight: 36; radius: ShellState.rSm; color: ShellState.s1
                TextInput {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                    text: root.selected?.list ?? ""
                    onAccepted: { root.update(root.selected, { list: text.trim().replace(/^#/, "") }); focus = false }
                    onActiveFocusChanged: if (!activeFocus && root.selected && text.trim().replace(/^#/, "") !== root.selected.list) root.update(root.selected, { list: text.trim().replace(/^#/, "") })
                }
            }
            // Anotações
            Text { Layout.leftMargin: 18; text: I18n.t("Anotações"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true; Layout.leftMargin: 14; Layout.rightMargin: 14; Layout.bottomMargin: 14
                radius: ShellState.rMd; color: ShellState.s1
                TextEdit {
                    anchors.fill: parent; anchors.margins: 12
                    wrapMode: TextEdit.Wrap
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                    text: root.selected?.notes ?? ""
                    onActiveFocusChanged: if (!activeFocus && root.selected && text !== root.selected.notes) root.update(root.selected, { notes: text })
                }
            }
        }
    }

    component Nav: Rectangle {
        id: nv
        property string v
        property string glyph
        property string label
        readonly property bool sel: root.view === v
        Layout.fillWidth: true
        implicitHeight: 40; radius: 20
        color: sel ? ShellState.accent : nvArea.containsMouse ? ShellState.s1 : "transparent"
        Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: nv.glyph; color: nv.sel ? ShellState.onAccent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
        Text { x: 44; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 90; elide: Text.ElideRight; text: nv.label; color: nv.sel ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: nv.sel }
        Text { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; visible: nv.v !== "done" && root.count(nv.v) > 0; text: root.count(nv.v); color: nv.sel ? ShellState.onAccent : ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
        MouseArea { id: nvArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.view = nv.v; root.selected = null } }
    }
    component Pill: Rectangle {
        id: pl
        property string text
        property bool selected: false
        property color tint: ShellState.accent
        signal clicked()
        width: plT.implicitWidth + 22; height: 30; radius: 15
        color: selected ? tint : plA.containsMouse ? ShellState.s3 : ShellState.s2
        Text { id: plT; anchors.centerIn: parent; text: pl.text; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: pl.selected }
        MouseArea { id: plA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pl.clicked() }
    }
    component Small: Rectangle {
        id: sm
        property string glyph
        signal clicked()
        implicitWidth: 30; implicitHeight: 30; radius: 15
        color: smA.containsMouse ? ShellState.s4 : "transparent"
        Text { anchors.centerIn: parent; text: sm.glyph; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
        MouseArea { id: smA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sm.clicked() }
    }
}
