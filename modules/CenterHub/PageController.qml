import QtQuick

QtObject {
    id: controller

    // Dashboard on the far left, app launcher on the far right.
    readonly property var pages: ["dashboard", "notifications", "media", "system", "wallpaper", "calendar", "search"]
    readonly property var icons: ({
        dashboard: "󰕮", notifications: "󰂚", media: "󰝚", system: "󰍛",
        wallpaper: "󰸉", calendar: "󰃭", search: "󰀻"
    })
    property string current: "dashboard"
    property string previous: "dashboard"
    // +1 when the last switch moved right, -1 when it moved left
    property int direction: 1

    function indexOf(name) { return pages.indexOf(name) }

    function goTo(name) {
        if (pages.indexOf(name) === -1 || name === current) return
        direction = pages.indexOf(name) > pages.indexOf(current) ? 1 : -1
        previous = current
        current = name
        // The touchpad gesture that caused this switch is spent: whatever is
        // left of it (and its momentum) must not scroll or flip the new page.
        touchLocked = true
    }

    function next() { goTo(pages[(indexOf(current) + 1) % pages.length]) }
    function prev() { goTo(pages[(indexOf(current) - 1 + pages.length) % pages.length]) }
    function reset() { current = "dashboard"; direction = -1 }

    // ---- touchpad gesture latch ----
    // After a page switch, touchpad events are swallowed until the fingers
    // have been quiet for a moment (a fresh gesture).
    property bool touchLocked: false
    property double lastTouch: 0
    // Call for every touchpad wheel event; true means "ignore this one".
    function touchBlocked(now) {
        var idle = now - lastTouch
        lastTouch = now
        if (touchLocked && idle > 240) touchLocked = false
        return touchLocked
    }
}
