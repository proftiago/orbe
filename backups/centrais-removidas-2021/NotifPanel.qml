// Central de Notificações separada, como no macOS: painel de vidro que entra
// pela direita, com o widget "Hoje" (data e compromissos) e as notificações.
// Abre pelo sininho da barra, tocando numa notificação da ilha ou com
// `qs ipc call island notifications`. Clique fora ou Esc fecha.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../services"

Scope {
    id: root
    readonly property bool shown: LaunchpadState.notifOpen
    function close() { LaunchpadState.notifOpen = false }
    onShownChanged: if (shown) Info.refresh()   // agenda sempre em dia ao abrir
    // Hoje; com o dia livre, os próximos compromissos dos outros dias (como o "A seguir" do macOS)
    readonly property bool todayFree: Today.upcoming.length === 0
    readonly property var nextEvents: todayFree
        ? Info.events.filter(e => !e.allDay && e.start > Today.now).sort((a, b) => a.start - b.start).slice(0, 3)
        : Today.upcoming.slice(0, 4)
    function dayLabel(ms) {
        const d = new Date(ms), t = new Date(Today.now)
        const diff = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(t.getFullYear(), t.getMonth(), t.getDate())) / 864e5)
        if (diff === 0) return ""
        if (diff === 1) return I18n.t("Amanhã") + " · "
        const s = d.toLocaleDateString(I18n.locale, "ddd d")
        return s.charAt(0).toUpperCase() + s.slice(1) + " · "
    }

    PanelWindow {
        id: win
        visible: root.shown || slide.running
        screen: LaunchpadState.notifScreen ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "orbe-notifcenter"
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        color: "transparent"

        MouseArea { anchors.fill: parent; onClicked: root.close() }
        Shortcut { sequence: "Escape"; enabled: root.shown; onActivated: root.close() }

        Rectangle {
            id: panel
            width: 372
            y: 56
            height: parent.height - 16 - y
            x: root.shown ? parent.width - width - 10 : parent.width + 20
            Behavior on x { NumberAnimation { id: slide; duration: 260; easing.type: Easing.OutCubic } }
            // como no macOS: sem painel de fundo, só os cartões flutuando
            color: "transparent"
            clip: true

            Flickable {
                anchors.fill: parent
                anchors.margins: 0
                contentHeight: col.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ColumnLayout {
                    id: col
                    width: parent.width
                    spacing: 12

                    // Widget "Hoje": data e compromissos (como os widgets do macOS)
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: todayCol.implicitHeight + 28
                        radius: 22
                        color: ShellState.panel
                        border.width: 1; border.color: "#14ffffff"
                        // clique no widget: abre o calendário completo da ilha
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); const b = Bars.focused(); if (b) b.open = true } }
                        GlassRim { anchors.fill: parent; radius: parent.radius; z: 10 }
                        ColumnLayout {
                            id: todayCol
                            x: 16; y: 14
                            width: parent.width - 32
                            spacing: 6
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Column {
                                    Text {
                                        text: { const t = new Date(Today.now).toLocaleDateString(I18n.locale, "dddd"); return t.charAt(0).toUpperCase() + t.slice(1) }
                                        color: "#ff453a"; font.family: ShellState.uiFont; font.pixelSize: 12; font.weight: Font.DemiBold
                                    }
                                    Text {
                                        text: new Date(Today.now).getDate()
                                        color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 34; font.weight: Font.Light
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    text: { const t = new Date(Today.now).toLocaleDateString(I18n.locale, "MMMM yyyy"); return t.charAt(0).toUpperCase() + t.slice(1) }
                                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                                }
                            }
                            Text {
                                visible: root.todayFree
                                text: !Info.calendarConfigured ? I18n.t("Agenda não conectada")
                                    : root.nextEvents.length ? I18n.t("Agenda livre hoje") + " · " + I18n.t("A seguir:") : I18n.t("Agenda livre hoje")
                                color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 12
                            }
                            Repeater {
                                model: root.nextEvents
                                RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Rectangle { implicitWidth: 3; implicitHeight: 28; radius: 1.5; color: Today.isClass(parent.modelData) ? "#ff9f0a" : "#0a84ff" }
                                    Column {
                                        Layout.fillWidth: true
                                        Text { width: parent.width; elide: Text.ElideRight; text: Today.title(parent.parent.modelData); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 12; font.weight: Font.DemiBold }
                                        Text { text: root.dayLabel(parent.parent.modelData.start) + Today.time(parent.parent.modelData.start) + " – " + Today.time(parent.parent.modelData.end); color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 11 }
                                    }
                                }
                            }
                        }
                    }

                    // cartão das notificações
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: nc.implicitHeight + 28
                        radius: 22
                        color: ShellState.panel
                        border.width: 1; border.color: "#14ffffff"
                        MouseArea { anchors.fill: parent }
                        GlassRim { anchors.fill: parent; radius: parent.radius; z: 10 }
                        NotificationCenter {
                            id: nc
                            x: 14; y: 14
                            width: parent.width - 28
                            embedded: true
                            maxListHeight: Math.max(240, panel.height - 260)
                            active: root.shown
                            onCloseRequested: root.close()
                        }
                    }
                }
            }
        }
    }
}
