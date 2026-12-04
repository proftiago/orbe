// Notificações versão B (2026-11-21): clicar na ilha abre um painel com duas
// abas. "Hoje" = o calendário da ilha (IslandCalendar, já com a agenda do dia);
// "Notificações" = a central (NotificationCenter embutida). Abre em "Hoje";
// se houver notificação nova desde a última olhada, abre em "Notificações".
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"
import "../kit"

Column {
    id: root
    signal closeRequested()
    property bool active: false
    property int tab: 0
    property int seen: 0
    spacing: 12

    readonly property string font: ShellState.uiFont
    readonly property real w: Math.max(cal.implicitWidth, 340)

    onActiveChanged: {
        if (active) tab = Notifs.count > seen ? 1 : 0
        else seen = Notifs.count
    }

    // ---- Abas ----
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: tabsRow.implicitWidth + 8; height: 36; radius: 18
        color: Qt.alpha(ShellState.fg, 0.07)
        Row {
            id: tabsRow
            anchors.centerIn: parent
            spacing: 4
            Repeater {
                model: [I18n.t("Hoje"), Notifs.count > 0 ? I18n.t("Notificações") + " · " + Notifs.count : I18n.t("Notificações")]
                Rectangle {
                    required property string modelData
                    required property int index
                    readonly property bool on: root.tab === index
                    width: tabText.implicitWidth + 28; height: 28; radius: 14
                    color: on ? ShellState.fg : "transparent"
                    Behavior on color { ColorAnimation { duration: Kit.durFast } }
                    Text {
                        id: tabText
                        anchors.centerIn: parent
                        text: parent.modelData
                        color: parent.on ? ShellState.bg : ShellState.textDim
                        font.family: root.font; font.pixelSize: 13; font.weight: parent.on ? Font.DemiBold : Font.Normal
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.tab = parent.index }
                }
            }
        }
    }

    // ---- Hoje: calendário + agenda ----
    Column {
        visible: root.tab === 0
        width: root.w
        spacing: 12
        IslandCalendar {
            id: cal
            anchors.horizontalCenter: parent.horizontalCenter
            active: root.active && root.tab === 0
            onCloseRequested: root.closeRequested()
        }
    }

    // ---- Notificações ----
    NotificationCenter {
        visible: root.tab === 1
        width: root.w
        embedded: true
        active: root.active && root.tab === 1
        onCloseRequested: root.closeRequested()
    }
}
