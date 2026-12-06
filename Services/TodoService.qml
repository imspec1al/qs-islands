pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../" as Root

QtObject {
    id: todo

    // [{ id, text, done, createdAt, dueAt (ms epoch or 0 = none), reminded }]
    property var items: []

    readonly property int pendingCount: items.filter(function (i) { return !i.done }).length

    // Reminders can be one-shot (dueAt) or repeat on chosen weekdays
    // (repeat = [0..6], 0 = Sunday) at hour/minute (24h). For repeating
    // ones dueAt always holds the *next* occurrence and is advanced each
    // time it fires.
    //
    // add(text, dueAt)                     - old signature, still works
    // add(text, { dueAt, repeat, hour, minute })
    function add(text, opts) {
        text = (text || "").trim()
        if (text.length === 0) return
        if (typeof opts !== "object" || opts === null) opts = { dueAt: opts || 0 }
        var repeat = (opts.repeat || []).slice().sort()
        var hour = opts.hour !== undefined ? opts.hour : 9
        var minute = opts.minute !== undefined ? opts.minute : 0
        var dueAt = opts.dueAt || 0
        if (repeat.length > 0) dueAt = nextOccurrence(repeat, hour, minute, Date.now())
        var list = items.slice()
        list.push({
            id: Date.now() + "-" + Math.floor(Math.random() * 10000),
            text: text,
            done: false,
            createdAt: Date.now(),
            dueAt: dueAt,
            repeat: repeat,
            hour: hour,
            minute: minute,
            reminded: false
        })
        items = list
        save()
    }

    // First time strictly after `from` that falls on one of `days` at hour:minute.
    function nextOccurrence(days, hour, minute, from) {
        var base = new Date(from)
        for (var i = 0; i < 8; i++) {
            var d = new Date(base.getFullYear(), base.getMonth(), base.getDate() + i, hour, minute, 0, 0)
            if (days.indexOf(d.getDay()) !== -1 && d.getTime() > from) return d.getTime()
        }
        return 0
    }

    readonly property var dayShort: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    function repeatLabel(days) {
        if (!days || days.length === 0) return ""
        if (days.length === 7) return "Every day"
        if (days.length === 5 && [1, 2, 3, 4, 5].every(function (d) { return days.indexOf(d) !== -1 })) return "Weekdays"
        if (days.length === 2 && days.indexOf(0) !== -1 && days.indexOf(6) !== -1) return "Weekends"
        return days.map(function (d) { return dayShort[d] }).join(" ")
    }

    function toggle(id) {
        items = items.map(function (i) {
            return i.id === id ? Object.assign({}, i, { done: !i.done }) : i
        })
        save()
    }

    function remove(id) {
        items = items.filter(function (i) { return i.id !== id })
        save()
    }

    function clearCompleted() {
        items = items.filter(function (i) { return !i.done })
        save()
    }

    // Actually reminds you at the time you asked for, instead of a
    // checklist that just sits there - checked every 20s, which is
    // frequent enough to feel timely without polling hard.
    property Timer _reminderChecker: Timer {
        interval: 20000; running: true; repeat: true
        onTriggered: todo._checkDue()
    }

    // A short bell when a reminder goes off. pw-play/paplay both read the
    // freedesktop sound theme; whichever exists is used.
    readonly property string dingFile: "/usr/share/sounds/freedesktop/stereo/bell.oga"
    function svc_ding() {
        Quickshell.execDetached(["sh", "-c", "paplay \"$1\" 2>/dev/null || pw-play \"$1\" 2>/dev/null", "sh", dingFile])
    }

    function _checkDue() {
        var now = Date.now()
        var changed = false
        var list = todo.items.map(function (i) {
            if (!i.done && !i.reminded && i.dueAt && i.dueAt <= now) {
                changed = true
                todo.svc_ding()
                EventBus.push({
                    type: "reminder", priority: EventBus.priorityNotification,
                    title: "Reminder", subtitle: i.text,
                    icon: "reminder", timeout: Root.Theme.eventTimeoutLong, data: {}
                })
                // Repeating: roll forward to the next chosen weekday instead
                // of being spent.
                if (i.repeat && i.repeat.length > 0)
                    return Object.assign({}, i, { dueAt: todo.nextOccurrence(i.repeat, i.hour, i.minute, now), reminded: false })
                return Object.assign({}, i, { reminded: true })
            }
            return i
        })
        if (changed) { todo.items = list; todo.save() }
    }

    property Process _loadProc: Process {
        command: ["cat", Quickshell.env("HOME") + "/.config/quickshell-todos.json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(text)
                    if (Array.isArray(data)) todo.items = data
                } catch (e) {}
            }
        }
        Component.onCompleted: running = true
    }

    function save() {
        var jsonStr = JSON.stringify(items).replace(/'/g, "'\\''")
        _saveProc.command = ["sh", "-c", "echo '" + jsonStr + "' > " + Quickshell.env("HOME") + "/.config/quickshell-todos.json"]
        _saveProc.running = true
    }

    property Process _saveProc: Process {}
}
