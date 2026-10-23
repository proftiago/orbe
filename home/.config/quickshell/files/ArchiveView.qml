// Conteúdo de um compactado (.zip, .rar, .7z, .tar.gz…) sem extrair: navega
// pelas pastas dele, abre um arquivo (extrai só ele numa pasta temporária),
// extrai o que estiver selecionado ou tudo, aqui ou em outra pasta. Pede a
// senha quando o compactado é protegido. Esc ou clique fora fecha.
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

Item {
    id: av
    property var fm
    readonly property string path: fm.archivePath
    visible: path !== ""
    z: 86

    property var entries: []
    property bool loading: false
    property string error: ""
    property bool askPassword: false
    property string password: ""
    property string cwd: ""                  // pasta dentro do compactado ("" = raiz)
    property var sel: ({})                   // caminhos selecionados

    onPathChanged: if (path) { entries = []; error = ""; cwd = ""; sel = {}; password = ""; askPassword = fm.archiveAskPassword; load(); focusTimer.restart() }
    onVisibleChanged: if (visible) focusTimer.restart()
    Timer { id: focusTimer; interval: 50; onTriggered: askPassword ? passIn.forceActiveFocus() : keys.forceActiveFocus() }

    function load() {
        loading = true
        fm.request("archive_list", Object.assign({ path: path }, password ? { password: password } : {}), r => {
            loading = false; entries = r.entries; error = ""
            if (password) askPassword = false       // senha errada aparece ao extrair (e pede de novo)
            if (r.encrypted && !password) { askPassword = true; focusTimer.restart() }
        }, err => {
            loading = false
            if (err === "PASSWORD") { askPassword = true; error = password ? I18n.t("Senha errada") : "" }
            else error = err
        })
    }
    function parentOf(p) { const i = p.lastIndexOf("/"); return i < 0 ? "" : p.slice(0, i) }
    function nameOf(p) { return p.slice(p.lastIndexOf("/") + 1) }
    readonly property var shown: entries.filter(e => parentOf(e.path) === cwd)
                                        .sort((a, b) => (b.dir - a.dir) || nameOf(a.path).localeCompare(nameOf(b.path)))
    readonly property var selList: Object.keys(sel).filter(k => sel[k])
    readonly property real totalSize: entries.reduce((s, e) => s + (e.size || 0), 0)
    function human(n) {
        if (n < 1024) return n + " B"
        const u = ["KB", "MB", "GB", "TB"]; let i = -1
        do { n /= 1024; i++ } while (n >= 1024 && i < u.length - 1)
        return n.toLocaleString(Qt.locale(), "f", n < 10 ? 1 : 0) + " " + u[i]
    }
    function toggle(p, multi) {
        const s = multi ? Object.assign({}, sel) : {}
        s[p] = !(sel[p] && multi); sel = s
    }
    function openEntry(e) {
        if (e.dir) { cwd = e.path; sel = {}; return }
        fm.showToast(I18n.t("Abrindo ") + nameOf(e.path) + "…")
        fm.request("archive_open", Object.assign({ path: path, member: e.path }, password ? { password: password } : {}), () => {},
                   err => { if (err === "PASSWORD") { askPassword = true; passIn.forceActiveFocus() } else fm.showToast(err) })
    }
    function extractArgs(members) {
        const a = {}
        if (password) a.password = password
        if (members && members.length) { a.members = members; a.dest = path.slice(0, path.lastIndexOf("/")) }
        return a
    }
    function extractHere(members) { fm.extract(path, extractArgs(members)); fm.closeArchive() }
    function extractTo(members) { const a = extractArgs(members); delete a.dest; fm.extractTo(path, a); fm.closeArchive() }

    Rectangle { anchors.fill: parent; color: ShellState.bg; opacity: 0.6 }
    MouseArea { anchors.fill: parent; onClicked: av.fm.closeArchive() }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 760)
        height: Math.min(parent.height - 40, 620)
        radius: ShellState.rXl
        color: ShellState.s1
        border.width: 1; border.color: ShellState.s3
        MouseArea { anchors.fill: parent }        // não fecha ao clicar dentro

        Item {
            id: keys
            focus: true
            Keys.onEscapePressed: av.cwd ? (av.cwd = av.parentOf(av.cwd)) : av.fm.closeArchive()
            Keys.onReturnPressed: { const e = av.shown.find(x => av.sel[x.path]); if (e) av.openEntry(e) }
            Keys.onPressed: e => { if (e.key === Qt.Key_Backspace && av.cwd) { av.cwd = av.parentOf(av.cwd); e.accepted = true }
                                   else if (e.key === Qt.Key_A && (e.modifiers & Qt.ControlModifier)) { const s = {}; av.shown.forEach(x => s[x.path] = true); av.sel = s; e.accepted = true } }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            // Título
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Text { text: "󰗄"; color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 26 }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text { Layout.fillWidth: true; elide: Text.ElideMiddle; text: av.nameOf(av.path); color: ShellState.fg; font.family: av.fm.font; font.pixelSize: 17; font.bold: true }
                    Text {
                        text: av.loading ? I18n.t("Lendo…") : av.entries.filter(e => !e.dir).length + " " + I18n.t("arquivos") + "  ·  " + av.human(av.totalSize) + (av.password ? "  ·  󰌾" : "")
                        color: ShellState.textDim; font.family: av.fm.font; font.pixelSize: 12
                    }
                }
                Rectangle {
                    implicitWidth: 34; implicitHeight: 34; radius: 17
                    color: xA.containsMouse ? ShellState.s3 : ShellState.s2
                    Text { anchors.centerIn: parent; text: "󰅖"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
                    MouseArea { id: xA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: av.fm.closeArchive() }
                }
            }

            // Senha
            RowLayout {
                visible: av.askPassword
                Layout.fillWidth: true
                spacing: 8
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 42; radius: 21
                    color: ShellState.s0
                    border.width: 1; border.color: av.error ? ShellState.red : passIn.activeFocus ? ShellState.accent : ShellState.s3
                    Text { x: 16; anchors.verticalCenter: parent.verticalCenter; text: "󰌾"; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
                    TextInput {
                        id: passIn
                        anchors.fill: parent; anchors.leftMargin: 42; anchors.rightMargin: 16
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        color: ShellState.fg; font.family: av.fm.font; font.pixelSize: 14; clip: true
                        onAccepted: { av.password = text; av.load() }
                        Keys.onEscapePressed: av.fm.closeArchive()
                        Text { anchors.verticalCenter: parent.verticalCenter; visible: !passIn.text; text: I18n.t("Este compactado tem senha"); color: ShellState.textFaint; font: passIn.font }
                    }
                }
                Rectangle {
                    implicitWidth: okT.implicitWidth + 30; implicitHeight: 42; radius: 21
                    color: okA.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent
                    Text { id: okT; anchors.centerIn: parent; text: I18n.t("Abrir"); color: ShellState.onAccent; font.family: av.fm.font; font.pixelSize: 13; font.bold: true }
                    MouseArea { id: okA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { av.password = passIn.text; av.load() } }
                }
            }
            Text { visible: av.error !== ""; text: av.error; color: ShellState.red; font.family: av.fm.font; font.pixelSize: 12 }

            // Caminho dentro do compactado
            Flow {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: [""].concat(av.cwd ? av.cwd.split("/").map((p, i, a) => a.slice(0, i + 1).join("/")) : [])
                    Rectangle {
                        required property string modelData
                        required property int index
                        readonly property bool last: modelData === av.cwd
                        width: crT.implicitWidth + 20; height: 28; radius: 14
                        color: last ? ShellState.s3 : crA.containsMouse ? ShellState.s2 : "transparent"
                        Text { id: crT; anchors.centerIn: parent; text: (index > 0 ? "› " : "󰗄 ") + (parent.modelData ? av.nameOf(parent.modelData) : av.nameOf(av.path)); color: ShellState.fg; font.family: av.fm.font; font.pixelSize: 12; font.bold: parent.last }
                        MouseArea { id: crA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { av.cwd = parent.modelData; av.sel = {} } }
                    }
                }
            }

            // Lista
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: ShellState.rLg
                color: ShellState.s0
                ListView {
                    id: list
                    anchors.fill: parent; anchors.margins: 6
                    clip: true
                    model: av.shown
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        readonly property bool on: !!av.sel[modelData.path]
                        width: ListView.view.width
                        height: 38; radius: ShellState.rSm
                        color: on ? Qt.alpha(ShellState.accent, 0.22) : rA.containsMouse ? ShellState.s2 : "transparent"
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 12
                            spacing: 10
                            Image {
                                Layout.preferredWidth: 22; Layout.preferredHeight: 22
                                source: ShellState.icon(row.modelData.dir ? "folder" : "text-x-generic", "text-x-generic")
                                sourceSize: Qt.size(44, 44)
                            }
                            Text { Layout.fillWidth: true; elide: Text.ElideMiddle; text: av.nameOf(row.modelData.path); color: ShellState.fg; font.family: av.fm.font; font.pixelSize: 13 }
                            Text { text: row.modelData.dir ? "" : av.human(row.modelData.size); color: ShellState.textDim; font.family: av.fm.font; font.pixelSize: 12 }
                        }
                        MouseArea {
                            id: rA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: m => { av.toggle(row.modelData.path, m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)); keys.forceActiveFocus() }
                            onDoubleClicked: av.openEntry(row.modelData)
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: list.count === 0 && !av.loading && !av.askPassword
                        text: av.error ? "" : I18n.t("Pasta vazia")
                        color: ShellState.textFaint; font.family: av.fm.font; font.pixelSize: 13
                    }
                }
            }

            // Ações
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: av.selList.length ? av.selList.length + " " + I18n.t("selecionado(s)") : I18n.t("Duplo clique abre · Ctrl+clique seleciona vários")
                    color: ShellState.textFaint; font.family: av.fm.font; font.pixelSize: 12
                }
                Act { label: I18n.t("Extrair para…"); onClicked: av.extractTo(av.selList) }
                Act {
                    primary: true
                    label: av.selList.length ? I18n.t("Extrair selecionados") : I18n.t("Extrair tudo aqui")
                    onClicked: av.extractHere(av.selList)
                }
            }
        }
    }

    component Act: Rectangle {
        id: b
        property string label
        property bool primary: false
        signal clicked()
        enabled: !av.askPassword || av.password !== ""
        opacity: enabled ? 1 : 0.4
        implicitWidth: aT.implicitWidth + 30; implicitHeight: 38; radius: 19
        color: primary ? (aA.containsMouse ? Qt.darker(ShellState.accent, 1.1) : ShellState.accent) : (aA.containsMouse ? ShellState.s4 : ShellState.s2)
        Text { id: aT; anchors.centerIn: parent; text: b.label; color: b.primary ? ShellState.onAccent : ShellState.fg; font.family: av.fm.font; font.pixelSize: 13; font.bold: true }
        MouseArea { id: aA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
}
