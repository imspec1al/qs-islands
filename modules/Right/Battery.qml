import QtQuick
import "../../" as Root
import "../../Services" as Services
import "../../components"

BarIcon {
    id: root
    visible: Services.BatteryService.available
    implicitWidth: visible ? 30 : 0
    readonly property var levelIcons: ["󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
    readonly property bool low: Services.BatteryService.percent <= 15 && !Services.BatteryService.charging
    glyph: Services.BatteryService.charging ? "󰂄"
        : levelIcons[Math.max(0, Math.min(9, Math.floor(Services.BatteryService.percent / 10)))]
    idleColor: low ? Root.Theme.bad : Root.Theme.subtext
    pulsing: low
}
