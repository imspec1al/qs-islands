pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Controls hyprsunset (Hyprland's built-in blue-light filter) at runtime
// via `hyprctl hyprsunset ...`. hyprsunset has no "get current temperature"
// query (there isn't one to ask for), so this tracks the value locally -
// it always starts back at neutral (6500K / "identity") each shell restart
// rather than trying to read back a value that isn't exposed anywhere.
QtObject {
    id: warmth

    readonly property int minK: 2500   // warmest
    readonly property int maxK: 6500   // neutral / filter off
    property int temperature: maxK

    // Previously this flipped to false (permanently hiding the whole
    // warmth section) the moment a single `hyprctl hyprsunset ...` call
    // exited non-zero - which happens transiently for completely benign
    // reasons (hyprsunset's IPC socket not being ready yet right after
    // login, a request landing while it's still starting up, etc). That's
    // exactly why the bar would "just disappear after clicking it": the
    // very first click could easily race hyprsunset's startup, one
    // non-zero exit hid the control forever, and it never got a chance to
    // come back even though every subsequent call would have succeeded.
    // Availability is now decided once, up front, by actually checking
    // whether hyprsunset is running - not inferred from whatever happened
    // to be the outcome of the most recent click.
    property bool available: true
    property bool _checked: false

    function setTemperature(k) {
        k = Math.max(minK, Math.min(maxK, Math.round(k)))
        temperature = k
        EventBus.pushValue({ type: "warmth", level: (maxK - k) / (maxK - minK), icon: "warmth" })
        _setProc.command = (k >= maxK)
            ? ["hyprctl", "hyprsunset", "identity"]
            : ["hyprctl", "hyprsunset", "temperature", String(k)]
        _setProc.running = true
    }

    property Process _detectProc: Process {
        command: ["sh", "-c", "pgrep -x hyprsunset >/dev/null 2>&1 && echo yes || echo no"]
        stdout: StdioCollector {
            onStreamFinished: {
                warmth._checked = true
                warmth.available = text.trim() === "yes"
            }
        }
    }

    // A failed set call is logged (visible via `qs -c <config> log`) but
    // no longer used as a signal to hide the control - only the one-time
    // startup detection above decides that.
    property Process _setProc: Process {
        onExited: function (code) {
            if (code !== 0)
                console.warn("WarmthService: hyprctl hyprsunset call failed (exit " + code + ")")
        }
    }

    Component.onCompleted: _detectProc.running = true
}
