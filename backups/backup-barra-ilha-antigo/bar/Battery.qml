// Bateria (UPower)
import QtQuick
import Quickshell.Services.UPower

Pill {
    id: root
    readonly property var dev: UPower.displayDevice
    readonly property int pct: Math.round((dev?.percentage ?? 0) * 100)
    readonly property bool charging: dev?.state === UPowerDeviceState.Charging
        || dev?.state === UPowerDeviceState.FullyCharged
    visible: dev?.isLaptopBattery ?? false

    readonly property var icons: ["󰁺","󰁻","󰁼","󰁽","󰁾","󰁿","󰂀","󰂁","󰂂","󰁹"]

    Text {
        text: root.charging ? "󰂄" : root.icons[Math.min(9, Math.floor(root.pct / 10))]
        color: root.charging ? Theme.green : root.pct <= 15 ? Theme.red : root.pct <= 30 ? Theme.yellow : Theme.green
        font.family: Theme.font
        font.pixelSize: Theme.fontSize + 3
    }
    Text {
        text: root.pct + "%"
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
    }
}
