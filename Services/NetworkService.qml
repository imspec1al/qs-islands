pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../" as Root

// Wi-Fi through NetworkManager (`nmcli`). `backend` is "nmcli" once a
// NetworkManager-managed wifi device is found, "none" otherwise (e.g. the
// service isn't running), "" until the startup probe has answered.
QtObject {
    id: net

    property bool wifiEnabled: false
    property bool connected: false
    property string ssid: ""
    property int signal: 0            // 0-100
    property var accessPoints: []     // [{ssid, signal, secure, active}]
    property bool scanning: false
    property bool connecting: false
    property string connectionMessage: ""
    property bool connectionFailed: false
    // SSID whose attempt just failed for what looks like a credentials
    // problem; the panel reopens that network's password field.
    property string needsPasswordFor: ""
    property var knownProfiles: []    // names of saved NetworkManager wifi profiles
    // SSID of a saved/enterprise network whose attempt failed on 802.1X
    // credentials; the panel opens the sign-in form for it.
    property string needsEnterpriseFor: ""
    // Set while a captive portal is blocking this connection.
    property string portalUrl: ""
    property bool portalChecking: false

    // 0..4 bars from a 0-100 signal. The old `floor(signal / 25)` only hit
    // the top icon at exactly 100%, so even a strong link showed 3 bars.
    function level(sig) {
        if (sig >= 67) return 4
        if (sig >= 50) return 3
        if (sig >= 33) return 2
        if (sig >= 12) return 1
        return 0
    }
    readonly property int signalLevel: level(signal)
    function isKnown(name) { return knownProfiles.indexOf(name) !== -1 }

    // "" = undetected yet, "nmcli" | "none" after the startup probe.
    property string backend: ""
    property string _device: ""
    property bool _prevConnected: false

    // Whether the full AP list actually needs to be kept fresh right now.
    // Only true while the network panel is open - see setPanelVisible().
    // The connection/enabled *state* (for the top-bar icon) is still kept
    // fresh on its own separate, much cheaper poll below regardless.
    property bool _panelVisible: false

    function setPanelVisible(visible) {
        _panelVisible = visible
        if (visible) scan()
    }

    // ---- backend detection ----
    property Process _detectProc: Process {
        command: ["sh", "-c",
            // NetworkManager must be running and manage a wifi device
            // (rfkilled counts as managed-but-off, which is still fine).
            "if command -v nmcli >/dev/null 2>&1 && nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null | awk -F: '$2==\"wifi\" && $3!=\"unmanaged\"{f=1} END{exit !f}'; then " +
            "  echo nmcli; " +
            "else " +
            "  echo none; " +
            "fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                net.backend = text.trim() || "none"
                net.refresh()
            }
        }
    }

    property Timer _statePoller: Timer {
        interval: 5000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: net.refresh()
    }

    function refresh() {
        if (net.backend === "") { _detectProc.running = true; return }
        // While a connection attempt is in flight, leave the radio alone: a
        // poll/scan in the middle of association made it stall (the supplicant
        // sat in "scanning" for ~15s) until nmcli timed out.
        if (net.connecting) return
        if (net.backend === "nmcli") _nmDeviceProc.running = true
    }

    property int _lastScanMs: 0
    readonly property int scanCooldownMs: 20000

    function scan(force) {
        if (net.backend === "" || net.backend === "none") return
        var now = Date.now()
        if (net.connecting) return
        if (!force && (now - _lastScanMs) < scanCooldownMs) return
        _lastScanMs = now
        if (net.backend === "nmcli" && !force && accessPoints.length === 0) {
            // Nothing to show yet: list the cached results right away, then do
            // the real (blocking) rescan a moment later.
            _lastScanMs = 0
            net._nmKnownProc.running = true
            net._nmListProc.running = true
            _rescanSoon.restart()
            return
        }
        scanning = true
        if (net.backend === "nmcli") {
            // `nmcli device wifi rescan` returns immediately, long before the
            // radio has actually finished, so the list we read 2.5s later was
            // usually the old one. `list --rescan yes` blocks until the scan
            // is done and hands back the fresh results.
            net._rescanMode = "yes"
            net._nmKnownProc.running = true
            net._nmListProc.running = true
            _scanFailsafe.restart()
        }
    }

    // "no" = read the cached scan results; polling must never itself start a scan
    property string _rescanMode: "no"
    property Timer _rescanSoon: Timer { interval: 1300; onTriggered: net.scan(true) }
    // never leave "Scanning…" stuck if nmcli hangs
    property Timer _scanFailsafe: Timer { interval: 15000; onTriggered: net.scanning = false }


    function toggleWifi() {
        if (net.backend !== "nmcli") return
        _toggleProc.command = ["nmcli", "radio", "wifi", net.wifiEnabled ? "off" : "on"]
        _toggleProc.running = true
    }

    property string _pendingSsid: ""
    property bool _pendingHadPassword: false

    function connectTo(ssidName, password) {
        if (net.backend !== "nmcli") return
        if (net._device === "") return
        // cancel a scan that is still running so it can't collide with association
        _rescanSoon.stop()
        if (_nmListProc.running) _nmListProc.running = false
        _rescanMode = "no"
        scanning = false
        _scanFailsafe.stop()
        connecting = true
        connectionFailed = false
        needsPasswordFor = ""
        needsEnterpriseFor = ""
        portalUrl = ""
        _pendingSsid = ssidName
        _pendingHadPassword = !!(password && password.length > 0)
        connectionMessage = "Connecting to " + ssidName + "…"
        if (true) {
            // Args go in as positional parameters, never interpolated into
            // the script, so SSIDs/passwords with quotes or spaces are safe.
            // Always `device wifi connect`, never `connection up id <name>`:
            // a network can have several saved profiles with the same name
            // (e.g. "ahaan wifi" and "ahaan wifi 1" - one tied to a band or
            // access point that isn't around). `connection up id` blindly
            // takes the first and sat there until "The Wi-Fi network could
            // not be found"; `device wifi connect` lets NetworkManager pick
            // the profile that matches what is actually in range (~1s),
            // or create one with the right security when a password is given.
            var script = _pendingHadPassword
                ? 'nmcli --wait 45 device wifi connect "$1" password "$2" ifname "$3"'
                : 'nmcli --wait 45 device wifi connect "$1" ifname "$3"'
            _actionProc.command = ["sh", "-c", script, "sh", ssidName, password || "", net._device]
        }
        _actionProc.running = true
    }

    // ---- forget: delete every saved profile for this SSID ----
    function forgetNetwork(ssidName) {
        if (net.backend !== "nmcli") return
        if (true) {
            _forgetProc.command = ["sh", "-c",
                'nmcli -t -f UUID,TYPE connection show | while IFS=: read -r u t; do ' +
                '[ "$t" = 802-11-wireless ] || continue; ' +
                's=$(nmcli -g 802-11-wireless.ssid connection show uuid "$u" 2>/dev/null); ' +
                '[ "$s" = "$1" ] && nmcli connection delete uuid "$u" >/dev/null 2>&1; done; true',
                "sh", ssidName]
        }
        connectionFailed = false
        connectionMessage = "Forgot " + ssidName
        if (net.ssid === ssidName) net._reportConnection("", 0)
        _forgetProc.running = true
    }
    property Process _forgetProc: Process {
        onExited: {
            net._nmKnownProc.running = net.backend === "nmcli"
            net._lastScanMs = 0
            net.refresh()
            net.scan(true)
        }
    }

    // ---- WPA/WPA2/WPA3-Enterprise (802.1X) ----
    // The scan only says "802.1X"; the actual EAP method isn't advertised, so
    // `eap` "auto" walks the usual suspects (PEAP/MSCHAPv2 first, then TTLS
    // variants, PEAP/GTC) and keeps the first profile that authenticates.
    // `eap` may also be "peap" / "ttls" to restrict the search.
    property string enterpriseStage: ""
    function connectEnterprise(ssidName, identity, password, eap) {
        if (net.backend !== "nmcli" || net._device === "") {
            connectionFailed = true
            connectionMessage = "Enterprise Wi-Fi needs NetworkManager"
            return
        }
        _rescanSoon.stop()
        if (_nmListProc.running) _nmListProc.running = false
        _rescanMode = "no"
        scanning = false
        _scanFailsafe.stop()
        connecting = true
        connectionFailed = false
        needsPasswordFor = ""
        needsEnterpriseFor = ""
        portalUrl = ""
        _entSsid = ssidName
        enterpriseStage = ""
        connectionMessage = "Detecting how " + ssidName + " signs in…"
        var combos = eap === "peap" ? "peap:mschapv2 peap:gtc"
            : eap === "ttls" ? "ttls:mschapv2 ttls:pap ttls:chap"
            : "peap:mschapv2 ttls:mschapv2 ttls:pap peap:gtc ttls:chap"
        var script =
            'ssid="$1"; id="$2"; pw="$3"; dev="$4"; combos="$5"\n' +
            // drop old profiles for this SSID
            'nmcli -t -f UUID,TYPE connection show | while IFS=: read -r u t; do ' +
            '[ "$t" = 802-11-wireless ] || continue; ' +
            's=$(nmcli -g 802-11-wireless.ssid connection show uuid "$u" 2>/dev/null); ' +
            '[ "$s" = "$ssid" ] && nmcli connection delete uuid "$u" >/dev/null 2>&1; done\n' +
            'for c in $combos; do\n' +
            '  eap=${c%%:*}; p2=${c##*:}\n' +
            '  echo "STAGE:$eap $p2"\n' +
            '  nmcli connection delete id "$ssid" >/dev/null 2>&1\n' +
            '  nmcli connection add type wifi ifname "$dev" con-name "$ssid" ssid "$ssid" ' +
            '802-11-wireless-security.key-mgmt wpa-eap 802-1x.eap "$eap" 802-1x.phase2-auth "$p2" ' +
            '802-1x.identity "$id" 802-1x.password "$pw" 802-1x.password-flags 0 ' +
            '802-1x.system-ca-certs no >/dev/null 2>&1 || { echo "RESULT:fail:Could not create the connection profile"; exit 1; }\n' +
            '  out=$(nmcli --wait 25 connection up id "$ssid" ifname "$dev" 2>&1) && { echo "RESULT:ok"; exit 0; }\n' +
            '  case "$out" in *"could not be found"*|*"No network with SSID"*) ' +
            'nmcli connection delete id "$ssid" >/dev/null 2>&1; echo "RESULT:fail:Network out of range"; exit 1;; esac\n' +
            'done\n' +
            'nmcli connection delete id "$ssid" >/dev/null 2>&1\n' +
            'echo "RESULT:fail:Could not sign in - check username and password"\n'
        _entProc.command = ["sh", "-c", script, "sh", ssidName, identity, password, net._device, combos]
        _entProc.running = true
    }
    property string _entSsid: ""
    property string _entResult: ""
    property Process _entProc: Process {
        stdout: SplitParser {
            onRead: function (line) {
                if (line.indexOf("STAGE:") === 0) {
                    net.enterpriseStage = line.slice(6)
                    net.connectionMessage = "Trying " + net.enterpriseStage.split(" ")[0].toUpperCase() + "…"
                } else if (line.indexOf("RESULT:") === 0) {
                    net._entResult = line.slice(7)
                }
            }
        }
        onExited: {
            net.connecting = false
            if (net._entResult === "ok") {
                net.connectionFailed = false
                net.connectionMessage = "Connected to " + net._entSsid
            } else {
                net.connectionFailed = true
                net.connectionMessage = net._entResult.replace(/^fail:/, "") || "Connection failed"
                if (/sign in/i.test(net.connectionMessage)) net.needsEnterpriseFor = net._entSsid
            }
            net._entResult = ""
            net.refresh()
            net._connectSettle.restart()
        }
    }

    // ---- captive portal ----
    // After a connection comes up, ask a plain-HTTP endpoint that must
    // answer 204. Anything else with a redirect (or a 200 page) is a
    // sign-in portal: open it in the browser and keep a banner in the panel.
    function checkPortal(openIt) {
        if (_portalProc.running) return
        _portalOpen = !!openIt
        portalChecking = true
        _portalProc.running = true
    }
    property bool _portalOpen: false
    property Process _portalProc: Process {
        command: ["curl", "-s", "-o", "/dev/null", "--max-time", "6", "-w", "%{http_code} %{redirect_url}",
                  "http://connectivitycheck.gstatic.com/generate_204"]
        stdout: StdioCollector {
            onStreamFinished: {
                net.portalChecking = false
                var t = text.trim()
                var sp = t.indexOf(" ")
                var code = sp === -1 ? t : t.slice(0, sp)
                var url = sp === -1 ? "" : t.slice(sp + 1).trim()
                if (code === "204" || code === "000" || code === "") { net.portalUrl = ""; return }
                // 3xx/200 instead of 204: a portal is intercepting traffic
                var target = url !== "" ? url : "http://neverssl.com"
                var fresh = net.portalUrl === ""
                net.portalUrl = target
                if (fresh && net._portalOpen) net.openPortal()
            }
        }
    }
    function openPortal() {
        if (portalUrl === "") return
        Quickshell.execDetached(["xdg-open", portalUrl])
    }
    // keep re-checking while a portal is pending so the banner clears itself
    // once you've signed in
    property Timer _portalRecheck: Timer {
        interval: 8000
        repeat: true
        running: net.portalUrl !== "" && net.connected
        onTriggered: net.checkPortal(false)
    }
    property Timer _portalSoon: Timer { interval: 2200; onTriggered: net.checkPortal(true) }

    function disconnect() {
        if (net.backend !== "nmcli" || net._device === "") return
        _actionProc.command = ["nmcli", "device", "disconnect", net._device]
        _actionProc.running = true
    }

    // ---- nmcli backend ----
    property Process _nmDeviceProc: Process {
        command: ["sh", "-c", "nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.split("\n")
                var dev = "", enabled = false
                for (var i = 0; i < lines.length; i++) {
                    var parts = lines[i].split(":")
                    if (parts.length < 3) continue
                    if (parts[1] === "wifi") {
                        dev = parts[0]
                        enabled = parts[2] !== "unavailable"
                        break
                    }
                }
                net._device = dev
                net.wifiEnabled = enabled
                if (net._panelVisible) net._nmKnownProc.running = true
                if (dev === "" || !net._panelVisible) {
                    // Cheap status-only path: don't re-list every AP on
                    // every 5s tick, just the current connection - full
                    // rescans of nearby networks are only worth doing
                    // while the panel is actually open (see setPanelVisible).
                    net._nmStatusOnlyProc.running = true
                    return
                }
                net._nmListProc.running = true
            }
        }
    }

    property Process _nmStatusOnlyProc: Process {
        command: ["sh", "-c", "nmcli -t -f ACTIVE,SSID,SIGNAL device wifi list --rescan no 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: net._applyNmActive(text)
        }
    }

    property Process _nmKnownProc: Process {
        command: ["sh", "-c", "nmcli -t -f NAME,TYPE connection show 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                var out = []
                text.split("\n").forEach(function (l) {
                    var p = net._splitNm(l)
                    if (p.length >= 2 && p[1] === "802-11-wireless") out.push(p[0])
                })
                net.knownProfiles = out
            }
        }
    }

    property Process _nmListProc: Process {
        command: ["sh", "-c", "nmcli -t -f ACTIVE,SSID,SIGNAL,SECURITY device wifi list --rescan " + net._rescanMode + " 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (net._rescanMode === "yes") { net._rescanMode = "no"; net.scanning = false; net._scanFailsafe.stop() }
                var raw = text
                net._applyNmActive(raw)
                var lines = raw.split("\n")
                var list = []
                var seen = {}
                for (var i = 0; i < lines.length; i++) {
                    // nmcli -t escapes literal ":" in fields as "\:", so
                    // split has to respect backslash-escapes rather than
                    // naively splitting every colon.
                    var parts = net._splitNm(lines[i])
                    if (parts.length < 4) continue
                    var ssidName = parts[1]
                    if (ssidName === "") continue
                    var sig = parseInt(parts[2]) || 0
                    var sec = parts[3] || ""
                    var isActive = parts[0] === "yes"
                    // One SSID is often several access points (mesh / dual
                    // band). Merge them: strongest signal wins, and the row
                    // is active if *any* of them is the one we're on.
                    if (seen[ssidName]) {
                        var prev = seen[ssidName]
                        prev.signal = Math.max(prev.signal, sig)
                        prev.active = prev.active || isActive
                        continue
                    }
                    var entry = { ssid: ssidName, signal: sig, secure: sec !== "" && sec !== "--", active: isActive, known: net.isKnown(ssidName),
                                  security: sec, enterprise: /802\.1X/i.test(sec) }
                    seen[ssidName] = entry
                    list.push(entry)
                }
                // Stable order (active first, then 10%-bucketed signal, then
                // name) and only swap the model when something visible
                // changed - a raw sort by signal reshuffled the list and
                // rebuilt every row on each poll, wiping open password fields.
                list.forEach(function (a) { a.bars = Math.round(a.signal / 10) })
                list.sort(function (a, b) {
                    if (a.active !== b.active) return a.active ? -1 : 1
                    if (a.bars !== b.bars) return b.bars - a.bars
                    return a.ssid.localeCompare(b.ssid)
                })
                net._setAccessPoints(list)
            }
        }
    }

    function _setAccessPoints(list) {
        var sig = function (l) { return JSON.stringify(l.map(function (a) { return [a.ssid, Math.round(a.signal / 10), a.secure, a.active, !!a.known, !!a.enterprise] })) }
        if (sig(list) !== sig(net.accessPoints)) net.accessPoints = list
    }

    function _splitNm(line) {
        var out = [], cur = "", esc = false
        for (var i = 0; i < line.length; i++) {
            var c = line[i]
            if (esc) { cur += c; esc = false; continue }
            if (c === "\\") { esc = true; continue }
            if (c === ":") { out.push(cur); cur = ""; continue }
            cur += c
        }
        out.push(cur)
        return out
    }

    function _applyNmActive(text) {
        var lines = text.split("\n")
        var activeSsid = "", activeSignal = 0
        for (var i = 0; i < lines.length; i++) {
            var parts = net._splitNm(lines[i])
            if (parts.length < 2) continue
            if (parts[0] === "yes") { activeSsid = parts[1]; activeSignal = parseInt(parts[2]) || 0; break }
        }
        net._reportConnection(activeSsid, activeSignal)
    }

    // ---- shared ----
    function _reportConnection(activeSsid, activeSignal) {
        var wasConnected = net.connected
        net.connected = activeSsid !== ""
        net.ssid = activeSsid
        net.signal = activeSignal

        if (!net.connected) net.portalUrl = ""
        if (net.connected && (!net._prevConnected || activeSsid !== net._portalSsid)) {
            net._portalSsid = activeSsid
            net._portalSoon.restart()
        }
        if (net.connected && !net._prevConnected) {
            EventBus.push({
                type: "network", priority: EventBus.priorityDevice,
                title: "Wi-Fi connected", subtitle: net.ssid,
                icon: "wifi", timeout: Root.Theme.eventTimeoutShort, data: {}
            })
        } else if (!net.connected && net._prevConnected) {
            EventBus.push({
                type: "network", priority: EventBus.priorityDevice,
                title: "Wi-Fi disconnected", subtitle: "",
                icon: "wifi-off", timeout: Root.Theme.eventTimeoutShort, data: {}
            })
        }
        net._prevConnected = net.connected
    }

    property string _portalSsid: ""
    property Process _toggleProc: Process { onExited: net.refresh() }
    property string _actionOut: ""
    property Process _actionProc: Process {
        stdout: StdioCollector { onStreamFinished: net._actionOut = text }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") net._actionOut = net._actionOut + "\n" + text
        }
        onExited: function (code, status) {
            net.connecting = false
            if (net._pendingSsid !== "") {
                if (code !== 0) {
                    var msg = net._friendlyError(net._actionOut)
                    net.connectionFailed = true
                    net.connectionMessage = msg
                    // Wrong/missing key -> reopen the password field for it.
                    if (/802-1x|eap/i.test(net._actionOut)) net.needsEnterpriseFor = net._pendingSsid
                    else if (/secrets|password|key-mgmt|auth|Passphrase|No suitable/i.test(net._actionOut))
                        net.needsPasswordFor = net._pendingSsid
                } else {
                    net.connectionMessage = "Connected to " + net._pendingSsid
                }
                net._pendingSsid = ""
            }
            net._actionOut = ""
            net.refresh()
            net._connectSettle.restart()
        }
    }
    function _friendlyError(out) {
        var o = (out || "").trim()
        if (/secrets were required|password|Passphrase|key-mgmt/i.test(o)) return "Wrong or missing password"
        if (/not found|could not be found|No network with SSID/i.test(o)) return "Network out of range"
        if (/timeout|timed out/i.test(o)) return "Timed out connecting"
        // nmcli prints "Error: <what happened>" and then a "Hint: journalctl ..."
        // line; show the error, not the hint.
        var lines = o.replace(/\x1b\[[0-9;]*[A-Za-z]/g, "").split("\n").filter(function (l) { return l.trim() !== "" })
        var err = lines.filter(function (l) { return /^Error:/i.test(l) })[0] || lines.filter(function (l) { return !/^Hint:/i.test(l) })[0]
        return err ? err.replace(/^Error:\s*(Connection activation failed:\s*)?/i, "") : "Connection failed"
    }
    property Timer _connectSettle: Timer {
        interval: 1500
        onTriggered: {
            net.refresh()
            if (!net.connectionFailed && net.connected) net.connectionMessage = ""
        }
    }

    Component.onCompleted: _detectProc.running = true
}
