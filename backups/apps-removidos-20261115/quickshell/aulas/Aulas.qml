// Orbe Aulas: os alunos e as aulas de cada mês, tirados da agenda (eventos
// que começam com "Aula"; o resto do título é o aluno). Para cada aluno:
// aulas do mês com presença (aconteceu, falta, cancelada), valor por aula,
// total e a mensagem de cobrança pronta (copiar ou abrir no WhatsApp, com o
// Pix). Nomes iguais escritos diferente podem ser juntados. Com a tela
// compartilhada, os nomes viram "Aluno 1, 2…".
// Dados: ~/Documents/.orbe-aulas.json (vai no backup do Drive).
//   qs ipc call aulas toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"
import "../common"

Scope {
    id: root

    property bool shown: false
    property date month: new Date(new Date().getFullYear(), new Date().getMonth(), 1)
    property var events: []
    property bool loading: false
    property string selected: ""           // aluno aberto
    property bool settingsOpen: false
    property string tab: "alunos"          // alunos | auloes
    property string toast: ""
    readonly property string script: Paths.lib + "/orbe-info"

    property alias ipc: ipcApi
    QtObject {
        id: ipcApi
        function toggle(): void { root.shown = !root.shown; if (root.shown) root.load() }
        // qs ipc call aulas auloes: abre direto na aba de aulões
        function auloes(): void { root.tab = "auloes"; if (!root.shown) { root.shown = true; root.load() } }
        function summary(): string { return JSON.stringify(root.students.map(s => ({ n: s.classes.length, total: s.total }))) }
    }
    function say(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 2600; onTriggered: root.toast = "" }

    // ---------- Dados ----------
    property var data: ({ settings: {}, students: {}, att: {}, alias: {} })
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/Documents/.orbe-aulas.json"
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { const d = JSON.parse(text() || "{}"); root.data = Object.assign({ settings: {}, students: {}, att: {}, alias: {} }, d) } catch (e) {} }
    }
    function save() { file.setText(JSON.stringify(data, null, 1)) }
    function patchData(f) { const d = JSON.parse(JSON.stringify(data)); f(d); data = d; save() }
    readonly property var settings: Object.assign({ pix: "", price: 0, chargeMissed: true,
        template: I18n.t("Olá, {nome}! Segue o resumo das aulas de {mes}: {n} aulas ({datas}). Valor: {total}. Pix: {pix}. Obrigado!") }, data.settings)
    function setSetting(k, v) { patchData(d => { d.settings[k] = v }) }
    function studentInfo(name) { return Object.assign({ price: settings.price, phone: "" }, data.students[name] ?? {}) }
    function setStudent(name, k, v) { patchData(d => { d.students[name] = Object.assign({}, d.students[name] ?? {}, { [k]: v }) }) }
    function merge(from, into) { patchData(d => { d.alias[from] = into }); if (selected === from) selected = into; say(I18n.t("Juntado com") + " " + into) }

    // ---------- Agenda do mês ----------
    Process {
        id: fetcher
        stdout: StdioCollector { onStreamFinished: { root.loading = false; try { const d = JSON.parse(text); if (d.events) root.events = d.events } catch (e) {} } }
    }
    function iso(d) { return d.toLocaleDateString(Qt.locale("C"), "yyyy-MM-dd") }
    function load() {
        const a = month, b = new Date(month.getFullYear(), month.getMonth() + 1, 1)
        loading = true
        fetcher.command = [script, "calendar-range", iso(a), iso(b)]
        fetcher.running = true
    }
    function move(n) { month = new Date(month.getFullYear(), month.getMonth() + n, 1); selected = ""; load() }

    // "Aula Leo (reposição)" → "Leo"; títulos que não são aula: null
    function studentOf(title) {
        const m = title.match(/^\s*aulas?\s*(?:de\s+|com\s+|-\s*)?(.+)$/i)
        if (!m) return null
        let n = m[1].replace(/\(.*?\)/g, "").replace(/\s+/g, " ").trim()
        if (!n) return null
        n = n.charAt(0).toUpperCase() + n.slice(1)
        return data.alias[n] ?? n
    }
    function key(e) { return e.start + "|" + e.title }
    function statusOf(e) { return data.att[key(e)] ?? (e.end < Date.now() ? "ok" : "agendada") }
    function setStatus(e, st) { patchData(d => { d.att[key(e)] = st }) }

    readonly property var students: {
        const by = {}
        for (const e of events) {
            if (e.allDay) continue
            const n = studentOf(e.title)
            if (!n) continue
            const s = by[n] ?? (by[n] = { name: n, classes: [] })
            s.classes.push(e)
        }
        const out = Object.values(by).map(s => {
            s.classes.sort((a, b) => a.start - b.start)
            const info = studentInfo(s.name)
            const billable = s.classes.filter(e => { const st = statusOf(e); return st === "ok" || st === "agendada" || (st === "falta" && settings.chargeMissed) })
            s.billable = billable.length
            s.missed = s.classes.filter(e => statusOf(e) === "falta").length
            s.price = Number(info.price) || 0
            s.total = s.billable * s.price
            s.phone = info.phone
            return s
        })
        out.sort((a, b) => a.name.localeCompare(b.name))
        return out
    }
    readonly property var current: students.find(s => s.name === selected) ?? null
    property string query: ""                // busca de alunos (Ctrl+F)
    readonly property var shownStudents: query.trim() ? students.filter(s => s.name.toLowerCase().includes(query.trim().toLowerCase())) : students
    readonly property real monthTotal: students.reduce((a, s) => a + s.total, 0)
    readonly property int monthClasses: students.reduce((a, s) => a + s.billable, 0)
    function shownName(s) { return ScreenShare.active ? I18n.t("Aluno") + " " + (students.findIndex(x => x.name === s.name) + 1) : s.name }
    function money(v) { return "R$ " + Number(v).toLocaleString(Qt.locale("pt_BR"), "f", 2) }
    function monthName() { const t = month.toLocaleDateString(I18n.locale, "MMMM yyyy"); return t.charAt(0).toUpperCase() + t.slice(1) }

    // ---------- Cobrança ----------
    function message(s) {
        const dates = s.classes.filter(e => statusOf(e) !== "cancelada" && (statusOf(e) !== "falta" || settings.chargeMissed))
                               .map(e => new Date(e.start).toLocaleDateString(Qt.locale("pt_BR"), "dd/MM")).join(", ")
        return settings.template.replace(/\{nome\}/g, s.name.split(" ")[0]).replace(/\{mes\}/g, month.toLocaleDateString(I18n.locale, "MMMM"))
            .replace(/\{n\}/g, s.billable).replace(/\{datas\}/g, dates).replace(/\{total\}/g, money(s.total))
            .replace(/\{valor\}/g, money(s.price)).replace(/\{pix\}/g, settings.pix || "—")
    }
    function copyMessage(s) { Quickshell.execDetached(["wl-copy", "--", message(s)]); say(I18n.t("Mensagem copiada")) }
    function whatsapp(s) {
        const phone = (s.phone || "").replace(/\D/g, "")
        const num = phone.length >= 12 ? phone : phone ? "55" + phone : ""
        ShellState.launch(["xdg-open", "https://wa.me/" + num + "?text=" + encodeURIComponent(message(s))])
    }
    function openNotes(s) {
        notesProc.command = [Paths.lib + "/orbe-notes", "student", "Aula " + s.name]
        notesProc.running = true
    }
    Process {
        id: notesProc
        stdout: StdioCollector { onStreamFinished: { try { const o = JSON.parse(text); Quickshell.execDetached(["qs", "ipc", "call", "notes", "openPath", o.path, String(o.line)]) } catch (e) {} } }
    }

    FloatingWindow {
        id: win
        visible: root.shown
        title: I18n.t("Orbe Aulas")
        implicitWidth: 1100
        implicitHeight: 720
        color: ShellState.bg
        onVisibleChanged: if (!visible) root.shown = false
        Shortcut { sequence: "Escape"; onActivated: root.settingsOpen ? root.settingsOpen = false : studentSearch.visible ? studentSearch.close() : root.selected ? root.selected = "" : root.shown = false }
        Shortcut { sequence: "Ctrl+F"; enabled: root.tab === "alunos"; onActivated: studentSearch.open() }
        readonly property bool narrow: width < 820

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 14

            // ---- Topo: mês e totais ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text { text: I18n.t("Aulas"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 24; font.bold: true }
                Text { visible: root.loading; text: "󰔟"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                // Alunos | Aulões
                Rectangle {
                    Layout.leftMargin: 10
                    implicitWidth: tabRow.implicitWidth + 6; implicitHeight: 34; radius: 17
                    color: ShellState.s1
                    Row {
                        id: tabRow
                        x: 3; anchors.verticalCenter: parent.verticalCenter
                        Repeater {
                            model: [["alunos", I18n.t("Alunos")], ["auloes", I18n.t("Aulões")]]
                            Rectangle {
                                required property var modelData
                                readonly property bool on: root.tab === modelData[0]
                                width: tbT.implicitWidth + 26; height: 28; radius: 14
                                color: on ? ShellState.accent : tbA.containsMouse ? ShellState.s3 : "transparent"
                                Text { id: tbT; anchors.centerIn: parent; text: parent.modelData[1]; color: parent.on ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: parent.on }
                                MouseArea { id: tbA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.tab = parent.modelData[0] }
                            }
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                Small { visible: root.tab === "alunos"; glyph: "󰅁"; onClicked: root.move(-1) }
                Text { visible: root.tab === "alunos"; text: root.monthName(); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true; leftPadding: 6; rightPadding: 6 }
                Small { visible: root.tab === "alunos"; glyph: "󰅂"; onClicked: root.move(1) }
                Small { visible: root.tab === "alunos"; glyph: "󰒓"; onClicked: root.settingsOpen = !root.settingsOpen }
            }
            // Resumo do mês
            RowLayout {
                visible: root.tab === "alunos"
                Layout.fillWidth: true
                spacing: 10
                Stat { label: I18n.t("Alunos"); value: root.students.length }
                Stat { label: I18n.t("Aulas"); value: root.monthClasses }
                Stat { label: I18n.t("A receber"); value: ScreenShare.active ? "—" : root.money(root.monthTotal); accent: true }
                Item { Layout.fillWidth: true }
            }

            Auloes {
                visible: root.tab === "auloes"
                app: root
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

            RowLayout {
                visible: root.tab === "alunos"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14

                // ---- Alunos ----
                ColumnLayout {
                    visible: !win.narrow || !root.current
                    Layout.preferredWidth: win.narrow ? -1 : 380
                    Layout.fillWidth: win.narrow
                    Layout.fillHeight: true
                    spacing: 8
                SearchBar { id: studentSearch; hint: I18n.t("Buscar aluno"); onTextChanged: root.query = text }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    model: root.shownStudents
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: root.selected === modelData.name
                        width: ListView.view.width; height: 58; radius: ShellState.rMd
                        color: sel ? ShellState.s2 : sA.containsMouse ? ShellState.s0 : "transparent"
                        Rectangle {
                            x: 12; anchors.verticalCenter: parent.verticalCenter
                            width: 36; height: 36; radius: 18
                            color: Qt.hsla((parent.modelData.name.charCodeAt(0) * 37 % 360) / 360, 0.45, 0.32, 1)
                            Text { anchors.centerIn: parent; text: ScreenShare.active ? "?" : parent.parent.modelData.name.charAt(0); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                        }
                        Column {
                            x: 60; anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 170
                            Text { width: parent.width; elide: Text.ElideRight; text: root.shownName(parent.parent.modelData); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                            Text {
                                width: parent.width; elide: Text.ElideRight
                                text: parent.parent.modelData.billable + " " + (parent.parent.modelData.billable === 1 ? I18n.t("aula") : I18n.t("aulas"))
                                      + (parent.parent.modelData.missed ? "  ·  " + parent.parent.modelData.missed + " " + I18n.t("falta(s)") : "")
                                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11
                            }
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                            text: ScreenShare.active ? "" : parent.modelData.price ? root.money(parent.modelData.total) : I18n.t("sem valor")
                            color: parent.modelData.price ? ShellState.fg : ShellState.textFaint
                            font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: parent.modelData.price > 0
                        }
                        MouseArea { id: sA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selected = parent.modelData.name }
                    }
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 40
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        visible: parent.count === 0 && !root.loading
                        text: Info.calendarConfigured ? I18n.t("Nenhuma aula neste mês (eventos que começam com \"Aula\")") : I18n.t("Conecte a agenda em Configurações › Data e hora")
                        color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 13
                    }
                }

                }
                // ---- Aluno ----
                Rectangle {
                    visible: root.current !== null
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: ShellState.rXl
                    color: ShellState.s0
                    Flickable {
                        anchors.fill: parent; anchors.margins: 20
                        contentHeight: dCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        ColumnLayout {
                            id: dCol
                            width: parent.width
                            spacing: 12
                            readonly property var s: root.current
                            RowLayout {
                                Layout.fillWidth: true
                                Small { visible: win.narrow; glyph: "󰁍"; onClicked: root.selected = "" }
                                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: dCol.s ? root.shownName(dCol.s) : ""; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true }
                                Text { text: dCol.s && !ScreenShare.active ? root.money(dCol.s.total) : ""; color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 20; font.bold: true }
                            }
                            // Valor e telefone
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Field {
                                    Layout.preferredWidth: 150
                                    label: I18n.t("Valor por aula")
                                    text: dCol.s && dCol.s.price ? String(dCol.s.price).replace(".", ",") : ""
                                    hint: "R$ 0,00"
                                    onCommit: t => root.setStudent(dCol.s.name, "price", parseFloat(t.replace(/[^\d,.]/g, "").replace(",", ".")) || 0)
                                }
                                Field {
                                    Layout.fillWidth: true
                                    label: I18n.t("WhatsApp (com DDD)")
                                    text: dCol.s?.phone ?? ""
                                    hint: "21 99999-9999"
                                    onCommit: t => root.setStudent(dCol.s.name, "phone", t.trim())
                                }
                            }
                            // Aulas do mês
                            Text { text: I18n.t("Aulas do mês"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                            Repeater {
                                model: dCol.s?.classes ?? []
                                Rectangle {
                                    required property var modelData
                                    readonly property string st: root.statusOf(modelData)
                                    Layout.fillWidth: true
                                    implicitHeight: 46; radius: ShellState.rMd
                                    color: ShellState.s1
                                    Text {
                                        x: 14; anchors.verticalCenter: parent.verticalCenter
                                        text: new Date(parent.modelData.start).toLocaleDateString(I18n.locale, "ddd dd/MM") + "  ·  "
                                              + new Date(parent.modelData.start).toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
                                        color: parent.st === "cancelada" ? ShellState.textFaint : ShellState.fg
                                        font.strikeout: parent.st === "cancelada"
                                        font.family: ShellState.uiFont; font.pixelSize: 13
                                    }
                                    Row {
                                        anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 4
                                        Repeater {
                                            model: [["ok", I18n.t("Aconteceu"), ShellState.green], ["falta", I18n.t("Falta"), ShellState.orange], ["cancelada", I18n.t("Cancelada"), "#8e8e93"]]
                                            Rectangle {
                                                required property var modelData
                                                readonly property bool on: parent.parent.st === modelData[0] || (modelData[0] === "ok" && parent.parent.st === "agendada")
                                                width: stT.implicitWidth + 18; height: 28; radius: 14
                                                color: on ? Qt.rgba(Qt.color(modelData[2]).r, Qt.color(modelData[2]).g, Qt.color(modelData[2]).b, 0.25) : "transparent"
                                                border.width: on ? 1 : 0; border.color: modelData[2]
                                                Text { id: stT; anchors.centerIn: parent; text: parent.parent.parent.st === "agendada" && parent.modelData[0] === "ok" ? I18n.t("Agendada") : parent.modelData[1]; color: parent.on ? parent.modelData[2] : ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11; font.bold: parent.on }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.setStatus(parent.parent.parent.modelData, parent.modelData[0]) }
                                            }
                                        }
                                    }
                                }
                            }
                            // Mensagem de cobrança
                            Text { text: I18n.t("Cobrança"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11; topPadding: 6 }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: msgT.implicitHeight + 24; radius: ShellState.rMd
                                color: ShellState.s1
                                Text { id: msgT; x: 12; y: 12; width: parent.width - 24; wrapMode: Text.WordWrap; text: dCol.s && !ScreenShare.active ? root.message(dCol.s) : "—"; color: ShellState.fgSoft; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 8
                                Btn { text: "󰆏  " + I18n.t("Copiar"); onClicked: root.copyMessage(dCol.s) }
                                Btn { text: "󰖣  " + I18n.t("Enviar no WhatsApp"); primary: true; onClicked: root.whatsapp(dCol.s) }
                                Btn { text: "󰎚  " + I18n.t("Notas do aluno"); onClicked: root.openNotes(dCol.s) }
                            }
                            // Juntar nomes (o mesmo aluno escrito de outro jeito na agenda)
                            Text { visible: root.students.length > 1; text: I18n.t("Juntar com outro nome (mesmo aluno)"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11; topPadding: 6 }
                            Flow {
                                visible: root.students.length > 1 && !ScreenShare.active
                                Layout.fillWidth: true
                                spacing: 6
                                Repeater {
                                    model: root.students.filter(x => x.name !== (dCol.s?.name ?? ""))
                                    Rectangle {
                                        required property var modelData
                                        width: jT.implicitWidth + 20; height: 28; radius: 14
                                        color: jA.containsMouse ? ShellState.s4 : ShellState.s2
                                        Text { id: jT; anchors.centerIn: parent; text: "→ " + parent.modelData.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11 }
                                        MouseArea { id: jA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.merge(dCol.s.name, parent.modelData.name) }
                                    }
                                }
                            }
                        }
                    }
                }
                // Nada escolhido (janela larga)
                Item {
                    visible: !root.current && !win.narrow
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Text { anchors.centerIn: parent; text: I18n.t("Escolha um aluno"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 14 }
                }
            }
        }

        // ---- Configurações ----
        Rectangle {
            anchors.fill: parent
            visible: root.settingsOpen
            color: "#aa000000"
            MouseArea { anchors.fill: parent; onClicked: root.settingsOpen = false }
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(520, parent.width - 40); height: sCol.implicitHeight + 44
                radius: ShellState.rXl; color: ShellState.s1
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    id: sCol
                    x: 22; y: 22; width: parent.width - 44
                    spacing: 12
                    Text { text: I18n.t("Cobrança"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 18; font.bold: true }
                    Field { Layout.fillWidth: true; label: I18n.t("Chave Pix"); text: root.settings.pix; hint: I18n.t("CPF, e-mail, telefone ou chave"); onCommit: t => root.setSetting("pix", t.trim()) }
                    Field { Layout.preferredWidth: 180; label: I18n.t("Valor padrão por aula"); text: root.settings.price ? String(root.settings.price).replace(".", ",") : ""; hint: "R$ 0,00"; onCommit: t => root.setSetting("price", parseFloat(t.replace(/[^\d,.]/g, "").replace(",", ".")) || 0) }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 40; radius: ShellState.rMd; color: chA.containsMouse ? ShellState.s2 : "transparent"
                        Text { x: 6; anchors.verticalCenter: parent.verticalCenter; text: (root.settings.chargeMissed ? "󰄲  " : "󰄱  ") + I18n.t("Cobrar as faltas (aula não desmarcada)"); color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13 }
                        MouseArea { id: chA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setSetting("chargeMissed", !root.settings.chargeMissed) }
                    }
                    Text { text: I18n.t("Mensagem ({nome} {mes} {n} {datas} {valor} {total} {pix})"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: Math.max(90, tmpl.contentHeight + 24); radius: ShellState.rMd; color: ShellState.s2
                        TextEdit {
                            id: tmpl
                            anchors.fill: parent; anchors.margins: 12
                            wrapMode: TextEdit.Wrap
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                            text: root.settings.template
                            onActiveFocusChanged: if (!activeFocus && text !== root.settings.template) root.setSetting("template", text)
                        }
                    }
                    RowLayout { Layout.fillWidth: true; Item { Layout.fillWidth: true } Btn { text: I18n.t("Pronto"); primary: true; onClicked: { if (tmpl.text !== root.settings.template) root.setSetting("template", tmpl.text); root.settingsOpen = false } } }
                }
            }
        }
        Rectangle {
            visible: root.toast !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            width: tT.implicitWidth + 32; height: 36; radius: 18
            color: ShellState.s2; z: 30
            Text { id: tT; anchors.centerIn: parent; text: root.toast; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
        }
    }

    component Stat: Rectangle {
        id: st
        property string label
        property var value
        property bool accent: false
        implicitWidth: Math.max(110, stCol.implicitWidth + 28); implicitHeight: 60; radius: ShellState.rLg
        color: ShellState.s0
        Column {
            id: stCol
            anchors.centerIn: parent
            Text { text: st.label; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
            Text { text: st.value; color: st.accent ? ShellState.accent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 18; font.bold: true }
        }
    }
    component Field: ColumnLayout {
        id: fd
        property string label
        property alias text: fIn.text
        property string hint
        signal commit(string t)
        spacing: 4
        Text { text: fd.label; color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 38; radius: ShellState.rMd; color: ShellState.s2
            TextInput {
                id: fIn
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                clip: true
                onAccepted: { fd.commit(text); focus = false }
                onActiveFocusChanged: if (!activeFocus) fd.commit(text)
                Text { anchors.verticalCenter: parent.verticalCenter; visible: !fIn.text; text: fd.hint; color: ShellState.textFaint; font: fIn.font }
            }
        }
    }
    component Small: Rectangle {
        id: sm
        property string glyph
        signal clicked()
        implicitWidth: 34; implicitHeight: 34; radius: 17
        color: smA.containsMouse ? ShellState.s4 : ShellState.s1
        Text { anchors.centerIn: parent; text: sm.glyph; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
        MouseArea { id: smA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sm.clicked() }
    }
    component Btn: Rectangle {
        id: b
        property string text
        property bool primary: false
        signal clicked()
        width: bT.implicitWidth + 30; height: 38; radius: 19
        implicitWidth: width; implicitHeight: height
        color: primary ? (bA.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent) : (bA.containsMouse ? ShellState.s4 : ShellState.s2)
        Text { id: bT; anchors.centerIn: parent; text: b.text; color: b.primary ? ShellState.onAccent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; font.bold: true }
        MouseArea { id: bA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
}
