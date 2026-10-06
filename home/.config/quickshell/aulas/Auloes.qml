// Aba "Aulões" do Orbe Aulas: lê o calendário de testes e provas da escola
// (prints da tabela; hypr/scripts/orbe-provas), filtra as matérias que você
// ensina, sugere o horário do aulão na véspera (tarde livre na sua agenda),
// cria o evento no Google Agenda e gera o cartaz (hypr/scripts/orbe-cartaz).
// Dados em ~/Documents/.orbe-aulas.json → "auloes": { exams, subjects, done }.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Item {
    id: au
    required property var app                // o Scope do Aulas.qml (data, patchData, say)
    readonly property string scripts: Quickshell.env("HOME") + "/.config/hypr/scripts/"

    readonly property var store: Object.assign({ exams: [], subjects: ["LÍNGUA INGLESA", "GEOGRAPHY"], done: {} }, app.data.auloes ?? {})
    function patch(f) { app.patchData(d => { d.auloes = Object.assign({ exams: [], subjects: ["LÍNGUA INGLESA", "GEOGRAPHY"], done: {} }, d.auloes ?? {}); f(d.auloes) }) }

    function examKey(e) { return e.turma + "|" + e.data + "|" + e.materia }
    readonly property string today: new Date().toLocaleDateString(Qt.locale("C"), "yyyy-MM-dd")
    readonly property var allSubjects: {
        const s = {}
        for (const e of store.exams) if (e.tipo !== "Redação" && e.materia) s[e.materia] = true
        return Object.keys(s).sort()
    }
    // Avaliações das matérias escolhidas, de hoje em diante (sem 2ª chamada e redação)
    readonly property var chosen: store.exams.filter(e => e.data > today && store.subjects.includes(e.materia)
                                                       && (e.tipo === "Teste" || e.tipo === "Prova"))
                                             .sort((a, b) => a.data.localeCompare(b.data) || a.turma.localeCompare(b.turma))

    // ---------- Ler os calendários (prints) ----------
    property bool reading: false
    Process {
        id: picker
        command: ["zenity", "--file-selection", "--multiple", "--separator=\n", "--title=" + I18n.t("Calendários de testes e provas"),
                  "--file-filter=" + I18n.t("Imagens") + " | *.png *.jpg *.jpeg *.webp"]
        stdout: StdioCollector {
            onStreamFinished: {
                const files = text.split("\n").map(s => s.trim()).filter(s => s)
                if (!files.length) return
                au.reading = true
                reader.command = [au.scripts + "orbe-provas", "ler"].concat(files)
                reader.running = true
            }
        }
    }
    Process {
        id: reader
        stdout: StdioCollector {
            onStreamFinished: {
                au.reading = false
                let got = []
                try { got = JSON.parse(text) } catch (e) {}
                if (!got.length) { au.app.say(I18n.t("Não consegui ler as datas desse calendário")); return }
                au.patch(a => {
                    const seen = {}
                    for (const e of a.exams) seen[au.examKey(e) + "|" + e.tipo] = true
                    for (const e of got) if (!seen[au.examKey(e) + "|" + e.tipo]) a.exams.push(e)
                })
                au.app.say(got.length + " " + I18n.t("avaliações lidas"))
                au.suggest()
            }
        }
    }

    // ---------- Horários sugeridos ----------
    property var options: ({})               // examKey → [{inicio, fim, feriado}]
    property var pick: ({})                  // examKey → índice da opção escolhida
    property bool suggesting: false
    Process {
        id: sugg
        stdinEnabled: true
        stdout: StdioCollector {
            onStreamFinished: {
                au.suggesting = false
                try {
                    const o = {}
                    for (const e of JSON.parse(text)) o[au.examKey(e)] = e.opcoes
                    au.options = o
                } catch (e) {}
            }
        }
        onStarted: { write(JSON.stringify(au.chosen.filter(e => !au.store.done[au.examKey(e)]))); stdinEnabled = false }
    }
    function suggest() {
        if (sugg.running) return
        suggesting = true
        sugg.stdinEnabled = true
        sugg.command = [scripts + "orbe-provas", "sugerir", "120"]
        sugg.running = true
    }
    onChosenChanged: suggestLater.restart()
    Timer { id: suggestLater; interval: 300; onTriggered: au.suggest() }

    function optionOf(e) {
        const d = store.done[examKey(e)]
        if (d) return d
        const opts = options[examKey(e)] ?? []
        return opts[Math.min(pick[examKey(e)] ?? 0, opts.length - 1)] ?? null
    }
    function cycle(e) {
        const n = (options[examKey(e)] ?? []).length
        if (n < 2) return
        const p = Object.assign({}, pick); p[examKey(e)] = ((p[examKey(e)] ?? 0) + 1) % n; pick = p
    }

    // ---------- Textos ----------
    function subjectName(m) {
        const map = { "LÍNGUA INGLESA": "Inglês", "GEOGRAPHY": "Geography", "L. PORTUGUESA": "Português", "LÍNGUA ESPANHOLA": "Espanhol",
                      "MATEMÁTICA": "Matemática", "HISTÓRIA": "História", "GEOGRAFIA": "Geografia", "CIÊNCIAS NATURAIS": "Ciências" }
        return map[m] ?? (m.charAt(0) + m.slice(1).toLowerCase())
    }
    function title(e) { return "Aulão de " + subjectName(e.materia) }
    function dateOf(iso) { const p = iso.split("-"); return new Date(+p[0], +p[1] - 1, +p[2]) }
    function weekday(d) { return ["DOMINGO", "SEGUNDA", "TERÇA", "QUARTA", "QUINTA", "SEXTA", "SÁBADO"][d.getDay()] }
    function hhmm(d) { return d.toLocaleTimeString(Qt.locale("C"), "HH:mm") }
    function slotText(o) {
        const a = new Date(o.inicio * 1000), b = new Date(o.fim * 1000)
        return a.toLocaleDateString(Qt.locale("pt_BR"), "ddd dd/MM").replace(".", "") + "  ·  " + hhmm(a) + "–" + hhmm(b)
    }

    // ---------- Ações ----------
    function addToCalendar(e) {
        const o = optionOf(e); if (!o) return
        const f = t => new Date(t * 1000).toLocaleString(Qt.locale("C"), "yyyyMMdd'T'HHmmss")
        const url = "https://calendar.google.com/calendar/render?action=TEMPLATE"
            + "&text=" + encodeURIComponent(title(e) + " – " + e.turma)
            + "&dates=" + f(o.inicio) + "/" + f(o.fim) + "&ctz=America/Sao_Paulo"
            + "&details=" + encodeURIComponent("Revisão para " + e.tipo.toLowerCase() + " de " + subjectName(e.materia)
                                               + " (" + e.turma + ") em " + dateOf(e.data).toLocaleDateString(Qt.locale("pt_BR"), "dd/MM"))
        ShellState.launch(["xdg-open", url])
        patch(a => { a.done[examKey(e)] = o })
        app.say(I18n.t("Confira e salve o evento no navegador"))
    }
    Process {
        id: poster
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim()
                if (f) Quickshell.execDetached(["qs", "-c", Quickshell.env("HOME") + "/.config/quickshell", "ipc", "call", "viewer", "open", f])
                au.app.say(f ? I18n.t("Cartaz salvo em Imagens › Aulões") : I18n.t("Não consegui gerar o cartaz"))
            }
        }
    }
    function makePoster(e) {
        const o = optionOf(e); if (!o || poster.running) return
        const a = new Date(o.inicio * 1000), b = new Date(o.fim * 1000)
        poster.command = [scripts + "orbe-cartaz", "--titulo", title(e), "--turma", e.turma,
                          "--data", weekday(a) + " · " + a.toLocaleDateString(Qt.locale("C"), "dd/MM"),
                          "--hora", hhmm(a) + " ÀS " + hhmm(b)]
        poster.running = true
        app.say(I18n.t("Gerando o cartaz…"))
    }
    function toggleSubject(m) { patch(a => { a.subjects = a.subjects.includes(m) ? a.subjects.filter(x => x !== m) : a.subjects.concat([m]) }) }
    function undo(e) { patch(a => { delete a.done[au.examKey(e)] }) }

    // ---------- Tela ----------
    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: au.store.exams.length ? I18n.t("Escolha as matérias. O aulão é sugerido na véspera, à tarde, no primeiro horário livre da sua agenda.")
                                            : I18n.t("Leia os prints do calendário de testes e provas da escola para começar.")
                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
            }
            Text { visible: au.reading || au.suggesting; text: "󰔟"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
            ABtn { text: "󰋩  " + I18n.t("Ler calendários"); primary: au.store.exams.length === 0; onClicked: if (!picker.running && !reader.running) picker.running = true }
            ABtn { visible: au.store.exams.length > 0; text: "󰑐"; onClicked: au.suggest() }
        }

        // Matérias
        Flow {
            Layout.fillWidth: true
            visible: au.allSubjects.length > 0
            spacing: 6
            Repeater {
                model: au.allSubjects
                Rectangle {
                    required property string modelData
                    readonly property bool on: au.store.subjects.includes(modelData)
                    width: chT.implicitWidth + 24; height: 30; radius: 15
                    color: on ? ShellState.accent : chA.containsMouse ? ShellState.s3 : ShellState.s1
                    Text { id: chT; anchors.centerIn: parent; text: au.subjectName(parent.modelData); color: parent.on ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.bold: parent.on }
                    MouseArea { id: chA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: au.toggleSubject(parent.modelData) }
                }
            }
        }

        // Avaliações e aulões
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            model: au.chosen
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property var opt: au.optionOf(modelData)
                readonly property bool done: !!au.store.done[au.examKey(modelData)]
                readonly property int nOpts: (au.options[au.examKey(modelData)] ?? []).length
                width: ListView.view.width
                height: rowL.implicitHeight + 24
                radius: 16
                color: ShellState.s0
                RowLayout {
                    id: rowL
                    x: 14; y: 12; width: parent.width - 28
                    spacing: 10
                    // Avaliação
                    Column {
                        Layout.preferredWidth: 0
                        Layout.fillWidth: true
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: row.modelData.turma + "  ·  " + row.modelData.tipo + " de " + au.subjectName(row.modelData.materia)
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: au.dateOf(row.modelData.data).toLocaleDateString(Qt.locale("pt_BR"), "dddd, dd/MM")
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11
                        }
                    }
                    // Horário do aulão (clique troca de opção)
                    Rectangle {
                        Layout.preferredWidth: slT.implicitWidth + 28
                        implicitHeight: 34; radius: 17
                        color: row.done ? Qt.alpha("#30d158", 0.18) : slA.containsMouse && row.nOpts > 1 ? ShellState.s3 : ShellState.s1
                        border.width: row.done ? 1 : 0; border.color: "#30d158"
                        Text {
                            id: slT
                            anchors.centerIn: parent
                            text: !row.opt ? (au.suggesting ? I18n.t("procurando…") : I18n.t("sem horário livre"))
                                : (row.done ? "󰄬  " : row.nOpts > 1 ? "󰑐  " : "") + au.slotText(row.opt) + (row.opt.feriado ? "  · " + I18n.t("feriado") : "")
                            color: row.done ? "#30d158" : row.opt ? ShellState.fg : ShellState.textFaint
                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                        }
                        MouseArea { id: slA; anchors.fill: parent; hoverEnabled: true; enabled: !row.done; cursorShape: row.nOpts > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: au.cycle(row.modelData) }
                    }
                    ABtn { text: "󰃭"; enabled: !!row.opt; tip: I18n.t("Criar na agenda"); onClicked: au.addToCalendar(row.modelData) }
                    ABtn { text: "󰋩"; enabled: !!row.opt; tip: I18n.t("Gerar cartaz"); onClicked: au.makePoster(row.modelData) }
                    ABtn { visible: row.done; text: "󰕌"; tip: I18n.t("Desfazer"); onClicked: au.undo(row.modelData) }
                }
            }
            Text {
                anchors.centerIn: parent
                visible: parent.count === 0 && au.store.exams.length > 0
                text: I18n.t("Nenhuma avaliação futura nas matérias escolhidas")
                color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 13
            }
        }
    }

    component ABtn: Rectangle {
        id: b
        property string text
        property string tip: ""
        property bool primary: false
        signal clicked()
        implicitWidth: bT.implicitWidth + 26; implicitHeight: 34; radius: 17
        opacity: enabled ? 1 : 0.4
        color: primary ? (bA.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent) : (bA.containsMouse ? ShellState.s4 : ShellState.s2)
        Text { id: bT; anchors.centerIn: parent; text: b.text; color: b.primary ? ShellState.onAccent : ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; font.bold: true }
        MouseArea { id: bA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
        Rectangle {
            visible: bA.containsMouse && b.tip !== ""
            anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.top; anchors.bottomMargin: 6
            width: tipT.implicitWidth + 16; height: 24; radius: 12; color: ShellState.s3; z: 5
            Text { id: tipT; anchors.centerIn: parent; text: b.tip; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 11 }
        }
    }
}
