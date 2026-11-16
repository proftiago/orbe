// Página Apps: todos os apps do lançador, com busca. Clique num app para
// ver o pacote e desinstalar: primeiro mostra o que sai junto e o espaço
// liberado; só depois de confirmar o sistema pede a senha (pkexec). Partes do
// sistema (Hyprland, Quickshell, kernel...) não podem ser removidas por aqui.
// Web apps e atalhos do usuário são só apagados.
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 16

    property var list: []
    property string filter: ""
    property string openId: ""
    property var preview: null           // resultado do app-preview do aberto
    property bool removing: false

    function reload() { listJob.start(["apps"], r => { if (r) page.list = r }) }
    Component.onCompleted: reload()
    Job { id: listJob; app: page.app }
    Job { id: actJob; app: page.app; onEnded: page.removing = false }

    function plain(t) { return (t ?? "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase() }
    // Os escondidos da busca vão para o fim, apagados
    readonly property var shown: list.filter(a => !filter || plain(a.name + " " + a.package + " " + a.comment).includes(plain(filter)))
                                     .sort((x, y) => (x.hidden ? 1 : 0) - (y.hidden ? 1 : 0))
    function setHidden(a, h) {
        actJob.start([h ? "app-hide" : "app-show", a.id], () => {
            page.app.showToast(a.name + (h ? I18n.t(" escondido da busca") : I18n.t(" de volta na busca")))
            delayReload.restart()
        })
    }

    function toggle(a) {
        preview = null
        openId = openId === a.id ? "" : a.id
    }
    function askRemove(a) {
        if (a.kind === "webapp") { removeWebApp(a); return }
        if (a.kind === "user") { actJob.start(["shortcut-remove", a.file], () => { page.app.showToast(a.name + I18n.t(" removido")); page.openId = ""; page.reload() }); return }
        actJob.start(["app-preview", a.package], r => { page.preview = r })
    }
    function confirmRemove(a) {
        removing = true
        actJob.start(["app-remove", a.package], r => {
            page.removing = false
            page.app.showToast(a.name + I18n.t(" desinstalado") + (r ? " · " + r.frees + I18n.t(" liberados") : ""))
            page.openId = ""; page.preview = null; page.reload()
        })
    }
    function removeWebApp(a) {
        Quickshell.execDetached(["python3", Paths.lib + "/webapp.py", "delete", a.id.replace(/\.desktop$/, "")])
        page.app.showToast(a.name + I18n.t(" removido")); page.openId = ""; delayReload.restart()
    }
    Timer { id: delayReload; interval: 600; onTriggered: page.reload() }

    // Busca
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 44; radius: 22
        color: ShellState.s1
        Text { x: 16; anchors.verticalCenter: parent.verticalCenter; text: "󰍉"; color: ShellState.textFaint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 17 }
        TextInput {
            anchors.fill: parent; anchors.leftMargin: 44; anchors.rightMargin: 16
            verticalAlignment: TextInput.AlignVCenter
            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14
            clip: true
            onTextChanged: page.filter = text
            Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: page.list.length + I18n.t(" apps — buscar"); color: ShellState.textFaint; font: parent.font }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: col.implicitHeight
        radius: ShellState.rMd
        color: ShellState.s1
        border.width: 1; border.color: Qt.alpha(ShellState.fg, 0.07)
        clip: true
        Column {
            id: col
            width: parent.width
            Repeater {
                model: page.shown
                Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property var a: modelData
                    readonly property bool open: page.openId === a.id
                    width: col.width
                    height: 60 + (open ? details.implicitHeight + 12 : 0)
                    color: open ? ShellState.s1 : rowArea.containsMouse ? "#181818" : "transparent"
                    clip: true
                    opacity: a.hidden && !open ? 0.45 : 1
                    Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                    Rectangle { visible: row.index > 0; x: 20; width: parent.width - 40; height: 1; color: ShellState.s2 }
                    MouseArea {
                        id: rowArea
                        width: parent.width; height: 60
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: page.toggle(row.a)
                    }
                    Image {
                        id: ic
                        x: 20; y: 14
                        width: 32; height: 32
                        source: row.a.icon.startsWith("/") ? "file://" + row.a.icon : Quickshell.iconPath(row.a.icon || "application-x-executable", "application-x-executable")
                        sourceSize: Qt.size(64, 64)
                        asynchronous: true
                        // Ícone apontando para arquivo inexistente: usa o genérico
                        onStatusChanged: if (status === Image.Error) source = Quickshell.iconPath("application-x-executable")
                    }
                    Column {
                        anchors.left: ic.right; anchors.leftMargin: 14
                        anchors.right: badge.left; anchors.rightMargin: 12
                        y: 30 - height / 2
                        Text { width: parent.width; elide: Text.ElideRight; text: row.a.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            visible: text !== ""
                            text: row.a.comment
                            color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                    }
                    Text {
                        id: badge
                        anchors.right: parent.right; anchors.rightMargin: 20
                        y: 30 - height / 2
                        text: row.a.hidden ? I18n.t("Escondido") : row.a.kind === "webapp" ? "Web app" : row.a.kind === "user" ? I18n.t("Atalho")
                            : row.a.kind === "flatpak" ? "Flatpak" : (row.a.size || "").replace("MiB", "MB").replace("KiB", "KB").replace("GiB", "GB")
                        color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
                    }

                    // Detalhes
                    ColumnLayout {
                        id: details
                        x: 66; y: 62
                        width: parent.width - 86
                        visible: row.open
                        spacing: 10
                        Text {
                            visible: row.a.package !== "" && row.a.kind === "system"
                            text: I18n.t("Pacote ") + row.a.package + " " + (row.a.version ?? "") + (row.a.size ? " · " + row.a.size.replace("MiB", "MB").replace("KiB", "KB") : "")
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                        Text {
                            visible: row.a.protected === true
                            text: I18n.t("󰌾  Parte do sistema — não pode ser desinstalado por aqui")
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                        }
                        // Confirmação com o que sai junto
                        Rectangle {
                            visible: row.open && page.preview !== null
                            Layout.fillWidth: true
                            implicitHeight: pv.implicitHeight + 24
                            radius: ShellState.rMd
                            color: ShellState.s2
                            border.width: 1; border.color: ShellState.red
                            ColumnLayout {
                                id: pv
                                x: 14; y: 12
                                width: parent.width - 28
                                spacing: 4
                                Text {
                                    Layout.fillWidth: true
                                    text: I18n.t("Desinstalar ") + row.a.name + I18n.t("? Libera ") + (page.preview?.frees ?? "")
                                    color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
                                    wrapMode: Text.Wrap
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: (page.preview?.removes.length ?? 0) > 1
                                    text: I18n.t("Também saem (ninguém mais usa): ") + (page.preview?.removes.filter(p => p !== row.a.package).join(", ") ?? "")
                                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                                    wrapMode: Text.Wrap
                                }
                            }
                        }
                        RowLayout {
                            spacing: 8
                            PillButton {
                                icon: "󰕄"; label: I18n.t("Abrir")
                                onActivated: { const e = DesktopEntries.byId(row.a.id.replace(/\.desktop$/, "")); if (e) ShellState.launch(e.command, e.workingDirectory) }
                            }
                            PillButton {
                                visible: page.preview === null
                                icon: row.a.hidden ? "󰈈" : "󰈉"
                                label: row.a.hidden ? I18n.t("Mostrar na busca") : I18n.t("Esconder da busca")
                                onActivated: page.setHidden(row.a, !row.a.hidden)
                            }
                            PillButton {
                                visible: !row.a.protected && page.preview === null && (row.a.kind !== "system" || row.a.package !== "")
                                danger: true
                                icon: "󰩺"
                                label: row.a.kind === "system" ? I18n.t("Desinstalar") : I18n.t("Remover")
                                onActivated: page.askRemove(row.a)
                            }
                            PillButton {
                                visible: page.preview !== null
                                label: I18n.t("Cancelar")
                                onActivated: page.preview = null
                            }
                            PillButton {
                                visible: page.preview !== null
                                danger: true
                                busy: page.removing
                                icon: "󰩺"
                                label: I18n.t("Desinstalar (pede a senha)")
                                onActivated: page.confirmRemove(row.a)
                            }
                        }
                    }
                }
            }
        }
    }
}
