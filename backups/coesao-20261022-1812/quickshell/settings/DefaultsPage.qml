// Página Apps padrão: com qual app cada tipo de arquivo abre (navegador,
// pastas, PDF, imagens, vídeos, músicas, textos, e-mail). xdg-mime por baixo.
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

ColumnLayout {
    id: page
    property var app
    spacing: 20

    property var types: []
    property string openType: ""
    readonly property string sys: Paths.lib + "/orbe-sistema"
    function reload() { infoJob.start(["defaults"], r => { if (r) page.types = r }) }
    Component.onCompleted: reload()
    Job { id: infoJob; app: page.app; script: page.sys }
    Job { id: setJob; app: page.app; script: page.sys }
    function glyph(id) { return ({ browser: "󰖟", files: "󰉋", pdf: "󰈦", image: "󰋩", video: "󰕧", audio: "󰎈", text: "󰈙", mail: "󰇮" })[id] ?? "󰀻" }

    Card {
        title: I18n.t("Abrir com")
        Repeater {
            model: page.types
            ColumnLayout {
                id: tp
                required property var modelData
                required property int index
                readonly property bool open: page.openType === modelData.id
                Layout.fillWidth: true
                spacing: 8
                SetSep { visible: index > 0 }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Text { text: page.glyph(tp.modelData.id); color: ShellState.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18 }
                    Text { Layout.fillWidth: true; text: tp.modelData.label; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14 }
                    Rectangle {
                        implicitWidth: curRow.implicitWidth + 24; implicitHeight: 36; radius: 18
                        color: curA.containsMouse || tp.open ? ShellState.s3 : ShellState.s2
                        Row {
                            id: curRow
                            anchors.centerIn: parent
                            spacing: 8
                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 20; height: 20
                                visible: !!tp.modelData.current
                                source: tp.modelData.current ? ShellState.icon(tp.modelData.current.icon || "application-x-executable", "application-x-executable") : ""
                                sourceSize: Qt.size(40, 40)
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: (tp.modelData.current?.name ?? I18n.t("Nenhum")) + "  ▾"
                                color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13
                            }
                        }
                        MouseArea { id: curA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.openType = tp.open ? "" : tp.modelData.id }
                    }
                }
                // Escolhas
                Flow {
                    visible: tp.open
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: tp.modelData.options
                        Rectangle {
                            required property var modelData
                            readonly property bool sel: tp.modelData.current?.id === modelData.id
                            width: oRow.implicitWidth + 24; height: 36; radius: 18
                            color: sel ? ShellState.accent : oA.containsMouse ? ShellState.s3 : ShellState.s0
                            Row {
                                id: oRow
                                anchors.centerIn: parent
                                spacing: 8
                                Image { anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; source: ShellState.icon(parent.parent.modelData.icon || "application-x-executable", "application-x-executable"); sourceSize: Qt.size(40, 40) }
                                Text { anchors.verticalCenter: parent.verticalCenter; text: parent.parent.modelData.name; color: parent.parent.sel ? ShellState.onAccent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            }
                            MouseArea {
                                id: oA
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { setJob.start(["default-set", tp.modelData.id, parent.modelData.id], r => { if (r) page.types = r }); page.openType = "" }
                            }
                        }
                    }
                    Text { visible: tp.modelData.options.length === 0; text: I18n.t("Nenhum app instalado para este tipo"); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12 }
                }
            }
        }
    }
}
