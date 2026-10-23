// Página Idioma e região: idioma do sistema e formatos regionais (data,
// números, moeda), com prévia dos formatos. Aplicar pede a senha (gera o
// idioma se preciso) e vale depois de sair e entrar de novo.
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var info: ({ lang: "", formats: "", locales: [] })
    property string lang: ""
    property string formats: ""
    property string openList: ""         // "lang" | "formats" | ""
    property string filter: ""
    property bool applied: false
    function reload() { job.start(["locale-info"], r => { if (r) { page.info = r; page.lang = r.lang; page.formats = r.formats } }) }
    Component.onCompleted: reload()
    Job { id: job; app: page.app }
    Job { id: setJob; app: page.app }

    readonly property bool dirty: lang !== info.lang || formats !== info.formats
    function nameOf(id) { return (info.locales.find(l => l.id === id)?.name) ?? id }
    readonly property var loc: Qt.locale((formats || "pt_BR").replace(".UTF-8", ""))

    component Picker: ColumnLayout {
        id: pk
        property string label
        property string which
        property string value
        Layout.fillWidth: true
        spacing: 8
        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: pk.label; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
            Text {
                text: page.nameOf(pk.value) + "  󰅀"
                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: { page.openList = page.openList === pk.which ? "" : pk.which; page.filter = "" } }
            }
        }
        ColumnLayout {
            visible: page.openList === pk.which
            Layout.fillWidth: true
            spacing: 6
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 38; radius: 19; color: ShellState.s0
                TextInput {
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                    verticalAlignment: TextInput.AlignVCenter
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; clip: true
                    onTextChanged: page.filter = text.toLowerCase()
                    onVisibleChanged: if (visible) forceActiveFocus()
                    Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Buscar idioma"); color: ShellState.textFaint; font: parent.font }
                }
            }
            ListView {
                Layout.fillWidth: true
                Layout.preferredHeight: 220
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: page.info.locales.filter(l => !page.filter || (l.name + " " + l.id).toLowerCase().includes(page.filter))
                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width; height: 38; radius: ShellState.rSm
                    color: lArea.containsMouse ? ShellState.s2 : "transparent"
                    Text {
                        x: 12; anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData.name + "  "
                        color: parent.modelData.id === pk.value ? ShellState.accent : ShellState.fg
                        font.family: ShellState.uiFont; font.pixelSize: 13
                    }
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData.id.replace(".UTF-8", "") + (parent.modelData.generated ? "" : I18n.t(" · será instalado"))
                        color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11
                    }
                    MouseArea {
                        id: lArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { page[pk.which] = parent.modelData.id; page.openList = "" }
                    }
                }
            }
        }
    }

    Card {
        title: I18n.t("Idioma")
        Picker { label: I18n.t("Idioma do sistema"); which: "lang"; value: page.lang }
        Text { text: I18n.t("Menus e mensagens dos apps"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
        Picker { label: I18n.t("Formatos regionais"); which: "formats"; value: page.formats }
        // Prévia dos formatos
        GridLayout {
            columns: 2; columnSpacing: 24; rowSpacing: 4
            Text { text: I18n.t("Data"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
            Text { text: new Date().toLocaleDateString(page.loc, Locale.LongFormat); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
            Text { text: I18n.t("Data curta"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
            Text { text: new Date().toLocaleDateString(page.loc, Locale.ShortFormat); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
            Text { text: I18n.t("Número"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
            Text { text: Number(1234567.89).toLocaleString(page.loc, "f", 2); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
            Text { text: I18n.t("Moeda"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
            Text { text: Number(1234.5).toLocaleCurrencyString(page.loc); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
        }
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                visible: page.applied
                text: I18n.t("Salvo. Saia e entre de novo para valer.")
                color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            Item { Layout.fillWidth: true; visible: !page.applied }
            PillButton {
                primary: true
                enabled: page.dirty
                busy: setJob.running
                label: I18n.t("Aplicar (pede a senha)")
                onActivated: setJob.start(["locale-set", page.lang, page.formats], () => { page.applied = true; page.reload(); I18n.setLang(page.lang.startsWith("pt") ? "pt" : "en") })
            }
        }
    }

    Card {
        title: I18n.t("Teclado")
        RowLayout {
            Text { text: "󰌌"; color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
            Text { Layout.fillWidth: true; text: I18n.t("Layout e variação do teclado"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
            PillButton { label: I18n.t("Abrir"); onActivated: page.app.page = "input" }
        }
    }
}
