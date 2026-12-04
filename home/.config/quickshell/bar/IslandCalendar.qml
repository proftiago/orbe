// Calendário da ilha: hora grande em cima e uma faixa de dias numa linha só.
// A faixa rola para os lados (roda do mouse, arrastar ou clique num dia); o
// dia no centro fica em destaque e os outros vão apagando com a distância.
// Hoje fica num círculo azul. As setas pulam de mês; clicar no mês volta
// para hoje. Embaixo, timer e cronômetro (ClockTools).
import QtQuick
import Quickshell
import "../services"
import "../kit"

Column {
    id: root
    signal closeRequested()
    property bool active: false

    readonly property var locale: I18n.locale
    // Hoje: cor de destaque do sistema (no monocromático, azul)
    readonly property color accent: ShellState.mono ? ShellState.blue : ShellState.accent
    readonly property color onAccentToday: ShellState.mono ? "#ffffff" : ShellState.onAccent
    readonly property int cellW: 44
    readonly property int visibleCells: 7
    readonly property int span: 365           // dias para cada lado de hoje

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // Hoje à meia-noite (muda sozinho na virada do dia)
    readonly property var today: new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate())
    function dateAt(i) { return new Date(today.getFullYear(), today.getMonth(), today.getDate() + (i - span)) }
    function indexOf(d) {
        const days = Math.round((Date.UTC(d.getFullYear(), d.getMonth(), d.getDate())
                               - Date.UTC(today.getFullYear(), today.getMonth(), today.getDate())) / 86400000)
        return Math.max(0, Math.min(span * 2, span + days))
    }
    function cap(s) { return s.charAt(0).toUpperCase() + s.slice(1) }

    // Ao abrir, centraliza em hoje sem animação
    onActiveChanged: if (active) { strip.currentIndex = span; strip.positionViewAtIndex(span, ListView.Center) }

    // Mês do dia no centro da faixa
    readonly property var centerDate: dateAt(strip.currentIndex)
    function shiftMonth(dir) {
        strip.currentIndex = indexOf(new Date(centerDate.getFullYear(), centerDate.getMonth() + dir, 1))
    }

    spacing: 0

    // Hora grande (clique fecha)
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: clock.date.toLocaleString(root.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
        color: ShellState.fg
        font.family: Theme.font
        font.pixelSize: 36
        TapHandler { onTapped: root.closeRequested() }
    }

    // Clima (Open-Meteo): ícone, temperatura, céu e máxima/mínima
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: Info.weather !== null
        spacing: 7
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Info.weather ? Info.glyph(Info.weather.code, Info.weather.day) : ""
            color: root.accent
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Info.weather ? Info.weather.temp + "° · " + Info.weather.desc : ""
            color: ShellState.fg
            font.family: Theme.font; font.pixelSize: 13
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Info.weather ? "↑" + Info.weather.max + "°  ↓" + Info.weather.min + "°" : ""
            color: ShellState.textDim
            font.family: Theme.font; font.pixelSize: 12
        }
    }

    Item { width: 1; height: 12 }

    // Cabeçalho: ‹ Mês Ano ›
    Item {
        width: root.cellW * root.visibleCells
        height: 30

        component Arrow: Text {
            id: arrow
            signal pressed()
            width: 30; height: 30
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: area.containsMouse ? ShellState.fg : ShellState.textDim
            font.family: Theme.font
            font.pixelSize: 18
            Behavior on color { ColorAnimation { duration: Kit.durFast } }
            Rectangle {
                anchors.fill: parent
                radius: ShellState.rLg
                color: "#ffffff"
                opacity: area.containsMouse ? 0.1 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: arrow.pressed() }
        }

        Arrow { anchors.left: parent.left; text: "‹"; onPressed: root.shiftMonth(-1) }
        Text {
            anchors.centerIn: parent
            text: root.cap(root.locale.standaloneMonthName(root.centerDate.getMonth(), Locale.LongFormat))
                  + " " + root.centerDate.getFullYear()
            color: ShellState.fg
            font.family: Theme.font
            font.pixelSize: 14
            font.bold: true
            TapHandler { onTapped: strip.currentIndex = root.span }
        }
        Arrow { anchors.right: parent.right; text: "›"; onPressed: root.shiftMonth(1) }
    }

    Item { width: 1; height: 6 }

    // Faixa de dias
    ListView {
        id: strip
        width: root.cellW * root.visibleCells
        height: 62
        orientation: ListView.Horizontal
        clip: true
        model: root.span * 2 + 1
        currentIndex: root.span
        snapMode: ListView.SnapToItem
        boundsBehavior: Flickable.StopAtBounds
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: (width - root.cellW) / 2
        preferredHighlightEnd: (width + root.cellW) / 2
        highlightMoveDuration: 380
        highlightMoveVelocity: -1
        cacheBuffer: root.cellW * 4

        delegate: Item {
            id: day
            required property int index
            readonly property var d: root.dateAt(index)
            readonly property bool isToday: index === root.span
            // Distância (em dias) até o centro da faixa: controla o destaque
            readonly property real dist: Math.abs(x - strip.contentX + width / 2 - strip.width / 2) / root.cellW

            width: root.cellW
            height: strip.height
            opacity: Math.max(0.12, 1 - dist * 0.24)
            scale: Math.max(0.72, 1 - dist * 0.08)

            Column {
                anchors.centerIn: parent
                spacing: 6

                // Letra do dia da semana; no dia 1, o nome curto do mês
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: day.d.getDate() === 1
                        ? root.locale.standaloneMonthName(day.d.getMonth(), Locale.ShortFormat).replace(".", "").toUpperCase()
                        : root.locale.dayName(day.d.getDay(), Locale.NarrowFormat).toUpperCase()
                    color: day.isToday ? root.accent : day.d.getDate() === 1 ? ShellState.fg : ShellState.textDim
                    font.family: Theme.font
                    font.pixelSize: 12
                    font.bold: true
                }
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 34; height: 34
                    Rectangle {
                        anchors.fill: parent
                        radius: ShellState.rLg
                        color: root.accent
                        visible: day.isToday
                    }
                    // Dia com compromisso: pontinho embaixo do número
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 3
                        width: 4; height: 4; radius: 2
                        visible: Info.hasEvents(day.d)
                        color: day.isToday ? root.onAccentToday : root.accent
                    }
                    Text {
                        anchors.centerIn: parent
                        text: day.d.getDate()
                        color: day.isToday ? root.onAccentToday : ShellState.fg
                        font.family: Theme.font
                        font.pixelSize: 16
                        font.bold: day.isToday
                    }
                }
            }
            MouseArea { anchors.fill: parent; onClicked: strip.currentIndex = day.index }
        }

        // Roda do mouse (vertical ou horizontal) anda um dia por vez
        WheelHandler {
            property real acc: 0
            onWheel: e => {
                acc += (Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y) ? -e.angleDelta.x : e.angleDelta.y)
                while (Math.abs(acc) >= 60) {
                    strip.currentIndex = Math.max(0, Math.min(strip.count - 1, strip.currentIndex + (acc > 0 ? -1 : 1)))
                    acc += acc > 0 ? -60 : 60
                }
            }
        }
    }

    // Compromissos do dia no centro da faixa (agenda do Google, via iCal)
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: Info.calendarConfigured
        width: root.cellW * root.visibleCells
        topPadding: 12
        spacing: 6
        readonly property var dayEvents: Info.eventsOn(root.centerDate)
        Text {
            visible: parent.dayEvents.length === 0
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: I18n.t("Sem compromissos")
            color: ShellState.textFaint
            font.family: Theme.font; font.pixelSize: 12
        }
        Repeater {
            model: parent.dayEvents.slice(0, 4)
            Rectangle {
                required property var modelData
                readonly property bool now: Date.now() >= modelData.start && Date.now() < modelData.end
                width: parent.width; height: 36; radius: 18
                color: ShellState.s2
                Rectangle {
                    x: 12; anchors.verticalCenter: parent.verticalCenter
                    width: 4; height: 16; radius: 2
                    color: parent.now ? ShellState.green : root.accent
                }
                Text {
                    id: evTime
                    x: 24; anchors.verticalCenter: parent.verticalCenter
                    text: parent.modelData.allDay ? I18n.t("Dia todo")
                        : new Date(parent.modelData.start).toLocaleTimeString(root.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
                    color: ShellState.textDim
                    font.family: Theme.font; font.pixelSize: 12
                    font.features: { "tnum": 1 }
                }
                Text {
                    anchors.left: evTime.right; anchors.leftMargin: 10
                    anchors.right: parent.right; anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: ScreenShare.active ? I18n.t("Compromisso") : parent.modelData.title
                    elide: Text.ElideRight
                    color: ShellState.fg
                    font.family: Theme.font; font.pixelSize: 13
                }
            }
        }
        Text {
            visible: parent.dayEvents.length > 4
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: "+" + (parent.dayEvents.length - 4) + " " + I18n.t("mais")
            color: ShellState.textDim
            font.family: Theme.font; font.pixelSize: 12
        }
    }

    // Timer e cronômetro
    Item { width: 1; height: 14 }
    ClockTools {
        anchors.horizontalCenter: parent.horizontalCenter
        cardWidth: (root.cellW * root.visibleCells - spacing) / 2
    }
}
