// Widgets embaixo do relógio da tela de bloqueio (como no iPhone): clima,
// próximo compromisso e bateria, cada um ligado em Configurações › Tela de
// bloqueio (LockLook).
import QtQuick
import Quickshell.Services.UPower
import "../services"

Row {
    id: widgets
    required property date now
    spacing: plain ? 22 : 10
    readonly property color accent: ShellState.accent
    readonly property string glyphs: "JetBrainsMono Nerd Font"
    readonly property var next: {
        const t = now.getTime()
        return Info.events.find(e => !e.allDay && e.end > t && e.start < t + 864e5) ?? null
    }
    readonly property var bat: UPower.displayDevice
    readonly property bool hasBattery: bat && bat.isLaptopBattery
    property bool plain: false             // visual Orbe: só texto, sem as pílulas

    component Chip: Rectangle {
        id: chip
        property string glyph
        property color glyphColor: "#ffffff"
        property string text
        height: widgets.plain ? 24 : 34
        width: chipRow.implicitWidth + (widgets.plain ? 8 : 28)
        radius: ShellState.rLg
        color: widgets.plain ? "transparent" : "#66000000"
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 8
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.glyph
                color: chip.glyphColor
                font.family: widgets.glyphs; font.pixelSize: 15
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 300)
                elide: Text.ElideRight
                text: chip.text
                color: widgets.plain ? "#ccffffff" : ShellState.fg
                font.family: ShellState.uiFont; font.pixelSize: widgets.plain ? 13 : 14
            }
        }
    }
    Chip {
        visible: LockLook.prefs.weather && Info.weather !== null
        glyph: Info.weather ? Info.glyph(Info.weather.code, Info.weather.day) : ""
        glyphColor: widgets.accent
        text: Info.weather ? Info.weather.temp + "° · " + Info.weather.desc : ""
    }
    Chip {
        visible: LockLook.prefs.event && widgets.next !== null
        glyph: "󰃭"
        glyphColor: widgets.next && widgets.now.getTime() >= widgets.next.start ? ShellState.green : widgets.accent
        text: {
            const e = widgets.next
            if (!e) return ""
            const t = widgets.now.getTime()
            if (t >= e.start) return e.title + " · " + I18n.t("agora")
            const d = new Date(e.start)
            const time = d.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
            const tomorrow = d.getDate() !== widgets.now.getDate()
            return e.title + " · " + (tomorrow ? I18n.t("amanhã") + " " : "") + time
        }
    }
    Chip {
        visible: LockLook.prefs.battery && widgets.hasBattery
        readonly property int pct: Math.round((widgets.bat?.percentage ?? 0) * 100)
        readonly property bool charging: widgets.bat?.state === UPowerDeviceState.Charging || widgets.bat?.state === UPowerDeviceState.FullyCharged
        glyph: charging ? "󰂄" : pct > 80 ? "󰁹" : pct > 50 ? "󰂀" : pct > 20 ? "󰁽" : "󰂃"
        glyphColor: !charging && pct <= 15 ? ShellState.red : charging ? ShellState.green : widgets.accent
        text: pct + "%"
    }
}
