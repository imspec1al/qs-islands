pragma Singleton
import QtQuick
import Quickshell.Wayland

// The "event controller" from the spec. Anything that wants a brief peek
// in the center (new track, notification, charging state change, screenshot,
// device connect...) pushes an event here instead of touching the hub
// directly. This keeps priority/queueing logic in one place and stops the
// center from violently flipping between unrelated states.
QtObject {
    id: bus

    // Higher number = shown sooner. Ties preserve arrival order.
    readonly property int priorityCritical: 100   // battery critical, etc.
    readonly property int priorityNotification: 70
    readonly property int priorityDevice: 50      // usb/bt connect, charging start/stop
    readonly property int priorityMedia: 30
    readonly property int priorityInfo: 10         // screenshot taken, workspace change

    property var _queue: []
    property var currentEvent: null

    // True while a notification toast is on the island or still waiting its
    // turn. The notification satellite waits for this to clear, so the big
    // toast always shows first and the little island melts out afterwards.
    readonly property bool notificationPending:
        (currentEvent !== null && currentEvent.type === "notification")
        || _queue.some(function (e) { return e.type === "notification" })

    // Set by CenterHub while the user is actively browsing a page.
    // While true, low/medium priority events are held back instead of
    // ripping the current page away; only critical events interrupt.
    property bool hubBusy: false

    // Set (as a small ref-count) by any popover with a real text field open
    // - the wifi password box, the bluetooth PIN prompt, etc. The bar
    // window only requests keyboard focus from the compositor while this
    // is non-zero (see Bar.qml), so typing works in those fields without
    // the shell fighting other windows for keyboard focus the rest of the
    // time.
    property int keyboardRequests: 0
    readonly property bool needsKeyboardFocus: keyboardRequests > 0
    function requestKeyboard() { keyboardRequests += 1 }
    function releaseKeyboard() { keyboardRequests = Math.max(0, keyboardRequests - 1) }

    property Timer _timer: Timer {
        id: dismissTimer
        onTriggered: bus._finishCurrent()
    }

    // The current event is done: if another is waiting, swap straight to it
    // (so the island doesn't collapse and re-open between them; the view
    // crossfades the content); otherwise clear.
    function _finishCurrent() {
        if (_queue.length > 0) {
            var next = _queue[0]
            var isCritical = next.priority >= priorityCritical
            if (!(hubBusy && !isCritical)) {
                _queue = _queue.slice(1)
                currentEvent = next
                dismissTimer.interval = next.timeout
                dismissTimer.restart()
                return
            }
        }
        currentEvent = null
    }

    function push(event) {
        // event: { type, priority, title, subtitle, icon, timeout, data }
        if (event.priority === undefined)
            event.priority = priorityInfo
        if (event.timeout === undefined)
            event.timeout = 2600

        // Coalesce: if an event of the same type is already queued/current,
        // replace it rather than stacking duplicates (e.g. rapid volume-esque
        // media title updates).
        var q = _queue.filter(function (e) { return e.type !== event.type })
        q.push(event)
        q.sort(function (a, b) { return b.priority - a.priority })
        _queue = q

        _advance()
    }

    function _advance() {
        if (currentEvent !== null)
            return
        if (_queue.length === 0)
            return

        var next = _queue[0]
        var isCritical = next.priority >= priorityCritical

        if (hubBusy && !isCritical) {
            // Leave it queued; a subtle indicator dot can read _queue.length
            // instead of yanking the user's current page away.
            return
        }

        _queue = _queue.slice(1)
        currentEvent = next
        dismissTimer.interval = next.timeout
        dismissTimer.restart()
    }

    function dismiss() {
        dismissTimer.stop()
        _finishCurrent()
    }

    function pendingCount() {
        return _queue.length
    }

    // ---- value peeks (volume / brightness / warmth) ----
    // A lighter-weight sibling to the event queue above, specifically for
    // "something changed, briefly show the current level" - volume,
    // brightness, warmth. These deliberately do NOT go through the
    // priority queue: they don't need to interrupt a notification, they
    // don't need to be remembered while the hub is busy, and - critically -
    // the compact pill shows them in place, at its normal compact size,
    // rather than growing into the "event" shape the way a bluetooth/wifi
    // connect toast does.
    property var valuePeek: null   // { type, level, muted?, icon }

    property Timer _valueTimer: Timer {
        interval: 1300
        onTriggered: bus.valuePeek = null
    }

    // What the island actually *displays* for a peek. Equal to valuePeek,
    // except that in fullscreen it lingers a moment after valuePeek clears
    // so the island can slide away still showing the volume/brightness bar
    // instead of flipping back to the window title mid-slide.
    property var valuePeekShown: null
    onValuePeekChanged: {
        if (valuePeek !== null) { valuePeekShown = valuePeek; _peekHold.stop() }
        else if (fullscreenActive) _peekHold.restart()
        else valuePeekShown = null
    }
    property Timer _peekHold: Timer {
        interval: 700
        onTriggered: bus.valuePeekShown = null
    }

    function pushValue(v) {
        // Immediate, even over a fullscreen window: Bar.qml promotes the
        // window to the overlay layer the same instant valuePeek is set and
        // slides only the center island down from the top edge.
        valuePeek = v
        _valueTimer.restart()
    }

    // Whether the currently-active window is fullscreen. A normal top-layer
    // bar sits *underneath* a fullscreen window, so Bar.qml uses this to
    // (a) hide the side pills and park the center island above the screen
    // edge while fullscreen, and (b) slide just the island in over the top
    // of the game the moment an event / value peek / reminder arrives.
    readonly property bool fullscreenActive: !!(ToplevelManager.activeToplevel
        && ToplevelManager.activeToplevel.fullscreen === true)

    // ---- IPC-triggered panel control ----
    // Bar.qml is per-monitor (one instance per screen via Variants), so
    // IPC handlers live once in shell.qml and broadcast through here
    // instead of needing to know which Bar instance to reach into.
    signal ipcOpenHubPage(string name)
    signal ipcToggleSection(string name)

    function openHubPage(name) { ipcOpenHubPage(name) }
    function toggleSection(name) { ipcToggleSection(name) }
}
