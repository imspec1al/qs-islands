pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../" as Root

QtObject {
    id: history

    property var items: []           // full history for the Notifications page
    readonly property int maxItems: 100

    // Tracks what's been seen so the right-pill bell can show an unread
    // badge, similar to how wifi/bluetooth show their own live state.
    property real lastSeenTime: 0
    readonly property int unreadCount: items.filter(function (i) { return i.time > history.lastSeenTime }).length
    function markSeen() { lastSeenTime = Date.now() }

    // First non-empty line of a body, markup stripped (for the one-line toast).
    function _firstLine(text) {
        var lines = String(text || "").replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]*>/g, "")
            .replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").split("\n")
        for (var i = 0; i < lines.length; i++)
            if (lines[i].trim() !== "") return lines[i].trim()
        return ""
    }

    property NotificationServer server: NotificationServer {
        id: server
        keepOnReload: true

        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        imageSupported: true

        onNotification: function (notification) {
            notification.tracked = true

            var entry = {
                id: notification.id,
                appName: notification.appName || "Notification",
                summary: notification.summary || "",
                body: notification.body || "",
                icon: notification.appIcon || "",
                urgency: notification.urgency,
                time: Date.now()
            }

            var list = history.items.slice()
            list.unshift(entry)
            if (list.length > history.maxItems)
                list = list.slice(0, history.maxItems)
            history.items = list

            // Urgent notifications (e.g. urgency === NotificationUrgency.Critical)
            // jump the queue; everything else is a normal peek.
            var isCritical = notification.urgency === NotificationUrgency.Critical
            EventBus.push({
                type: "notification",
                priority: isCritical ? EventBus.priorityCritical : EventBus.priorityNotification,
                // The notification's own title; the sending app only fills in
                // when there is no title / no body to show under it.
                title: entry.summary !== "" ? entry.summary : entry.appName,
                subtitle: history._firstLine(entry.body) !== "" ? history._firstLine(entry.body)
                        : (entry.summary !== "" ? entry.appName : ""),
                icon: "notification",
                timeout: isCritical ? Root.Theme.eventTimeoutLong + 2500 : Root.Theme.eventTimeoutLong,
                data: entry
            })
        }
    }

    // Live number of notifications still on screen/tracked. ObjectModel's
    // `.values.length` isn't reactive on its own, so mirror it through the
    // model's change signal.
    property int activeCount: 0
    property Connections _trackedWatch: Connections {
        target: server.trackedNotifications
        function onValuesChanged() { history.activeCount = server.trackedNotifications.values.length }
    }
    Component.onCompleted: activeCount = server.trackedNotifications.values.length

    function clear() {
        // Copy first: dismissing removes entries from the live list, so
        // walking it directly skipped every other notification.
        var live = server.trackedNotifications.values.slice()
        for (var i = 0; i < live.length; ++i)
            live[i].dismiss()
        items = []
    }

    // The "click" action most apps register under the id "default".
    function defaultAction(n) {
        var acts = n && n.actions ? n.actions : []
        for (var i = 0; i < acts.length; i++)
            if (acts[i].identifier === "default") return acts[i]
        return null
    }
    function canOpen(n) {
        return defaultAction(n) !== null || (n && n.desktopEntry && n.desktopEntry !== "")
    }
    function openNotification(n) {
        var act = defaultAction(n)
        if (act) act.invoke()
        else if (n.desktopEntry) AppsService.launchApp(n.desktopEntry + ".desktop")
        closeNotification(n)
    }
    function closeNotification(n) {
        var id = n.id
        n.dismiss()
        dismiss(id)
    }

    function dismiss(id) {
        items = items.filter(function (i) { return i.id !== id })
    }
}

