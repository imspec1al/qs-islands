pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../" as Root

QtObject {
    id: audio

    property real volume: 0.5
    property bool muted: false
    property string sinkName: ""

    property real micVolume: 0.5
    property bool micMuted: false
    property string sourceName: ""

    // [{ id, name, isDefault }] - populated from `wpctl status`.
    property var sinks: []
    property var sources: []

    // `pactl subscribe` (works against pipewire-pulse the same as real
    // PulseAudio) streams a line the instant *anything* about a sink/source
    // changes - including volume changed by a media key, by another app,
    // or by hardware buttons, none of which this shell itself triggered.
    // That's the fix for the slider only catching up "after like 3
    // seconds": previously the only way a media-key volume change could
    // ever reach the UI was the next tick of a fixed 2s poll (worst case
    // just under 2s after the key press, plus however long a refresh
    // already in flight took to finish) - now it's reflected on the very
    // next event, typically within a few ms. The old fixed-interval poll
    // is kept, just slowed way down, purely as a safety net in case the
    // subscribe stream itself ever dies or misses something.
    property Process _subscribeProc: Process {
        command: ["pactl", "subscribe"]
        running: true
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function (line) {
                if (/on sink|on source/.test(line)) audio.refresh()
            }
        }
        onExited: _resubscribeTimer.restart()
    }
    // If pactl subscribe exits (pipewire-pulse restarted, etc), try again
    // after a short delay instead of silently falling back to poll-only
    // forever.
    property Timer _resubscribeTimer: Timer {
        interval: 3000
        onTriggered: audio._subscribeProc.running = true
    }

    property Timer _poller: Timer {
        interval: 10000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: audio.refresh()
    }

    // Device list changes far less often than volume, so it's kept on its
    // own slower poll instead of hitting `wpctl status` every 2s too.
    property Timer _devicePoller: Timer {
        interval: 4000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: audio.refreshDevices()
    }

    property Timer _setDebounce: Timer {
        interval: 50
        repeat: false
        onTriggered: {
            _setProc.command = ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", audio.volume.toFixed(2)]
            _setProc.running = true
        }
    }

    property Timer _setMicDebounce: Timer {
        interval: 50
        repeat: false
        onTriggered: {
            _setMicProc.command = ["wpctl", "set-volume", "@DEFAULT_AUDIO_SOURCE@", audio.micVolume.toFixed(2)]
            _setMicProc.running = true
        }
    }

    function refresh() {
        if (!_setDebounce.running && !_setProc.running)
            _statusProc.running = true
        if (!_setMicDebounce.running && !_setMicProc.running)
            _micStatusProc.running = true
    }

    function refreshDevices() {
        _deviceProc.running = true
    }

    function setVolume(v) {
        v = Math.max(0, Math.min(1.5, v))
        volume = v
        _setDebounce.restart()
    }

    function setMicVolume(v) {
        v = Math.max(0, Math.min(1.5, v))
        micVolume = v
        _setMicDebounce.restart()
    }

    function toggleMute() {
        muted = !muted
        _muteProc.command = ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]
        _muteProc.running = true
    }

    function toggleMicMute() {
        micMuted = !micMuted
        _micMuteProc.command = ["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]
        _micMuteProc.running = true
    }

    // Flip the checkmark right away instead of waiting on wpctl, then let
    // the real state confirm it.
    function setDefaultSink(id) {
        sinks = sinks.map(function (d) { return Object.assign({}, d, { isDefault: String(d.id) === String(id) }) })
        _switchProc.command = ["pactl", "set-default-sink", String(id)]
        _switchProc.running = true
    }

    function setDefaultSource(id) {
        sources = sources.map(function (d) { return Object.assign({}, d, { isDefault: String(d.id) === String(id) }) })
        _switchProc.command = ["pactl", "set-default-source", String(id)]
        _switchProc.running = true
    }

    property Process _statusProc: Process {
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: StdioCollector {
            onStreamFinished: {
                var m = text.match(/Volume:\s*([0-9.]+)/)
                var newMuted = /MUTED/.test(text)
                if (m) {
                    var newVol = parseFloat(m[1])
                    if (Math.abs(newVol - audio.volume) > 0.002 || newMuted !== audio.muted)
                        EventBus.pushValue({ type: "volume", level: Math.min(1, newVol), muted: newMuted, icon: "volume" })
                    audio.volume = newVol
                }
                audio.muted = newMuted
            }
        }
    }

    property Process _micStatusProc: Process {
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"]
        stdout: StdioCollector {
            onStreamFinished: {
                var m = text.match(/Volume:\s*([0-9.]+)/)
                if (m) audio.micVolume = parseFloat(m[1])
                audio.micMuted = /MUTED/.test(text)
            }
        }
    }

    // Devices come from pactl's JSON listing rather than `wpctl status`:
    // wpctl's tree only shows hardware nodes, so virtual sources such as a
    // noise-cancelling filter-chain mic (rnnoise, EasyEffects, ...) never
    // appeared in the microphone list. pactl sees every real and virtual
    // sink/source. ids are the pulse *names*; display text is the description.
    property Process _deviceProc: Process {
        command: ["sh", "-c",
            "pactl -f json list sinks 2>/dev/null; echo '@@SPLIT@@'; " +
            "pactl -f json list sources 2>/dev/null; echo '@@SPLIT@@'; " +
            "pactl get-default-sink 2>/dev/null; echo '@@SPLIT@@'; " +
            "pactl get-default-source 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                var parts = text.split("@@SPLIT@@")
                var defSinkName = (parts[2] || "").trim()
                var defSrcName = (parts[3] || "").trim()
                function parse(chunk, isSource, def) {
                    var out = []
                    try {
                        var arr = JSON.parse((chunk || "[]").trim() || "[]")
                        arr.forEach(function (d) {
                            // skip "Monitor of ..." loopbacks of outputs
                            if (isSource && (d.monitor_source === undefined && /\.monitor$/.test(d.name))) return
                            if (isSource && d.properties && d.properties["device.class"] === "monitor") return
                            out.push({ id: d.name, name: d.description || d.name, isDefault: d.name === def })
                        })
                    } catch (e) {}
                    return out
                }
                audio.sinks = parse(parts[0], false, defSinkName)
                audio.sources = parse(parts[1], true, defSrcName)
                var defSink = audio.sinks.filter(function (d) { return d.isDefault })[0]
                var defSrc = audio.sources.filter(function (d) { return d.isDefault })[0]
                audio.sinkName = defSink ? defSink.name : ""
                audio.sourceName = defSrc ? defSrc.name : ""
            }
        }
    }

    property Process _setProc: Process {}
    property Process _setMicProc: Process {}
    property Process _muteProc: Process { onExited: audio.refresh() }
    property Process _micMuteProc: Process { onExited: audio.refresh() }
    property Process _switchProc: Process { onExited: { audio.refresh(); audio.refreshDevices() } }
}


