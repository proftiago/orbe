// Timer e cronômetro, embaixo do calendário da ilha. Rodando, a contagem
// aparece ao lado da hora na ilha fechada (services/Island).
// Timer: − / + (ou a roda do mouse) escolhem os minutos; ▶ começa.
import QtQuick
import "../services"

Row {
    id: root
    spacing: 8
    property int cardWidth: 150

    readonly property color accent: ShellState.mono ? "#ffffff" : ShellState.accent
    readonly property color onAccent: ShellState.mono ? "#000000" : ShellState.onAccent

    component Btn: Rectangle {
        id: btn
        property string glyph
        property bool filled: false
        signal clicked()
        anchors.verticalCenter: parent?.verticalCenter
        width: 28; height: 28; radius: 14
        color: filled ? (area.containsMouse ? Qt.darker(root.accent, 1.12) : root.accent)
                      : (area.containsMouse ? ShellState.s5 : "transparent")
        scale: area.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 100 } }
        Text {
            anchors.centerIn: parent
            text: btn.glyph
            color: btn.filled ? root.onAccent : ShellState.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 14
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }
    component Time: Text {
        anchors.verticalCenter: parent?.verticalCenter
        color: ShellState.fg
        font.family: Theme.font
        font.pixelSize: 15
        font.features: { "tnum": 1 }
    }
    component Icon: Text {
        anchors.verticalCenter: parent?.verticalCenter
        color: root.accent
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 15
    }

    // ---- Timer ----
    Rectangle {
        width: root.cardWidth; height: 44; radius: 22
        color: ShellState.s2
        Row {
            anchors.verticalCenter: parent.verticalCenter
            x: 14
            spacing: 6
            Icon { text: "󰔟" }
            Time {
                width: 44
                text: Island.fmt(Island.timerLeft + (Island.timerActive ? 999 : 0))
                opacity: Island.timerPaused ? 0.5 : 1
            }
        }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 8
            spacing: 0
            Btn { visible: !Island.timerActive; glyph: "󰍴"; onClicked: Island.timerAdjust(-1) }
            Btn { visible: !Island.timerActive; glyph: "󰐕"; onClicked: Island.timerAdjust(1) }
            Btn { visible: Island.timerActive; glyph: "󰓛"; onClicked: Island.timerStop() }
            Btn {
                filled: true
                glyph: Island.timerRunning ? "󰏤" : "󰐊"
                onClicked: Island.timerRunning ? Island.timerPause() : Island.timerStart()
            }
        }
        // Roda do mouse ajusta os minutos (parado)
        WheelHandler {
            enabled: !Island.timerActive
            onWheel: e => Island.timerAdjust(e.angleDelta.y > 0 ? 1 : -1)
        }
    }

    // ---- Cronômetro ----
    Rectangle {
        width: root.cardWidth; height: 44; radius: 22
        color: ShellState.s2
        Row {
            anchors.verticalCenter: parent.verticalCenter
            x: 14
            spacing: 6
            Icon { text: "󰔛" }
            Time {
                text: Island.fmt(Island.swElapsed, true)
                opacity: Island.swActive && !Island.swRunning ? 0.5 : 1
            }
        }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 8
            spacing: 0
            Btn { visible: Island.swActive && !Island.swRunning; glyph: "󰑓"; onClicked: Island.swReset() }
            Btn {
                filled: true
                glyph: Island.swRunning ? "󰏤" : "󰐊"
                onClicked: Island.swToggle()
            }
        }
    }
}
