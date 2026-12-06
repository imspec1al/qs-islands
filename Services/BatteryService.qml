pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "../" as Root

// NOTE: property names on UPowerDevice can shift slightly between
// Quickshell releases - if this doesn't compile against your version,
// `qs -c <config> log` will point at the exact mismatched property.
QtObject {
    id: battery

    readonly property bool available: UPower.displayDevice !== null
                                       && UPower.displayDevice.isLaptopBattery
    readonly property real percent: available ? UPower.displayDevice.percentage * 100 : 0
    readonly property bool charging: available
        && UPower.displayDevice.state === UPowerDeviceState.Charging
    readonly property bool plugged: available
        && (UPower.displayDevice.state === UPowerDeviceState.Charging
            || UPower.displayDevice.state === UPowerDeviceState.FullyCharged)
    readonly property string timeText: {
        if (!available) return ""
        var secs = charging ? UPower.displayDevice.timeToFull : UPower.displayDevice.timeToEmpty
        if (!secs || secs <= 0) return ""
        var h = Math.floor(secs / 3600)
        var m = Math.round((secs % 3600) / 60)
        return h > 0 ? (h + "h " + m + "m") : (m + "m")
    }

    property bool _wasCharging: false
    property bool _warnedLow: false

    onChargingChanged: {
        if (!available) return
        if (charging && !_wasCharging) {
            EventBus.push({
                type: "power", priority: EventBus.priorityDevice,
                title: "Charging", subtitle: Math.round(percent) + "%",
                icon: "charging", timeout: Root.Theme.eventTimeoutShort, data: {}
            })
        } else if (!charging && _wasCharging) {
            EventBus.push({
                type: "power", priority: EventBus.priorityDevice,
                title: "Unplugged", subtitle: Math.round(percent) + "%",
                icon: "battery", timeout: Root.Theme.eventTimeoutShort, data: {}
            })
        }
        _wasCharging = charging
    }

    onPercentChanged: {
        if (!available) return
        if (percent <= 15 && !charging && !_warnedLow) {
            _warnedLow = true
            EventBus.push({
                type: "power-warn", priority: EventBus.priorityCritical,
                title: "Battery low", subtitle: Math.round(percent) + "% remaining",
                icon: "battery-warn", timeout: Root.Theme.eventTimeoutLong, data: {}
            })
        } else if (percent > 20) {
            _warnedLow = false
        }
    }
}


