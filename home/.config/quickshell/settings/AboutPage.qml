// Página Sobre: o logo e o nome do sistema (Orbe · Fast OS), o computador e
// as versões de tudo por baixo. Logo em ~/.local/share/orbe/logo.svg.
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var info: ({})
    Component.onCompleted: job.start(["about"], r => { if (r) page.info = r })
    Job { id: job; app: page.app }

    function size(b) {
        if (!b) return ""
        const gb = b / 1024 / 1024 / 1024
        return gb >= 1000 ? (gb / 1024).toFixed(1) + " TB" : Math.round(gb) + " GB"
    }
    function uptime(s) {
        if (s === undefined) return ""
        const d = Math.floor(s / 86400), h = Math.floor(s / 3600) % 24, m = Math.floor(s / 60) % 60
        return (d ? d + " d " : "") + (h ? h + " h " : "") + m + " min"
    }

    // ---- Logo e nome ----
    Item {
        Layout.fillWidth: true
        implicitHeight: hero.implicitHeight + 24
        Column {
            id: hero
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8
            spacing: 14
            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                source: "file://" + Quickshell.env("HOME") + "/.local/share/orbe/logo.svg"
                sourceSize: Qt.size(192, 192)
                width: 56; height: 56
                smooth: true
            }
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 2
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Orbe"
                    color: ShellState.fg
                    font.family: ShellState.uiFont
                    font.pixelSize: 28
                    font.weight: Font.Medium
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "FAST OS"
                    color: ShellState.accent
                    font.family: ShellState.uiFont
                    font.pixelSize: 12
                    font.letterSpacing: 4
                    font.bold: true
                }
            }
        }
    }

    component Info: RowLayout {
        property string label
        property string value
        Layout.fillWidth: true
        visible: value !== ""
        Text {
            text: parent.label
            color: ShellState.textDim
            font.family: ShellState.uiFont; font.pixelSize: 14
        }
        Item { Layout.fillWidth: true }
        Text {
            text: parent.value
            color: ShellState.fg
            font.family: ShellState.uiFont; font.pixelSize: 14
            horizontalAlignment: Text.AlignRight
        }
    }

    // ---- Apps feitos para o Orbe (um clique abre) ----
    Card {
        title: I18n.t("Apps do Orbe")
        Grid {
            id: appGrid
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            columns: width > 620 ? 3 : 2
            columnSpacing: 10
            rowSpacing: 10
            readonly property real cell: (width - columnSpacing * (columns - 1)) / columns
            Repeater {
                model: [
                    { name: I18n.t("Orbe Arquivos"), icon: "orbe-files", keys: "Super + E", ipc: ["files", "toggle"] },
                    { name: I18n.t("Orbe Notas"), icon: "notes", keys: "Super + N", ipc: ["notes", "toggle"] },
                    { name: I18n.t("Orbe Atalhos"), icon: "orbe-keybinds", keys: "Super + K", ipc: ["keybinds", "toggle"] },
                    { name: I18n.t("Orbe Cofre"), icon: "folder-locked", keys: I18n.t("nos Arquivos"), ipc: ["vault", "open"] },
                    { name: I18n.t("Orbe Web Apps"), icon: "applications-internet", keys: I18n.t("na busca"), ipc: ["island", "webapps", ""] },
                    { name: I18n.t("Orbe Boas-vindas"), icon: "help-about", keys: I18n.t("1º login"), ipc: ["welcome", "open"] }
                ]
                Rectangle {
                    required property var modelData
                    width: appGrid.cell; height: 64; radius: 18
                    color: tileArea.containsMouse ? ShellState.s2 : ShellState.s0
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Image {
                        id: tileIcon
                        x: 14; anchors.verticalCenter: parent.verticalCenter
                        width: 34; height: 34
                        source: Quickshell.iconPath(parent.modelData.icon, "application-x-executable")
                        sourceSize: Qt.size(68, 68)
                    }
                    Column {
                        anchors.left: tileIcon.right; anchors.leftMargin: 12
                        anchors.right: parent.right; anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text { width: parent.width; elide: Text.ElideRight; text: modelData.name; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                        Text { width: parent.width; elide: Text.ElideRight; text: modelData.keys; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11 }
                    }
                    MouseArea {
                        id: tileArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached(["qs", "ipc", "call"].concat(parent.modelData.ipc))
                    }
                }
            }
        }
        Text {
            Layout.fillWidth: true
            text: I18n.t("Na ilha: busca (Super + Espaço), menu rápido, agenda, player, estilo, área de transferência, emojis, monitor do sistema, nota rápida, caneta e lupa. Todos os atalhos: Super + K.")
            color: ShellState.textFaint
            wrapMode: Text.WordWrap
            font.family: ShellState.uiFont; font.pixelSize: 12
        }
    }

    Card {
        title: I18n.t("Este computador")
        Info { label: I18n.t("Modelo"); value: page.info.device ?? "" }
        Info { label: I18n.t("Nome"); value: page.info.host ?? "" }
        Info { label: I18n.t("Processador"); value: page.info.cpu ?? "" }
        Info { label: I18n.t("Gráficos"); value: page.info.gpu ?? "" }
        Info { label: I18n.t("Memória"); value: page.size(page.info.memory) }
        Info { label: I18n.t("Disco do sistema"); value: page.size(page.info.disk) }
        Info { label: I18n.t("Saúde da bateria"); value: Laptop.health ? Laptop.health + "% · " + Laptop.cycles + " " + I18n.t("ciclos") : "" }
    }

    Card {
        title: I18n.t("Software")
        Info { label: I18n.t("Sistema"); value: "Orbe · " + I18n.t("baseado em") + " " + (page.info.base ?? "Linux") }
        Info { label: "Kernel"; value: page.info.kernel ?? "" }
        Info { label: "Hyprland"; value: page.info.hyprland ?? "" }
        Info { label: "Quickshell"; value: page.info.quickshell ?? "" }
        Info { label: I18n.t("Ligado há"); value: page.uptime(page.info.uptime) }
    }
}
