// Página Impressoras (estilo Windows): as instaladas com estado, tintas e fila;
// "Adicionar impressora" procura na rede e no USB e instala com um clique (sem
// driver quando a impressora aceita); pelo endereço IP; escolher o driver à mão
// para as antigas. Tudo pelo hypr/scripts/orbe-print (CUPS).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/orbe-print"
    property var printers: []
    property bool loaded: false
    property bool adding: false          // painel "Adicionar impressora" aberto
    property var found: []
    property bool searching: false
    property string installing: ""       // uri sendo instalada
    property var driverFor: null         // impressora encontrada que precisa de driver escolhido
    property var driverList: []
    property string ip: ""

    function run(args, cb) {
        const p = runner.createObject(page, { args: args, cb: cb ?? null })
        p.running = true
    }
    Component {
        id: runner
        Process {
            id: pr
            property var args: []
            property var cb: null
            command: [page.script].concat(args)
            stdout: StdioCollector { id: o }
            stderr: StdioCollector { id: e }
            onExited: code => {
                if (code === 0) { if (pr.cb) pr.cb(o.text) }
                else page.app.showToast(e.text.trim().split("\n").pop() || I18n.t("Não deu certo"))
                if (pr.cb === null || code !== 0) page.installing = ""
                pr.destroy()
            }
        }
    }
    function reload() { run(["list"], t => { try { page.printers = JSON.parse(t).printers } catch (x) {} ; page.loaded = true }) }
    function search() {
        searching = true; found = []
        run(["discover"], t => { try { page.found = JSON.parse(t) } catch (x) {} ; page.searching = false })
    }
    function install(d, ppd) {
        installing = d.uri
        run(["add", d.uri, d.model].concat(ppd ? [ppd] : []), t => {
            page.installing = ""; page.adding = false; page.driverFor = null
            page.app.showToast(I18n.t("Impressora instalada"))
            page.reload()
        })
    }
    Component.onCompleted: {
        reload()
        if (app.pageAction === "add") { app.pageAction = ""; adding = true; search() }
    }
    Connections {
        target: page.app
        function onPageActionChanged() { if (page.app.pageAction === "add") { page.app.pageAction = ""; page.adding = true; page.search() } }
    }
    Timer { interval: 5000; running: page.loaded && !page.adding; repeat: true; onTriggered: page.reload() }

    function stateText(p) {
        if (!p.accepting || p.state === "stopped") return I18n.t("Parada")
        if (p.reasons.some(r => /media-empty|media-needed/.test(r))) return I18n.t("Sem papel")
        if (p.reasons.some(r => /marker-supply-low|toner-low/.test(r))) return I18n.t("Tinta acabando")
        if (p.reasons.some(r => /offline|timed-out|connecting/.test(r))) return I18n.t("Desligada ou fora da rede")
        if (p.state === "processing") return I18n.t("Imprimindo")
        return I18n.t("Pronta")
    }
    function stateColor(p) {
        const t = stateText(p)
        return t === I18n.t("Pronta") ? "#30d158" : t === I18n.t("Imprimindo") ? ShellState.accent : "#ff9f0a"
    }

    // ---------- Instaladas ----------
    Card {
        title: I18n.t("Suas impressoras")
        Text {
            visible: page.loaded && page.printers.length === 0
            text: I18n.t("Nenhuma impressora instalada")
            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 14
        }
        Repeater {
            model: page.printers
            ColumnLayout {
                id: pc
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 10
                Rectangle { visible: pc.index > 0; Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14
                    Text { text: pc.modelData.kind === "pdf" ? "󰈦" : "󰐪"; color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 30 }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        spacing: 2
                        RowLayout {
                            spacing: 8
                            Text { text: pc.modelData.info; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 15; font.bold: true }
                            Rectangle {
                                visible: pc.modelData.default
                                implicitWidth: dT.implicitWidth + 16; implicitHeight: 20; radius: 10
                                color: Qt.rgba(ShellState.accent.r, ShellState.accent.g, ShellState.accent.b, 0.22)
                                Text { id: dT; anchors.centerIn: parent; text: I18n.t("Padrão"); color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 11; font.bold: true }
                            }
                        }
                        RowLayout {
                            spacing: 6
                            Rectangle { implicitWidth: 8; implicitHeight: 8; radius: 4; color: page.stateColor(pc.modelData) }
                            Text {
                                text: page.stateText(pc.modelData) + "  ·  " + (pc.modelData.kind === "usb" ? "USB" : pc.modelData.kind === "pdf" ? "PDF" : I18n.t("Rede"))
                                      + (pc.modelData.jobs.length ? "  ·  " + pc.modelData.jobs.length + " " + I18n.t("na fila") : "")
                                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                        }
                    }
                }
                // Tintas
                RowLayout {
                    visible: pc.modelData.inks.length > 0
                    Layout.fillWidth: true
                    spacing: 12
                    Repeater {
                        model: pc.modelData.inks
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 4
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 8; radius: 4
                                color: ShellState.s4
                                Rectangle { width: parent.width * Math.max(0.03, parent.parent.modelData.level / 100); height: parent.height; radius: 4; color: parent.parent.modelData.color }
                            }
                            Text {
                                text: parent.modelData.name.replace(/\s*(ink|toner|cartridge)\s*/i, "") + " " + parent.modelData.level + "%"
                                color: parent.modelData.level <= 15 ? ShellState.orange : ShellState.textFaint
                                font.family: ShellState.uiFont; font.pixelSize: 11
                            }
                        }
                    }
                }
                // Fila
                Repeater {
                    model: pc.modelData.jobs
                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8
                        Text { text: "󰈙"; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: parent.modelData.title; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                        Text { text: parent.modelData.rank === "active" ? I18n.t("imprimindo") : I18n.t("aguardando"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
                        PillButton { label: I18n.t("Cancelar"); onActivated: page.run(["cancel", pc.modelData.name, String(parent.modelData.id)], () => page.reload()) }
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    spacing: 8
                    PillButton { visible: pc.modelData.kind !== "pdf"; label: I18n.t("Digitalizar"); icon: "󰚫"; onActivated: Quickshell.execDetached(["qs", "ipc", "call", "scan", "toggle"]) }
                    PillButton { label: I18n.t("Página de teste"); icon: "󰐪"; onActivated: page.run(["test", pc.modelData.name], () => { page.app.showToast(I18n.t("Página de teste enviada")); page.reload() }) }
                    PillButton { visible: !pc.modelData.default; label: I18n.t("Tornar padrão"); icon: "󰓎"; onActivated: page.run(["default", pc.modelData.name], () => page.reload()) }
                    PillButton { visible: !pc.modelData.accepting || pc.modelData.state === "stopped"; label: I18n.t("Retomar"); icon: "󰐊"; primary: true; onActivated: page.run(["resume", pc.modelData.name], () => page.reload()) }
                    PillButton { visible: pc.modelData.jobs.length > 1; label: I18n.t("Cancelar tudo"); onActivated: page.run(["cancel", pc.modelData.name, "all"], () => page.reload()) }
                    PillButton { label: I18n.t("Remover"); icon: "󰆴"; danger: true; onActivated: page.run(["remove", pc.modelData.name], () => { page.app.showToast(I18n.t("Impressora removida")); page.reload() }) }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            PillButton { visible: !page.adding; label: I18n.t("Adicionar impressora"); icon: "󰐕"; primary: true; onActivated: { page.adding = true; page.search() } }
        }
    }

    // ---------- Adicionar ----------
    Card {
        visible: page.adding
        title: I18n.t("Adicionar impressora")
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                text: page.searching ? I18n.t("Procurando na rede e no USB…") : page.found.length ? I18n.t("Encontradas") : I18n.t("Nenhuma impressora encontrada. Ela está ligada e no mesmo Wi-Fi?")
                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                wrapMode: Text.WordWrap
            }
            PillButton { label: I18n.t("Procurar de novo"); icon: "󰑓"; enabled: !page.searching; onActivated: page.search() }
            PillButton { label: I18n.t("Fechar"); onActivated: { page.adding = false; page.driverFor = null } }
        }
        Repeater {
            model: page.found
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 14
                Text { text: modelData.kind === "usb" ? "󰗮" : "󰖩"; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 22 }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    spacing: 1
                    Text { Layout.fillWidth: true; elide: Text.ElideRight; text: parent.parent.modelData.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        readonly property var d: parent.parent.modelData
                        text: [d.kind === "usb" ? "USB" : I18n.t("Rede") + (d.address ? " · " + d.address : ""),
                               d.driverless ? I18n.t("sem driver") : I18n.t("precisa de driver"),
                               d.color ? I18n.t("colorida") : "", d.duplex ? I18n.t("frente e verso") : "", d.scan ? I18n.t("com scanner") : ""]
                              .filter(x => x).join("  ·  ")
                        color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
                    }
                }
                Text { visible: parent.modelData.added; text: I18n.t("Já instalada"); color: ShellState.green; font.family: ShellState.uiFont; font.pixelSize: 12 }
                PillButton {
                    visible: !parent.modelData.added
                    label: page.installing === parent.modelData.uri ? I18n.t("Instalando…") : I18n.t("Instalar")
                    primary: true
                    enabled: page.installing === ""
                    onActivated: page.install(parent.modelData)
                }
                PillButton {
                    visible: !parent.modelData.added && !parent.modelData.driverless
                    label: I18n.t("Escolher driver")
                    onActivated: { page.driverFor = parent.modelData; page.driverList = []; page.run(["drivers", parent.modelData.model.split(" ").slice(0, 2).join(" ")], t => { try { page.driverList = JSON.parse(t) } catch (x) {} }) }
                }
            }
        }
        // Driver à mão (impressoras antigas)
        ColumnLayout {
            visible: page.driverFor !== null
            Layout.fillWidth: true
            spacing: 6
            Text { text: I18n.t("Drivers para") + " " + (page.driverFor?.model ?? ""); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true }
            Repeater {
                model: page.driverList
                Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 36; radius: 12
                    color: dA.containsMouse ? ShellState.s3 : "#1a1a1a"
                    Text { x: 12; width: parent.width - 24; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: parent.modelData.desc; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
                    MouseArea { id: dA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.install(page.driverFor, parent.modelData.ppd) }
                }
            }
            Text { visible: page.driverList.length === 0; text: I18n.t("Procurando drivers…"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
        // Pelo endereço
        Text { text: I18n.t("Não apareceu? Adicione pelo endereço IP da impressora (aparece no visor ou na página de configuração dela)"); Layout.fillWidth: true; Layout.preferredWidth: 0; wrapMode: Text.WordWrap; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12 }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                implicitHeight: 38; radius: 19; color: ShellState.s2
                TextInput {
                    id: ipIn
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                    verticalAlignment: TextInput.AlignVCenter
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14
                    onTextChanged: page.ip = text
                    onAccepted: ipBtn.activated()
                    Text { anchors.verticalCenter: parent.verticalCenter; visible: !ipIn.text; text: "192.168.1.20"; color: ShellState.textFaint; font: ipIn.font }
                }
            }
            PillButton {
                id: ipBtn
                label: page.installing === "ip" ? I18n.t("Instalando…") : I18n.t("Adicionar")
                enabled: page.ip.trim() !== "" && page.installing === ""
                onActivated: {
                    page.installing = "ip"
                    page.run(["add-ip", page.ip.trim()], () => { page.installing = ""; page.adding = false; page.app.showToast(I18n.t("Impressora instalada")); page.reload() })
                }
            }
        }
    }
}
