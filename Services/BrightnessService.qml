pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Brightness for every active monitor.
//   laptop panel      -> brightnessctl (kernel backlight; udev tells us about changes)
//   external monitors -> ddcutil (DDC/CI over I2C). Reads/writes are slow
//                        (~1s) so they only happen while the panel is open,
//                        and writes are debounced and sent one at a time.
// `percent` / `setPercent` keep their old meaning (the primary display) so
// the bar's volume-style peek, IPC and the launcher's >bright still work.
QtObject {
    id: brightness

    // The primary display's level, 0..1 (backlight if there is one).
    property real percent: 1.0
    property bool available: true

    // [{ name, label, kind: "backlight"|"ddc", bus, percent (0..1), max, ready }]
    property var monitors: []
    property bool _panelOpen: false

    function setPanelVisible(v) {
        _panelOpen = v
        if (v) { refreshMonitors(); refreshDdc() }
    }

    // ------------------------------------------------------------------
    // monitor discovery
    // ------------------------------------------------------------------
    property var _hypr: []              // [{ name, desc }] active outputs
    property var _ddcByConnector: ({})  // "HDMI-A-1" -> bus number
    property bool _ddcDetected: false

    function refreshMonitors() { _hyprProc.running = true }

    property Process _hyprProc: Process {
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    brightness._hypr = JSON.parse(text).map(function (m) {
                        return { name: m.name, desc: ((m.make || "") + " " + (m.model || "")).trim() || m.description || m.name }
                    })
                } catch (e) { brightness._hypr = [] }
                if (!brightness._ddcDetected && !brightness._ddcDetectProc.running) brightness._ddcDetectProc.running = true
                brightness._rebuild()
            }
        }
    }

    // `ddcutil detect` takes a few seconds and only needs to run once (and
    // again if the set of outputs changes), so it's cached.
    property Process _ddcDetectProc: Process {
        command: ["ddcutil", "detect"]
        stdout: StdioCollector {
            onStreamFinished: {
                var map = {}
                var block = text.split(/\n(?=Display \d|Invalid display)/)
                block.forEach(function (b) {
                    if (/Invalid display|does not support DDC/.test(b)) return
                    var bus = b.match(/I2C bus:\s+\/dev\/i2c-(\d+)/)
                    var conn = b.match(/DRM_connector:\s+card\d+-(\S+)/)
                    if (bus && conn) map[conn[1]] = parseInt(bus[1])
                })
                brightness._ddcByConnector = map
                brightness._ddcDetected = true
                brightness._rebuild()
                if (brightness._panelOpen) brightness.refreshDdc()
            }
        }
    }

    function _rebuild() {
        var list = []
        var old = {}
        monitors.forEach(function (m) { old[m.name] = m })
        _hypr.forEach(function (h) {
            var prev = old[h.name]
            if (/^eDP|^LVDS/.test(h.name) && backlightAvailable) {
                list.push({ name: h.name, label: "Built-in display", kind: "backlight", bus: -1,
                            percent: percent, max: 100, ready: true })
            } else if (_ddcByConnector[h.name] !== undefined) {
                list.push({ name: h.name, label: h.desc, kind: "ddc", bus: _ddcByConnector[h.name],
                            percent: prev ? prev.percent : 0, max: prev ? prev.max : 100, ready: prev ? prev.ready : false })
            } else {
                list.push({ name: h.name, label: h.desc, kind: "none", bus: -1, percent: 0, max: 100, ready: false })
            }
        })
        // The laptop panel is always listed when a backlight exists, even if
        // Hyprland isn't reporting it as an active output right now (e.g. it is
        // mirrored or the lid is closed) - it still has a brightness setting.
        if (backlightAvailable && !list.some(function (m) { return m.kind === "backlight" }))
            list.unshift({ name: "backlight", label: "Built-in display", kind: "backlight", bus: -1,
                           percent: percent, max: 100, ready: true })
        monitors = list
        // Stable list of names for UI Repeaters: it only changes when the set
        // of monitors does, so delegates (and a slider being dragged) survive
        // value updates.
        var sig = JSON.stringify(list.map(function (m) { return [m.name, m.kind, m.label] }))
        if (sig !== _keySig) { _keySig = sig; monitorKeys = list.map(function (m) { return m.name }) }
    }
    property string _keySig: ""
    property var monitorKeys: []
    function monitorInfo(name) {
        return monitors.filter(function (m) { return m.name === name })[0]
            || { name: name, label: name, kind: "none", percent: 0, ready: false }
    }

    property bool backlightAvailable: true

    // ------------------------------------------------------------------
    // reading DDC values (only while the panel is open)
    // ------------------------------------------------------------------
    property var _readQueue: []
    function refreshDdc() {
        _readQueue = monitors.filter(function (m) { return m.kind === "ddc" }).map(function (m) { return m.name })
        _readNext()
    }
    function _readNext() {
        if (_ddcReadProc.running || _readQueue.length === 0) return
        var name = _readQueue[0]
        _readQueue = _readQueue.slice(1)
        var m = monitors.filter(function (x) { return x.name === name })[0]
        if (!m) { _readNext(); return }
        _ddcReadProc.monName = name
        _ddcReadProc.command = ["ddcutil", "--bus", String(m.bus), "getvcp", "10", "--brief"]
        _ddcReadProc.running = true
    }
    property Process _ddcReadProc: Process {
        property string monName: ""
        stdout: StdioCollector {
            onStreamFinished: {
                // "VCP 10 C 50 100"
                var m = text.match(/VCP\s+10\s+C\s+(\d+)\s+(\d+)/)
                if (m) {
                    var cur = parseInt(m[1]), max = parseInt(m[2])
                    brightness._patch(_ddcReadProc.monName, { percent: max > 0 ? cur / max : 0, max: max, ready: true })
                }
            }
        }
        onExited: brightness._readNext()
    }

    function _patch(name, fields) {
        monitors = monitors.map(function (m) { return m.name === name ? Object.assign({}, m, fields) : m })
    }

    // ------------------------------------------------------------------
    // writing
    // ------------------------------------------------------------------
    property var _pendingDdc: ({})      // name -> 0..1, latest wins
    property var _writeQueue: []
    property Timer _ddcDebounce: Timer {
        interval: 220
        onTriggered: {
            var q = brightness._writeQueue.slice()
            Object.keys(brightness._pendingDdc).forEach(function (n) {
                q = q.filter(function (x) { return x.name !== n })
                q.push({ name: n, v: brightness._pendingDdc[n] })
            })
            brightness._pendingDdc = ({})
            brightness._writeQueue = q
            brightness._writeNext()
        }
    }
    function _writeNext() {
        if (_ddcWriteProc.running || _writeQueue.length === 0) return
        var job = _writeQueue[0]
        _writeQueue = _writeQueue.slice(1)
        var m = monitors.filter(function (x) { return x.name === job.name })[0]
        if (!m) { _writeNext(); return }
        _ddcWriteProc.command = ["ddcutil", "--bus", String(m.bus), "--noverify", "setvcp", "10",
                                 String(Math.round(job.v * m.max))]
        _ddcWriteProc.running = true
    }
    property Process _ddcWriteProc: Process { onExited: brightness._writeNext() }

    // Set one monitor by name (0..1).
    function setMonitor(name, v) {
        var m = monitors.filter(function (x) { return x.name === name })[0]
        if (!m) return
        v = Math.max(m.kind === "ddc" ? 0 : 0.02, Math.min(1, v))
        if (m.kind === "backlight") {
            setPercent(v)
        } else if (m.kind === "ddc") {
            _patch(name, { percent: v })
            var p = Object.assign({}, _pendingDdc); p[name] = v; _pendingDdc = p
            _ddcDebounce.restart()
        }
    }
    function setAll(v) { monitors.forEach(function (m) { if (m.kind !== "none") setMonitor(m.name, v) }) }

    // ------------------------------------------------------------------
    // laptop backlight (unchanged behaviour)
    // ------------------------------------------------------------------
    // `brightnessctl` has no watch mode, but the kernel announces every
    // backlight change as a udev event - watching that makes key presses
    // show up instantly instead of at the next poll.
    property Process _udevWatch: Process {
        command: ["sh", "-c", "udevadm monitor --udev --subsystem-match=backlight 2>/dev/null"]
        running: true
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function (line) {
                if (/UDEV/.test(line)) brightness.refresh()
            }
        }
        onExited: _rewatchTimer.restart()
    }
    property Timer _rewatchTimer: Timer {
        interval: 3000
        onTriggered: brightness._udevWatch.running = true
    }
    property Timer _poller: Timer {
        interval: 8000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: brightness.refresh()
    }
    property Timer _setDebounce: Timer {
        interval: 50
        repeat: false
        onTriggered: {
            _setProc.command = ["brightnessctl", "set", Math.round(brightness.percent * 100) + "%"]
            _setProc.running = true
        }
    }

    function refresh() {
        if (!_setDebounce.running && !_setProc.running)
            _statusProc.running = true
    }

    function setPercent(v) {
        v = Math.max(0.02, Math.min(1.0, v))
        percent = v
        _patchBacklight(v)
        _setDebounce.restart()
    }
    function _patchBacklight(v) {
        monitors = monitors.map(function (m) { return m.kind === "backlight" ? Object.assign({}, m, { percent: v }) : m })
    }

    property Process _statusProc: Process {
        command: ["sh", "-c", "brightnessctl -m 2>/dev/null | cut -d, -f4 | tr -d '%' || echo ''"]
        stdout: StdioCollector {
            onStreamFinished: {
                var v = parseFloat(text.trim())
                if (!isNaN(v)) {
                    var newPercent = v / 100
                    if (Math.abs(newPercent - brightness.percent) > 0.002)
                        EventBus.pushValue({ type: "brightness", level: newPercent, icon: "brightness" })
                    brightness.percent = newPercent
                    brightness.available = true
                    var wasAvailable = brightness.backlightAvailable
                    brightness.backlightAvailable = true
                    brightness._patchBacklight(newPercent)
                    if (!wasAvailable || !brightness.monitors.some(function (m) { return m.kind === "backlight" })) brightness._rebuild()
                } else {
                    brightness.available = false
                    brightness.backlightAvailable = false
                }
            }
        }
    }

    property Process _setProc: Process {}
    Component.onCompleted: refreshMonitors()
}
