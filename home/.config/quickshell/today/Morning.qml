// Resumo do dia: cartão que desce da ilha na primeira entrada do dia (login
// ou desbloqueio) com o clima, os compromissos e aulas de hoje, as tarefas e
// o mês das aulas. Some sozinho em 25 s (ou ao clicar fora/Esc); com o mouse
// em cima, fica. Também pela busca ("resumo do dia") ou:
//   qs ipc call today toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../services"

Scope {
    id: root

    property bool shown: false
    function open() { Today.refresh(); shown = true; hideLater.restart() }

    IpcHandler {
        target: "today"
        function toggle(): void { root.shown ? root.shown = false : root.open() }
        function open(): void { root.open() }
    }
    Connections {
        target: Info
        function onGreeted() { root.open() }
    }
    Timer { id: hideLater; interval: 25000; onTriggered: if (!hover.hovered) root.shown = false }

    PanelWindow {
        id: win
        visible: root.shown || card.opacity > 0
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: true }
        margins.top: 54
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "orbe-today"
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        color: "transparent"
        implicitWidth: 460
        implicitHeight: Math.min(col.implicitHeight + 40, (screen?.height ?? 900) - 90)

        Rectangle {
            id: card
            anchors.fill: parent
            radius: 30
            color: ShellState.panel
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.94
            transformOrigin: Item.Top
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
            focus: root.shown
            Keys.onEscapePressed: root.shown = false
            HoverHandler { id: hover; onHoveredChanged: if (!hovered) hideLater.restart() }
            TapHandler { onTapped: root.shown = false }

            ColumnLayout {
                id: col
                x: 22; y: 20; width: parent.width - 44
                spacing: 14

                // Saudação e clima
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: Today.hello() + (Info.userName ? ", " + Info.userName.split(" ")[0] : "")
                            color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 21; font.bold: true
                        }
                        Text {
                            text: { const t = new Date(Today.now).toLocaleDateString(I18n.locale, I18n.locale.name.startsWith("pt") ? "dddd, d 'de' MMMM" : "dddd, MMMM d"); return t.charAt(0).toUpperCase() + t.slice(1) }
                            color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                        }
                    }
                    Row {
                        visible: !!Info.weather
                        spacing: 8
                        Text { anchors.verticalCenter: parent.verticalCenter; text: Info.weather ? Info.glyph(Info.weather.code, Info.weather.day) : ""; color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 26 }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            Text { text: (Info.weather?.temp ?? "") + "°"; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 20; font.bold: true }
                            Text { text: Info.weather && Info.weather.max !== undefined ? Info.weather.max + "° / " + Info.weather.min + "°" : ""; color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11 }
                        }
                    }
                }
                Text {
                    visible: !!Info.weather?.rain
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: "󰖗  " + I18n.t("Chuva prevista para hoje")
                    color: ShellState.cyan; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                }

                // Hoje
                Section {
                    title: Today.events.length ? I18n.t("Hoje") + "  ·  " + Today.events.length + " " + (Today.events.length === 1 ? I18n.t("compromisso") : I18n.t("compromissos")) : I18n.t("Hoje")
                }
                Text {
                    visible: Today.events.length === 0
                    text: Info.calendarConfigured ? I18n.t("Agenda livre hoje") : I18n.t("Agenda não conectada")
                    color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 13
                }
                Repeater {
                    model: Today.events.slice(0, 7)
                    RowLayout {
                        required property var modelData
                        readonly property bool past: modelData.end < Today.now
                        Layout.fillWidth: true
                        spacing: 10
                        opacity: past ? 0.45 : 1
                        Text { Layout.preferredWidth: ShellState.clock24 ? 46 : 70; text: Today.time(parent.modelData.start); color: Today.isClass(parent.modelData) ? ShellState.accent : ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true }
                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: Today.title(parent.modelData); color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13; font.strikeout: parent.past }
                    }
                }
                Text {
                    visible: Today.events.length > 7
                    text: "+ " + (Today.events.length - 7) + " " + I18n.t("mais")
                    color: ShellState.textFaint; font.family: ShellState.uiFont; font.pixelSize: 12
                }

                // Tarefas
                Section { visible: Today.tasksToday.length > 0; title: I18n.t("Tarefas") + "  ·  " + Today.tasksToday.length }
                Repeater {
                    model: Today.tasksToday.slice(0, 4)
                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 10
                        Text { text: "󰄱"; color: Today.overdue(parent.modelData) ? ShellState.orange : ShellState.textDim; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: parent.modelData.text; color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 13 }
                        Text { visible: Today.overdue(parent.modelData); text: I18n.t("atrasada"); color: ShellState.orange; font.family: ShellState.uiFont; font.pixelSize: 11 }
                    }
                }

                // Mês das aulas
                Rectangle {
                    visible: !!Today.month && Today.month.classes > 0
                    Layout.fillWidth: true
                    implicitHeight: 58; radius: 18
                    color: "#0dffffff"
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                        spacing: 10
                        Text { text: "󰑴"; color: ShellState.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20 }
                        Column {
                            Layout.fillWidth: true
                            Text { text: I18n.t("Aulas do mês"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11 }
                            Text {
                                text: (Today.month?.done ?? 0) + " " + I18n.t("de") + " " + (Today.month?.classes ?? 0) + " " + I18n.t("dadas")
                                color: ShellState.fg; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true
                            }
                        }
                        Column {
                            visible: !!Today.month?.priced && !ScreenShare.active
                            Text { anchors.right: parent.right; text: I18n.t("no mês"); color: ShellState.textDim; font.family: ShellState.uiFont; font.pixelSize: 11 }
                            Text { anchors.right: parent.right; text: Today.money(Today.month?.total ?? 0); color: ShellState.accent; font.family: ShellState.uiFont; font.pixelSize: 14; font.bold: true }
                        }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.shown = false; Quickshell.execDetached(["qs", "ipc", "call", "aulas", "toggle"]) } }
                }
            }
        }
    }

    component Section: Text {
        property string title
        text: title
        color: ShellState.textFaint
        font.family: ShellState.uiFont; font.pixelSize: 11; font.bold: true
        topPadding: 2
    }
}
