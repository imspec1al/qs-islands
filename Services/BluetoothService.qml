pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../" as Root

QtObject {
    id: bt

    property bool powered: false
    property bool connected: false
    property string connectedDeviceName: ""
    property var devices: []   // [{mac, name, connected, paired}]
    property bool discovering: false

    // A pending pairing request surfaced by the agent process below, or
    // null when nothing is waiting. { kind: "confirm"|"pin", text }
    property var pairingRequest: null

    property bool _prevConnected: false
    property var _discovered: []

    // Per-device UI state keyed by MAC: "connecting" | "disconnecting" |
    // "pairing" | "failed". Shown instantly on click instead of waiting up
    // to a full poll for BlueZ's answer, which is what made rows look wrong.
    property var busy: ({})
    property string lastError: ""

    function _setBusy(mac, state) {
        var b = Object.assign({}, busy)
        if (state) b[mac] = state; else delete b[mac]
        busy = b
        if (state && state !== "failed") _busyTimeout.restart()
    }
    // Safety net so a lost reply can never leave a row stuck on "connecting".
    property Timer _busyTimeout: Timer {
        interval: 20000
        onTriggered: { bt.busy = ({}); bt.refresh() }
    }
    // BlueZ reports Connected/Paired a beat after the command returns, so
    // re-poll shortly after any action rather than only every 6s.
    property Timer _settle: Timer {
        interval: 1200
        property int rounds: 0
        repeat: true
        onTriggered: { bt.refresh(); if (++rounds >= 3) { stop(); rounds = 0 } }
    }
    function _afterAction() { _settle.rounds = 0; _settle.restart(); refresh() }

    property Timer _poller: Timer {
        interval: 6000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: bt.refresh()
    }

    function refresh() { _statusProc.running = true }

    function toggle() {
        _toggleProc.command = ["bluetoothctl", "power", powered ? "off" : "on"]
        _toggleProc.running = true
    }

    // Real background discovery, driven through the persistent agent
    // process below instead of the old "one fixed 4-second burst per
    // hover" behaviour. That old version fired a full `bluetoothctl scan
    // on` cycle *every time the mouse passed over the icon*, which -
    // alongside the wifi rescan bug in NetworkService - was a steady
    // source of extra radio traffic and almost certainly what was causing
    // the Bluetooth crackle. Discovery is now only started when the user
    // explicitly asks for it from the panel.
    function startDiscovery() {
        if (!powered) return
        discovering = true
        _agent.send("scan on")
    }

    function stopDiscovery() {
        discovering = false
        _agent.send("scan off")
    }

    function connectDevice(mac) {
        _setBusy(mac, "connecting")
        lastError = ""
        _connProc.mac = mac
        _connProc.verb = "connect"
        _connProc.command = ["bluetoothctl", "--timeout", "20", "connect", mac]
        _connProc.running = true
    }

    function disconnectDevice(mac) {
        _setBusy(mac, "disconnecting")
        _connProc.mac = mac
        _connProc.verb = "disconnect"
        _connProc.command = ["bluetoothctl", "--timeout", "10", "disconnect", mac]
        _connProc.running = true
    }

    function pairDevice(mac) {
        _setBusy(mac, "pairing")
        lastError = ""
        // Trust first so the device can reconnect by itself later, then
        // pair + connect through the agent so passkey prompts reach us.
        _agent.send("trust " + mac)
        _agent.send("pair " + mac)
    }

    function trustDevice(mac) {
        _actionProc.command = ["bluetoothctl", "trust", mac]
        _actionProc.running = true
    }

    function forgetDevice(mac) {
        _actionProc.command = ["bluetoothctl", "remove", mac]
        _actionProc.running = true
    }

    // Answers a pending pairing prompt raised by the agent (passkey
    // confirm / PIN request). `accept` false always sends "no".
    function respondToPairing(accept, pinText) {
        if (!pairingRequest) return
        if (pairingRequest.kind === "pin" && accept) {
            _agent.send(pinText || "")
        } else {
            _agent.send(accept ? "yes" : "no")
        }
        pairingRequest = null
    }

    function _parseDeviceLine(l) {
        // "Device AA:BB:CC:DD:EE:FF Some Name"
        var m = l.match(/^Device\s+(\S+)\s+(.*)$/)
        return m ? { mac: m[1], name: m[2] } : null
    }

    // Reads every device BlueZ knows about and keeps the raw Paired /
    // Bonded / Connected flags separate, instead of assuming "listed under
    // Paired" and "Connected: yes" can't disagree. A device only counts as
    // connected when it is actually bonded with *this* adapter; something
    // merely holding a link without a bond shows as "not paired".
    property Process _statusProc: Process {
        command: ["sh", "-c",
            "bluetoothctl show 2>/dev/null | grep -E 'Powered|Discovering'; echo ---; " +
            "bluetoothctl devices 2>/dev/null | while read -r _ mac name; do " +
            "  info=$(bluetoothctl info \"$mac\" 2>/dev/null); " +
            "  f() { printf '%s' \"$info\" | grep -qE \"^[[:space:]]*$1: yes\" && printf yes || printf no; }; " +
            "  printf '%s\\t%s\\t%s\\t%s\\t%s\\t%s\\n' \"$mac\" \"$name\" \"$(f Paired)\" \"$(f Bonded)\" \"$(f Connected)\" \"$(f Trusted)\"; " +
            "done"]
        stdout: StdioCollector {
            onStreamFinished: {
                var chunks = text.split("---")
                var head = (chunks[0] || "")
                bt.powered = /Powered:\s*yes/.test(head)

                var lines = (chunks[1] || "").split("\n").filter(function (l) { return l.length > 0 })
                var discoveredMacs = {}
                bt._discovered.forEach(function (d) { discoveredMacs[d.mac] = d })

                var list = []
                var seen = {}
                lines.forEach(function (l) {
                    var p = l.split("\t")
                    if (p.length < 6 || seen[p[0]]) return
                    var paired = p[2] === "yes" || p[3] === "yes"
                    var link = p[4] === "yes"
                    // Cached never-paired devices from past scans are noise;
                    // only show them while they're being discovered or if
                    // they're actually holding a link right now.
                    if (!paired && !link && !discoveredMacs[p[0]]) return
                    seen[p[0]] = true
                    list.push({ mac: p[0], name: p[1], paired: paired, trusted: p[5] === "yes",
                                connected: paired && link, linkOnly: !paired && link })
                })
                bt._discovered.forEach(function (d) {
                    if (seen[d.mac]) return
                    seen[d.mac] = true
                    list.push({ mac: d.mac, name: d.name, paired: false, trusted: false, connected: false, linkOnly: false })
                })

                // Duplicate display names (two "Xbox Wireless Controller"s)
                // get the tail of their address so you can tell them apart.
                var counts = {}
                list.forEach(function (d) { counts[d.name] = (counts[d.name] || 0) + 1 })
                list.forEach(function (d) {
                    d.label = counts[d.name] > 1 ? d.name + "  ·  " + d.mac.slice(-5) : d.name
                    d.pending = bt.busy[d.mac] || ""
                })
                // Connected first, then paired, then nearby; stable by name.
                list.sort(function (a, b) {
                    var ra = a.connected ? 0 : (a.paired ? 1 : 2), rb = b.connected ? 0 : (b.paired ? 1 : 2)
                    return ra !== rb ? ra - rb : a.name.localeCompare(b.name)
                })
                // Only swap the model when something visible changed, so rows
                // (and any hover/ripple on them) aren't rebuilt every poll.
                var sig = function (l) { return JSON.stringify(l.map(function (d) { return [d.mac, d.label, d.paired, d.connected, d.linkOnly, d.pending] })) }
                bt._checkExpect(list)
                list.forEach(function (d) { d.pending = bt.busy[d.mac] || "" })
                if (sig(list) !== sig(bt.devices)) bt.devices = list
                bt.discovering = /Discovering:\s*yes/.test(head)

                var connectedDevices = list.filter(function (d) { return d.connected })
                bt.connected = connectedDevices.length > 0
                bt.connectedDeviceName = bt.connected ? connectedDevices[0].name : ""

                if (bt.connected && !bt._prevConnected) {
                    EventBus.push({
                        type: "bluetooth", priority: EventBus.priorityDevice,
                        title: "Bluetooth connected", subtitle: bt.connectedDeviceName,
                        icon: "bluetooth", timeout: Root.Theme.eventTimeoutShort, data: {}
                    })
                } else if (!bt.connected && bt._prevConnected) {
                    EventBus.push({
                        type: "bluetooth", priority: EventBus.priorityDevice,
                        title: "Bluetooth disconnected", subtitle: "",
                        icon: "bluetooth-off", timeout: Root.Theme.eventTimeoutShort, data: {}
                    })
                }
                bt._prevConnected = bt.connected
            }
        }
    }

    // connect / disconnect run as their own short-lived process. Whether it
    // *worked* is decided by what BlueZ reports afterwards (see _checkExpect):
    // the text bluetoothctl prints varies between versions and timeouts, which
    // is what made a clean disconnect show up as "failed".
    property var _expect: null      // { mac, connected: bool, tries }
    property Process _connProc: Process {
        property string mac: ""
        property string verb: ""
        onExited: {
            bt._expect = { mac: mac, connected: verb !== "disconnect", tries: 0 }
            bt._afterAction()
        }
    }

    // Called with every fresh device list.
    function _checkExpect(list) {
        if (!_expect) return
        var d = list.filter(function (x) { return x.mac === _expect.mac })[0]
        var now = d ? !!d.connected : false
        if (now === _expect.connected) {
            _setBusy(_expect.mac, "")
            lastError = ""
            _expect = null
            return
        }
        _expect.tries += 1
        if (_expect.tries >= 4) {     // ~5s of polling, still not in the expected state
            var mac = _expect.mac, verbConnect = _expect.connected
            _expect = null
            _setBusy(mac, "failed")
            lastError = verbConnect ? "Couldn't connect - is it on and in range?" : "Couldn't disconnect"
            failClear.mac = mac
            failClear.restart()
        }
    }
    property Timer failClear: Timer {
        interval: 3500
        property string mac: ""
        onTriggered: { bt._setBusy(mac, ""); bt.lastError = ""; bt.refresh() }
    }

    // A single long-lived, interactive `bluetoothctl` process instead of a
    // fresh one-shot process per action. This is what lets us actually:
    //  (a) register as the pairing agent so passkey/PIN prompts surface at
    //      all, instead of bluetoothctl auto-rejecting them with no agent
    //      registered, and
    //  (b) stream `[NEW] Device ...` lines while `scan on` is active, for
    //      real continuous discovery instead of one fixed-length burst.
    property Process _agent: Process {
        id: agentProc
        command: ["bluetoothctl"]
        running: true
        stdinEnabled: true

        function send(line) { agentProc.write(line + "\n") }

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function (line) {
                // Strip ANSI colour codes bluetoothctl likes to emit.
                var l = line.replace(/\x1b\[[0-9;]*m/g, "").trim()
                if (l.length === 0) return

                var newDev = l.match(/\[NEW\]\s+Device\s+(\S+)\s+(.*)$/)
                if (newDev) {
                    var d = { mac: newDev[1], name: newDev[2] }
                    var arr = bt._discovered.slice()
                    if (!arr.some(function (x) { return x.mac === d.mac })) {
                        arr.push(d)
                        bt._discovered = arr
                        bt.refresh()
                    }
                    return
                }

                var gone = l.match(/\[DEL\]\s+Device\s+(\S+)/)
                if (gone) {
                    bt._discovered = bt._discovered.filter(function (x) { return x.mac !== gone[1] })
                    bt.refresh()
                    return
                }

                var confirm = l.match(/Confirm passkey\s+(\d+)/)
                if (confirm) {
                    bt.pairingRequest = { kind: "confirm", text: "Confirm passkey " + confirm[1] + "?" }
                    return
                }
                if (/Request confirmation/.test(l)) {
                    bt.pairingRequest = { kind: "confirm", text: "Confirm pairing?" }
                    return
                }
                if (/Request PIN code/.test(l) || /Enter PIN code/.test(l)) {
                    bt.pairingRequest = { kind: "pin", text: "Enter PIN code" }
                    return
                }
                if (/Pairing successful/.test(l)) {
                    bt.pairingRequest = null
                    // Pairing alone doesn't connect; finish the job.
                    var pm = Object.keys(bt.busy).filter(function (k) { return bt.busy[k] === "pairing" })
                    pm.forEach(function (mac) { bt._setBusy(mac, ""); bt.connectDevice(mac) })
                    bt.refresh()
                    return
                }
                if (/Failed to pair|AuthenticationFailed|AuthenticationCanceled|AuthenticationTimeout/.test(l)) {
                    bt.pairingRequest = null
                    Object.keys(bt.busy).filter(function (k) { return bt.busy[k] === "pairing" }).forEach(function (mac) {
                        bt._setBusy(mac, "failed")
                        bt.lastError = "Pairing failed"
                        failClear.mac = mac
                        failClear.restart()
                    })
                    bt.refresh()
                    return
                }

                // bluetoothctl streams `[CHG] Device AA:BB:.. Connected: no`
                // the instant BlueZ's own D-Bus state changes - reacting to
                // this directly instead of only the 6s poll is what makes
                // disconnects (including ones the *device* itself
                // initiates, like a headset reconnecting on its own) show
                // up immediately and accurately instead of racing a stale
                // poll result.
                if (/\[CHG\] Device \S+ (Connected|Paired|Bonded):/.test(l)) {
                    bt.refresh()
                }
            }
        }

        Component.onCompleted: {
            send("agent KeyboardDisplay")
            send("default-agent")
        }
    }

    property Process _toggleProc: Process { onExited: bt.refresh() }
    property Process _actionProc: Process { onExited: bt.refresh() }
}
