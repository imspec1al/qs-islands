pragma Singleton

import QtQuick
import Quickshell.Hyprland

// A small, event-driven facade around Quickshell's Hyprland integration.
// Keeping refresh policy here means every widget sees the same current model,
// without each of them polling hyprctl or maintaining a separate timer.
QtObject {
    id: root

    readonly property var workspaces: Hyprland.workspaces.values
    readonly property var monitors: Hyprland.monitors.values
    readonly property var focusedWorkspace: Hyprland.focusedWorkspace
    readonly property var focusedMonitor: Hyprland.focusedMonitor
    readonly property bool usingLua: Hyprland.usingLua
    readonly property int activeWorkspaceId: (focusedWorkspace && focusedWorkspace.id !== undefined) ? focusedWorkspace.id : 1
    readonly property string activeSpecialWorkspace: {
        const special = focusedMonitor && focusedMonitor.lastIpcObject
            ? focusedMonitor.lastIpcObject.specialWorkspace : null
        return special && special.name ? special.name : ""
    }

    // Consumers can depend on this when they derive values from
    // lastIpcObject, which only updates after a refresh.
    property int revision: 0
    property bool refreshQueued: false

    function workspace(id) {
        return workspaces.find(function (item) { return item.id === id }) || null
    }

    function isOccupied(id) {
        const item = workspace(id)
        return !!(item && item.lastIpcObject && item.lastIpcObject.windows > 0)
    }

    function activate(id) {
        // Hyprland's Lua config mode exposes a Lua dispatcher rather than
        // accepting legacy dispatcher strings on the request socket.
        Hyprland.dispatch(usingLua
            ? "hl.dsp.focus({ workspace = \"" + id + "\" })"
            : "workspace " + id)
    }

    function toggleSpecial(name) {
        const workspace = name || "island"
        Hyprland.dispatch(usingLua
            ? "hl.dsp.workspace.toggle_special(\"" + workspace + "\")"
            : "togglespecialworkspace " + workspace)
    }

    function queueRefresh() {
        if (refreshQueued)
            return
        refreshQueued = true
        refreshTimer.restart()
    }

    property Timer refreshTimer: Timer {
        id: refreshTimer
        interval: 35
        onTriggered: {
            root.refreshQueued = false
            Hyprland.refreshWorkspaces()
            Hyprland.refreshMonitors()
            root.revision += 1
        }
    }

    Component.onCompleted: queueRefresh()

    property Connections hyprlandEvents: Connections {
        target: Hyprland

        function onRawEvent(event) {
            // Workspace, monitor, and client changes all influence either the
            // active-workspace indicator or its occupied state.
            const name = event.name || ""
            if (["workspace", "workspacev2", "focusedmon", "focusedmonv2",
                 "moveworkspace", "moveworkspacev2", "activespecial",
                 "openwindow", "openwindowv2", "closewindow", "closewindowv2",
                 "movewindow", "movewindowv2", "createworkspace", "destroyworkspace"].indexOf(name) !== -1)
                root.queueRefresh()
        }
    }
}
