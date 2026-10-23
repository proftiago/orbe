// Diálogos do app Arquivos: renomear, compactar, abrir com, propriedades e
// apagar definitivamente. Aparecem num cartão por cima; Esc fecha.
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

Item {
    id: dl
    property var fm
    visible: fm.dialog !== ""
    z: 85
    readonly property var d: fm.dialogData

    Rectangle { anchors.fill: parent; color: ShellState.bg; opacity: 0.6 }
    MouseArea { anchors.fill: parent; onClicked: dl.fm.closeDialog() }

    component Btn: Rectangle {
        id: b
        property string label
        property bool primary: false
        property bool danger: false
        signal activated()
        implicitWidth: bt.implicitWidth + 32; implicitHeight: 38; radius: 19
        color: danger ? (ba.containsMouse ? ShellState.red : ShellState.red)
             : primary ? (ba.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent)
             : (ba.containsMouse ? ShellState.s4 : ShellState.s2)
        Text { id: bt; anchors.centerIn: parent; text: b.label; color: b.danger ? ShellState.fg : b.primary ? ShellState.onAccent : ShellState.fg; font.family: dl.fm.font; font.pixelSize: 13; font.bold: true }
        MouseArea { id: ba; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.activated() }
    }
    component Field: Rectangle {
        property alias input: ti
        Layout.fillWidth: true
        implicitHeight: 42; radius: 21
        color: ShellState.s0
        border.width: 1; border.color: ti.activeFocus ? ShellState.accent : ShellState.s3
        TextInput {
            id: ti
            anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
            verticalAlignment: TextInput.AlignVCenter
            color: ShellState.fg; selectionColor: ShellState.accent; selectedTextColor: ShellState.onAccent
            font.family: dl.fm.font; font.pixelSize: 14; clip: true
            selectByMouse: true
            Keys.onEscapePressed: dl.fm.closeDialog()
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: 440
        height: body.implicitHeight + 44
        radius: 28
        color: ShellState.s1
        border.width: 1; border.color: ShellState.s2
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: body
            x: 22; y: 22
            width: parent.width - 44
            spacing: 14

            Text {
                text: ({ rename: I18n.t("Renomear"), compress: I18n.t("Compactar"), openwith: I18n.t("Abrir com"), info: I18n.t("Propriedades"),
                         delete: dl.d === "all" ? I18n.t("Esvaziar a lixeira?") : I18n.t("Apagar definitivamente?") })[dl.fm.dialog] ?? ""
                color: ShellState.fg; font.family: dl.fm.font; font.pixelSize: 18; font.bold: true
            }

            // ---- Renomear ----
            Field {
                id: renameField
                visible: dl.fm.dialog === "rename"
                input.onAccepted: { dl.fm.doRename(dl.d, input.text.trim()); dl.fm.closeDialog() }
            }
            // ---- Compactar ----
            Field {
                id: zipName
                visible: dl.fm.dialog === "compress"
                input.onAccepted: compressNow()
            }
            Row {
                visible: dl.fm.dialog === "compress"
                spacing: 6
                Repeater {
                    model: ["zip", "tar.gz", "7z"]
                    Rectangle {
                        required property string modelData
                        readonly property bool sel: dl.zipFmt === modelData
                        width: 72; height: 32; radius: 16
                        color: sel ? ShellState.accent : ShellState.s2
                        Text { anchors.centerIn: parent; text: "." + parent.modelData; color: parent.sel ? ShellState.onAccent : ShellState.fg; font.family: dl.fm.font; font.pixelSize: 12 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: dl.zipFmt = parent.modelData }
                    }
                }
            }
            Field {
                id: zipPass
                visible: dl.fm.dialog === "compress" && dl.zipFmt !== "tar.gz"
                input.echoMode: TextInput.Password
                input.onAccepted: compressNow()
                Text { anchors.verticalCenter: parent.verticalCenter; x: 16; visible: !zipPass.input.text; text: I18n.t("Senha (opcional)"); color: ShellState.textFaint; font.family: dl.fm.font; font.pixelSize: 14 }
            }
            // ---- Abrir com ----
            Text {
                visible: dl.fm.dialog === "openwith"
                Layout.fillWidth: true; elide: Text.ElideMiddle
                text: dl.fm.dialog === "openwith" ? dl.d.entry.name + "  ·  " + dl.d.desc : ""
                color: ShellState.textDim; font.family: dl.fm.font; font.pixelSize: 12
            }
            ListView {
                visible: dl.fm.dialog === "openwith"
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight, 300)
                clip: true
                model: dl.fm.dialog === "openwith" ? dl.d.apps : []
                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width; height: 44; radius: ShellState.rMd
                    color: aArea.containsMouse ? ShellState.s2 : "transparent"
                    Image {
                        id: aIcon
                        x: 10; anchors.verticalCenter: parent.verticalCenter
                        width: 28; height: 28
                        source: ShellState.icon(parent.modelData.icon[0] ?? "application-x-executable", "application-x-executable")
                        sourceSize: Qt.size(56, 56)
                    }
                    Text {
                        anchors.left: aIcon.right; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData.name + (parent.modelData.default ? I18n.t("  ·  padrão") : "")
                        color: ShellState.fg; font.family: dl.fm.font; font.pixelSize: 13
                    }
                    MouseArea {
                        id: aArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const app = parent.modelData.id, p = dl.d.entry.path
                            if (dl.always) dl.fm.request("set_default", { path: p, app: app })
                            dl.fm.request("open", { paths: [p], app: app })
                            dl.fm.closeDialog()
                        }
                    }
                }
            }
            Text {
                visible: dl.fm.dialog === "openwith" && (dl.d?.apps.length ?? 0) === 0
                text: I18n.t("Nenhum app instalado abre este tipo de arquivo")
                color: ShellState.textDim; font.family: dl.fm.font; font.pixelSize: 13
            }
            RowLayout {
                visible: dl.fm.dialog === "openwith"
                Rectangle {
                    implicitWidth: 22; implicitHeight: 22; radius: ShellState.rXs
                    color: dl.always ? ShellState.accent : "transparent"
                    border.width: 2; border.color: dl.always ? ShellState.accent : ShellState.textFaint
                    Text { anchors.centerIn: parent; visible: dl.always; text: "󰄬"; color: ShellState.onAccent; font.family: dl.fm.iconFont; font.pixelSize: 13 }
                    MouseArea { anchors.fill: parent; onClicked: dl.always = !dl.always }
                }
                Text { text: I18n.t("Usar sempre para este tipo de arquivo"); color: ShellState.fg; font.family: dl.fm.font; font.pixelSize: 13 }
            }
            // ---- Propriedades ----
            GridLayout {
                visible: dl.fm.dialog === "info"
                Layout.fillWidth: true
                columns: 2; columnSpacing: 16; rowSpacing: 8
                component K: Text { color: ShellState.textFaint; font.family: dl.fm.font; font.pixelSize: 13 }
                component V: Text { Layout.fillWidth: true; wrapMode: Text.WrapAnywhere; color: ShellState.fg; font.family: dl.fm.font; font.pixelSize: 13 }
                readonly property var one: dl.fm.dialog === "info" && dl.d.items.length === 1 ? dl.d.items[0] : null
                K { text: I18n.t("Nome") }
                V { text: parent.one ? parent.one.name : (dl.fm.dialog === "info" ? dl.d.items.length + I18n.t(" itens") : "") }
                K { text: I18n.t("Tipo"); visible: parent.one !== null }
                V { text: parent.one ? (parent.one.dir ? I18n.t("Pasta") : parent.one.desc) : ""; visible: parent.one !== null }
                K { text: I18n.t("Onde") }
                V { text: dl.fm.dialog === "info" ? dl.d.items[0].path.replace(/\/[^/]*$/, "").replace(dl.fm.home, "~") || "/" : "" }
                K { text: I18n.t("Tamanho") }
                V { text: dl.fm.dialog === "info" ? dl.fm.human(dl.d.size) + (dl.d.files ? "  (" + dl.d.files + " arquivos)" : "") : "" }
                K { text: I18n.t("Modificado"); visible: parent.one !== null }
                V { text: parent.one ? dl.fm.when(parent.one.mtime) : ""; visible: parent.one !== null }
                K { text: I18n.t("Permissões"); visible: (parent.one?.mode ?? "") !== "" }
                V { text: parent.one ? parent.one.mode + "  ·  " + parent.one.owner + (parent.one.writable ? "" : I18n.t("  ·  só leitura")) : ""; visible: (parent.one?.mode ?? "") !== "" }
            }
            // ---- Apagar de vez ----
            Text {
                visible: dl.fm.dialog === "delete"
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: dl.d === "all" ? I18n.t("Todos os itens da lixeira serão apagados. Não dá para desfazer.")
                    : Array.isArray(dl.d) ? (dl.d.length === 1 ? "“" + dl.d[0].name + "”" : dl.d.length + I18n.t(" itens")) + I18n.t(" serão apagados. Não dá para desfazer.") : ""
                color: ShellState.fgSoft; font.family: dl.fm.font; font.pixelSize: 13
            }

            // Botões
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                Item { Layout.fillWidth: true }
                Btn { label: dl.fm.dialog === "info" ? I18n.t("Fechar") : I18n.t("Cancelar"); onActivated: dl.fm.closeDialog() }
                Btn {
                    visible: dl.fm.dialog === "rename"
                    primary: true; label: I18n.t("Renomear")
                    onActivated: { dl.fm.doRename(dl.d, renameField.input.text.trim()); dl.fm.closeDialog() }
                }
                Btn { visible: dl.fm.dialog === "compress"; primary: true; label: I18n.t("Compactar"); onActivated: dl.compressNow() }
                Btn {
                    visible: dl.fm.dialog === "delete"
                    danger: true; label: I18n.t("Apagar")
                    onActivated: {
                        if (dl.d === "all") dl.fm.request("empty_trash", {}, () => dl.fm.showToast(I18n.t("Lixeira esvaziada")))
                        else dl.fm.request("delete", { uris: dl.d.map(e => e.uri) }, () => dl.fm.showToast(I18n.t("Apagado")))
                        dl.fm.closeDialog()
                    }
                }
            }
        }
    }

    property string zipFmt: "zip"
    property bool always: false
    function compressNow() {
        const n = zipName.input.text.trim()
        if (!n) return
        const pw = zipFmt !== "tar.gz" ? zipPass.input.text : ""
        fm.request("compress", Object.assign({ paths: d, name: n, fmt: zipFmt }, pw ? { password: pw } : {}))
        zipPass.input.text = ""
        fm.closeDialog()
    }

    // Preenche o campo ao abrir
    Connections {
        target: dl.fm
        function onDialogChanged() {
            dl.always = false
            if (dl.fm.dialog === "rename") {
                const n = dl.d.name
                renameField.input.text = n
                renameField.input.forceActiveFocus()
                // Seleciona o nome sem a extensão (como no macOS)
                const dot = dl.d.dir ? -1 : n.lastIndexOf(".")
                renameField.input.select(0, dot > 0 ? dot : n.length)
            } else if (dl.fm.dialog === "compress") {
                const list = dl.d
                zipName.input.text = list.length === 1 ? list[0].split("/").pop().replace(/\.[^.]+$/, "") : I18n.t("Arquivos")
                zipName.input.forceActiveFocus()
                zipName.input.selectAll()
            }
        }
    }
}
