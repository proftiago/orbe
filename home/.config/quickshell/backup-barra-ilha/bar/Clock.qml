// Relógio da ilha (só a hora; a data fica no calendário, com um clique)
import QtQuick
import Quickshell
import "../services"

Text {
    SystemClock { id: clock; precision: SystemClock.Minutes }

    text: clock.date.toLocaleString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
    color: ShellState.fg
    font.family: Theme.font
    font.pixelSize: Theme.fontSize
}
