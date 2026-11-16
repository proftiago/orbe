// Página Fontes: fonte da interface (barra, menus, este app, apps GTK e
// rofi), fonte do terminal (kitty e o padrão monoespaçado do GTK) e instalar
// famílias do Google Fonts. Cada fonte da lista aparece escrita nela mesma.
import QtQuick
import QtQuick.Layouts
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var info: ({ all: [], mono: [], ui: "", uiSize: 11, mono_current: "", monoSize: 11 })
    property string openList: ""        // "ui" | "mono" | ""
    property string filter: ""
    property string installName: ""
    function reload() { job.start(["fonts"], r => { if (r) page.info = r }) }
    Component.onCompleted: reload()
    Job { id: job; app: page.app }
    Job { id: setJob; app: page.app }
    Job { id: installJob; app: page.app }

    readonly property string sample: I18n.t("O rápido cão marrom pula sobre a raposa preguiçosa — 0123456789")

    function setUi(family, size) {
        ShellState.setUiFont(family)                       // barra, menus e este app: na hora
        page.info = Object.assign({}, page.info, { ui: family, uiSize: size })
        setJob.start(["font-set", "ui", family, String(size)])   // GTK e rofi
    }
    function setMono(family, size) {
        page.info = Object.assign({}, page.info, { mono_current: family, monoSize: size })
        setJob.start(["font-set", "mono", family, String(size)])
    }

    // Lista com busca; cada item escrito na própria fonte
    component FontList: ColumnLayout {
        id: fl
        property string which
        property var fonts: []
        property string current
        signal chosen(string family)
        visible: page.openList === which
        Layout.fillWidth: true
        spacing: 6
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 38; radius: 19; color: ShellState.s0
            Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
            TextInput {
                anchors.fill: parent; anchors.leftMargin: 38; anchors.rightMargin: 14
                verticalAlignment: TextInput.AlignVCenter
                color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; clip: true
                onTextChanged: page.filter = text.toLowerCase()
                onVisibleChanged: if (visible) { text = ""; forceActiveFocus() }
                Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: fl.fonts.length + I18n.t(" fontes — buscar"); color: ShellState.textFaint; font: parent.font }
            }
        }
        ListView {
            Layout.fillWidth: true
            Layout.preferredHeight: 260
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: fl.fonts.filter(f => !page.filter || f.toLowerCase().includes(page.filter))
            delegate: Rectangle {
                required property string modelData
                width: ListView.view.width; height: 40; radius: ShellState.rSm
                color: fArea.containsMouse ? ShellState.s2 : "transparent"
                Text {
                    x: 14; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 28; elide: Text.ElideRight
                    text: parent.modelData
                    color: parent.modelData === fl.current ? ShellState.accent : ShellState.fg
                    font.family: parent.modelData; font.pixelSize: 16
                }
                MouseArea {
                    id: fArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { fl.chosen(parent.modelData); page.openList = "" }
                }
            }
        }
    }

    component PickerRow: RowLayout {
        id: pr
        property string label
        property string value
        property string which
        Layout.fillWidth: true
        Text { Layout.fillWidth: true; text: pr.label; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
        Text {
            text: pr.value + "  󰅀"
            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: page.openList = page.openList === pr.which ? "" : pr.which }
        }
    }

    component SizeChips: Row {
        id: sc
        property var sizes
        property real current
        signal chosen(real size)
        spacing: 6
        Repeater {
            model: sc.sizes
            Rectangle {
                required property real modelData
                readonly property bool sel: Math.abs(modelData - sc.current) < 0.01
                width: 44; height: 32; radius: 16
                color: sel ? ShellState.accent : szArea.containsMouse ? ShellState.s3 : ShellState.s2
                Text { anchors.centerIn: parent; text: parent.modelData; color: parent.sel ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12 }
                MouseArea { id: szArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sc.chosen(parent.modelData) }
            }
        }
    }

    // ---- Interface ----
    Card {
        title: "Interface"
        Text {
            Layout.fillWidth: true
            text: page.sample
            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 16
            wrapMode: Text.Wrap
        }
        Text { text: I18n.t("Barra, menus, este app, apps GTK e rofi"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
        PickerRow { label: I18n.t("Fonte"); value: ShellState.uiFont; which: "ui" }
        FontList { which: "ui"; fonts: page.info.all; current: ShellState.uiFont; onChosen: f => page.setUi(f, page.info.uiSize) }
        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: I18n.t("Tamanho nos apps"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
            SizeChips { sizes: [9, 10, 11, 12, 13, 14]; current: page.info.uiSize; onChosen: s => page.setUi(ShellState.uiFont, s) }
        }
    }

    // ---- Terminal ----
    Card {
        title: "Terminal"
        Text {
            Layout.fillWidth: true
            text: "$ ls -la ~/.config  →  0O 1lI {}[]() == != <= >="
            color: ShellState.fg; font.family: page.info.mono_current || "monospace"; font.pixelSize: 13
            wrapMode: Text.Wrap
        }
        Text { text: I18n.t("kitty (os terminais abertos mudam na hora) e apps GTK"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: ShellState.s2 }
        PickerRow { label: I18n.t("Fonte"); value: page.info.mono_current; which: "mono" }
        FontList { which: "mono"; fonts: page.info.mono; current: page.info.mono_current; onChosen: f => page.setMono(f, page.info.monoSize) }
        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: I18n.t("Tamanho"); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
            SizeChips { sizes: [9, 10, 11, 12, 13, 14, 16]; current: page.info.monoSize; onChosen: s => page.setMono(page.info.mono_current, s) }
        }
    }

    // ---- Instalar ----
    Card {
        title: I18n.t("Instalar do Google Fonts")
        Text {
            Layout.fillWidth: true
            text: I18n.t("Digite o nome de uma família (ex.: Inter, Poppins, Nunito, Fira Code, JetBrains Mono)")
            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
            wrapMode: Text.Wrap
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 40; radius: 20; color: ShellState.s0
                TextInput {
                    id: nameInput
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                    verticalAlignment: TextInput.AlignVCenter
                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; clip: true
                    onAccepted: install()
                    Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Nome da fonte"); color: ShellState.textFaint; font: parent.font }
                }
            }
            PillButton {
                primary: true
                icon: "󰇚"
                label: I18n.t("Instalar")
                busy: installJob.running
                enabled: nameInput.text.trim() !== ""
                onActivated: install()
            }
        }
    }
    function install() {
        const n = nameInput.text.trim()
        if (!n) return
        installJob.start(["font-install", n], r => {
            page.app.showToast("“" + (r?.family ?? n) + I18n.t("” instalada — já está na lista"))
            nameInput.text = ""
            page.reload()
        })
    }
}
