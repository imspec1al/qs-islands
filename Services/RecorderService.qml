pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Screen recording through gpu-screen-recorder. State lives here (not in the
// picker) so the bar's recording pill, the launcher's `>record` command and
// the area picker all see the same thing.
//
//   qs -c island ipc call recordercustom start "[region] [sound] [mic]"   (toggles: stops if recording)
//   qs -c island ipc call recordercustom stop | togglePause
QtObject {
    id: rec

    property bool running: false
    property bool paused: false
    property real elapsed: 0           // seconds actually recorded (pauses excluded)
    // Audio sources: what the picker's toggles drive. Kept between recordings.
    property bool sound: false         // system audio (default output)
    property bool mic: false           // microphone (default input)

    // Asks the area picker to open in record mode.
    signal wantRegion()

    readonly property string elapsedText: {
        var s = Math.floor(elapsed), h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), x = s % 60
        var mm = (h > 0 && m < 10 ? "0" : "") + m, ss = (x < 10 ? "0" : "") + x
        return (h > 0 ? h + ":" : "") + mm + ":" + ss
    }

    function notify(summary, body, icon) {
        Quickshell.execDetached(["notify-send", "-a", "screenshot-tool", "-i", icon || "media-record", summary, body])
    }

    // region: "WxH+X+Y" in physical pixels, or "" for a whole output.
    function begin(region, output) {
        if (running) return
        var target = region !== "" ? "-w region -region " + region : "-w " + (output && output !== "" ? output : "screen")
        var parts = []
        if (sound) parts.push("default_output")
        if (mic) parts.push("default_input")
        var audio = parts.length > 0 ? "-a \"" + parts.join("|") + "\"" : ""
        // Record to mkv (survives a crash), then remux to mp4 when it ends.
        var cmd = 'mkdir -p "$HOME/Videos/Recordings"; f="$HOME/Videos/Recordings/recording_$(date +%Y%m%d_%H-%M-%S)"; ' +
            "gpu-screen-recorder " + target + " " + audio + ' -k hevc -q medium -f 60 -o "$f.mkv"; ' +
            '[ -s "$f.mkv" ] && ffmpeg -y -loglevel error -i "$f.mkv" -c copy "$f.mp4" && rm "$f.mkv"'
        _proc.command = ["sh", "-c", cmd]
        _proc.running = true
        elapsed = 0
        paused = false
        running = true
        notify("Recorder", "Recording started")
    }

    function start(args) {
        var a = (args || []).join(" ").toLowerCase()
        if (a.indexOf("sound") !== -1) sound = true
        if (a.indexOf("mic") !== -1) mic = true
        if (a.indexOf("region") !== -1) wantRegion()
        else begin("", "screen")
    }

    function stop() {
        if (!running) return
        // a paused recorder won't act on SIGINT until it is resumed
        if (paused) { Quickshell.execDetached(["killall", "-USR2", "gpu-screen-recorder"]); paused = false }
        Quickshell.execDetached(["sh", "-c", "sleep 0.15; killall -INT gpu-screen-recorder"])
    }

    function togglePause() {
        if (!running) return
        Quickshell.execDetached(["killall", "-USR2", "gpu-screen-recorder"])
        paused = !paused
    }

    property Process _proc: Process {
        onExited: {
            var was = rec.running
            rec.running = false
            rec.paused = false
            if (was) rec.notify("Recorder", "Recording stopped and saved")
        }
    }

    property Timer _tick: Timer {
        interval: 1000
        repeat: true
        running: rec.running && !rec.paused
        onTriggered: rec.elapsed++
    }

    // A recording that outlived a shell reload is picked up again.
    property Process _adopt: Process {
        running: true
        command: ["pidof", "gpu-screen-recorder"]
        onExited: function (code) {
            if (code === 0 && !rec.running) {
                rec.running = true
                rec._watch.running = true
            }
        }
    }
    property Process _watch: Process {
        command: ["sh", "-c", "while pidof gpu-screen-recorder >/dev/null; do sleep 1; done"]
        onExited: if (!rec._proc.running) { rec.running = false; rec.paused = false }
    }

    property IpcHandler _ipc: IpcHandler {
        target: "recordercustom"
        function start(args: string): void {
            if (rec.running) rec.stop()
            else rec.start(args.trim().length > 0 ? args.trim().split(/\s+/) : [])
        }
        function stop(): void { rec.stop() }
        function togglePause(): void { rec.togglePause() }
    }
}
