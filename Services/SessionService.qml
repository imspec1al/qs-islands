pragma Singleton
import QtQuick
import Quickshell

// Session actions for the launcher. Commands are detached so they outlive
// the shell (logging out kills us anyway).
QtObject {
    id: session

    // id, label, icon (nerd font), destructive actions need a second
    // confirming press (see SearchPage).
    readonly property var actions: [
        { id: "lock",     label: "Lock",      icon: "󰌾", keywords: "lock screen",              destructive: false },
        { id: "logout",   label: "Log out",   icon: "󰍃", keywords: "logout log out sign out exit", destructive: true },
        { id: "reboot",   label: "Restart",   icon: "󰜉", keywords: "restart reboot",           destructive: true },
        { id: "poweroff", label: "Power off", icon: "󰐥", keywords: "power off poweroff shutdown shut down", destructive: true }
    ]

    function run(id) {
        switch (id) {
        case "lock":
            // hyprlock is what this setup uses; loginctl lets whatever
            // locker is registered for the session take over otherwise.
            Quickshell.execDetached(["sh", "-c",
                "pidof hyprlock >/dev/null || hyprlock --immediate 2>/dev/null || loginctl lock-session"])
            break
        case "logout":
            Quickshell.execDetached(["sh", "-c",
                "hyprctl dispatch exit 2>/dev/null || loginctl terminate-user \"$USER\""])
            break
        case "reboot":
            Quickshell.execDetached(["systemctl", "reboot"])
            break
        case "poweroff":
            Quickshell.execDetached(["systemctl", "poweroff"])
            break
        case "suspend":
            Quickshell.execDetached(["systemctl", "suspend"])
            break
        }
    }

    // Used by the launcher search box: typing "lock" / "shut" surfaces the
    // matching action as a result.
    function match(query) {
        var q = (query || "").trim().toLowerCase()
        if (q.length < 2) return []
        return actions.filter(function (a) {
            return a.label.toLowerCase().indexOf(q) === 0
                || a.keywords.split(" ").some(function (w) { return w.indexOf(q) === 0 })
                || a.keywords.indexOf(q) !== -1
        })
    }
}
