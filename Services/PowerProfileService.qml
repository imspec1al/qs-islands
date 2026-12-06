pragma Singleton
import QtQuick
import Quickshell

QtObject {
    id: power

    readonly property bool available: true
    property string active: "balanced"

    readonly property var profiles: ["power-saver", "balanced", "performance", "full"]

    readonly property var icons: ({
        "power-saver": "󰌪",
        "balanced": "󰉀",
        "performance": "󰓅",
        "full": "󰓅 +"
    })

    readonly property var labels: ({
        "power-saver": "Power Saver (5W)",
        "balanced": "Balanced (10W)",
        "performance": "Performance (15W)",
        "full": "Full Throttle (Uncapped)"
    })

    function iconFor(profile) { return icons[profile] || "󰌪" }
    function labelFor(profile) { return labels[profile] || profile }

    function setProfile(name) {
        var scriptArg = ""
        
        switch (name) {
            case "power-saver": scriptArg = "saver"; break
            case "balanced":    scriptArg = "balanced"; break
            case "performance": scriptArg = "performance"; break
            case "full":        scriptArg = "full"; break
            default: return
        }

        // Expand home directory path and pass to execDetached
        var scriptPath = Quickshell.env("HOME") + "/.local/bin/power-profile"
        Quickshell.execDetached([scriptPath, scriptArg])
        
        power.active = name
    }
}
