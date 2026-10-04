// Widgets na área de trabalho: relógio grande, próximos compromissos e
// tarefas de hoje, no canto esquerdo do wallpaper. Ficam por baixo das janelas
// e só aparecem quando a área de trabalho está vazia (o terminal é
// transparente e eles apareceriam por trás). Desligar: Configurações ›
// Aparência › Widgets na área de trabalho.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../services"

Scope {
    Variants {
        model: ShellState.widgets ? Quickshell.screens : []
        PanelWindow {
            id: w
            required property var modelData
            readonly property var hmon: Hyprland.monitors.values.find(m => m.name === modelData.name) ?? null
            readonly property bool empty: (hmon?.activeWorkspace?.toplevels?.values?.length ?? 0) === 0
            screen: modelData
            visible: empty || box.opacity > 0
            anchors { top: true; left: true }
            margins.top: 96
            margins.left: 48
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "orbe-widgets"
            color: "transparent"
            implicitWidth: 330
            implicitHeight: col.implicitHeight + 10

            Item {
                id: box
                anchors.fill: parent
                opacity: w.empty ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

                ColumnLayout {
                    id: col
                    width: parent.width
                    spacing: 14

                    // Relógio
                    Column {
                        spacing: -4
                        Text {
                            text: { const d = new Date(Today.now); return ShellState.clock24 ? d.toLocaleTimeString(I18n.locale, "HH:mm") : ((d.getHours() % 12) || 12) + d.toLocaleTimeString(I18n.locale, ":mm") }
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 76; font.weight: Font.Light
                            style: Text.Raised; styleColor: "#40000000"
                        }
                        Text {
                            text: { const t = new Date(Today.now).toLocaleDateString(I18n.locale, I18n.locale.name.startsWith("pt") ? "dddd, d 'de' MMMM" : "dddd, MMMM d"); return t.charAt(0).toUpperCase() + t.slice(1) }
                            color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 17; font.weight: Font.Medium
                            style: Text.Raised; styleColor: "#40000000"
                        }
                    }

                    // Próximos compromissos
                    Card {
                        glyph: "󰃭"
                        title: I18n.t("Próximos")
                        onClicked: Quickshell.execDetached(["qs", "ipc", "call", "agenda", "toggle"])
                        Text {
                            visible: Today.upcoming.length === 0
                            text: Info.calendarConfigured ? I18n.t("Nada mais hoje") : I18n.t("Agenda não conectada")
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                        }
                        Repeater {
                            model: Today.upcoming.slice(0, 3)
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 10
                                Rectangle { implicitWidth: 4; implicitHeight: 18; radius: 2; color: Today.isClass(parent.modelData) ? ShellState.accent : "#8e8e93" }
                                Text { text: Today.time(parent.modelData.start); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true }
                                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: Today.title(parent.modelData); color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            }
                        }
                    }

                    // Tarefas de hoje
                    Card {
                        visible: Today.tasksToday.length > 0
                        glyph: "󰄲"
                        title: I18n.t("Tarefas") + "  ·  " + Today.tasksToday.length
                        onClicked: Quickshell.execDetached(["qs", "ipc", "call", "tasks", "toggle"])
                        Repeater {
                            model: Today.tasksToday.slice(0, 3)
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 10
                                Text { text: "󰄱"; color: Today.overdue(parent.modelData) ? ShellState.orange : ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: parent.modelData.text; color: "#e6ffffff"; font.family: ShellState.uiFont; font.pixelSize: 13 }
                            }
                        }
                    }
                }
            }
        }
    }

    component Card: Rectangle {
        id: card
        default property alias content: inner.data
        property string glyph
        property string title
        signal clicked()
        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight + 28
        radius: 22
        color: Qt.rgba(0, 0, 0, 0.42)
        ColumnLayout {
            id: inner
            x: 16; y: 14; width: parent.width - 32
            spacing: 8
            Text { text: card.glyph + "  " + card.title; color: ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.clicked() }
    }
}
