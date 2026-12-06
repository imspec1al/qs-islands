pragma Singleton
import QtQuick
import Quickshell

// The launcher's command palette: type ">" in the app launcher.
//
//   >lock  >logout  >restart  >poweroff  >sleep
//   >calc 4+5*2      (aliases: >calculator, >c)  Enter copies the answer
//   >wifi on|off     >bt on|off
//   >vol 40   >mute  >bright 70
//   >remind buy milk (alias >todo)
//   >g some query    (alias >web) search the web
//   >shot            screenshot picker
//   >record          pick an area and record it (>record screen sound mic; again to stop)
//   >wall            jump to the wallpaper page
//
// match(query) returns display rows { id, label, icon, description,
// destructive, name, run(ctx) }. ctx = { controller } so a command can
// navigate; run returns false to keep the launcher open.
QtObject {
    id: svc

    // ---- calculator ---------------------------------------------------
    // Tokenised and whitelisted: nothing but numbers, operators, brackets
    // and a few Math functions ever reaches the evaluator.
    readonly property var _fns: ({
        sqrt: "Math.sqrt", sin: "Math.sin", cos: "Math.cos", tan: "Math.tan",
        asin: "Math.asin", acos: "Math.acos", atan: "Math.atan",
        log: "Math.log10", ln: "Math.log", abs: "Math.abs", round: "Math.round",
        floor: "Math.floor", ceil: "Math.ceil", min: "Math.min", max: "Math.max", pow: "Math.pow"
    })
    readonly property var _consts: ({ pi: "Math.PI", e: "Math.E" })

    function calc(expr) {
        var src = (expr || "").replace(/,/g, ".").replace(/×/g, "*").replace(/÷/g, "/").trim()
        if (src === "") return { ok: false, text: "" }
        var tokens = src.match(/\d+\.?\d*(?:e[+-]?\d+)?|\.\d+|[a-z]+|\*\*|[-+*\/%^(),]|\s+/gi)
        if (!tokens || tokens.join("") !== src) return { ok: false, text: "" }
        var out = ""
        for (var i = 0; i < tokens.length; i++) {
            var t = tokens[i]
            if (/^\s+$/.test(t)) continue
            if (/^[a-z]+$/i.test(t)) {
                var k = t.toLowerCase()
                if (_fns[k] !== undefined) out += _fns[k]
                else if (_consts[k] !== undefined) out += _consts[k]
                else return { ok: false, text: "" }
            } else if (t === "^") out += "**"
            else out += t
        }
        try {
            var v = Function('"use strict"; return (' + out + ')')()
            if (typeof v !== "number" || !isFinite(v)) return { ok: false, text: "" }
            var text = (Math.abs(v) >= 1e15 || (Math.abs(v) < 1e-9 && v !== 0))
                ? v.toExponential(8) : String(parseFloat(v.toPrecision(12)))
            return { ok: true, text: text, value: v }
        } catch (e) {
            return { ok: false, text: "" }
        }
    }

    function _copy(text) { Quickshell.execDetached(["wl-copy", String(text)]) }
    function _onOff(args, current) {
        var a = (args || "").trim().toLowerCase()
        if (a === "on" || a === "1" || a === "true") return true
        if (a === "off" || a === "0" || a === "false") return false
        return !current
    }

    // ---- command table ----------------------------------------------------
    // name, aliases, icon, hint (shown while typing), description,
    // destructive (needs a second Enter), run(args, ctx)
    readonly property var table: [
        { name: "lock", aliases: [], icon: "󰌾", hint: "", description: "Lock the screen",
          run: function () { SessionService.run("lock") } },
        { name: "logout", aliases: ["exit", "signout"], icon: "󰍃", hint: "", description: "End this session",
          destructive: true, run: function () { SessionService.run("logout") } },
        { name: "restart", aliases: ["reboot"], icon: "󰜉", hint: "", description: "Restart the computer",
          destructive: true, run: function () { SessionService.run("reboot") } },
        { name: "poweroff", aliases: ["shutdown", "off"], icon: "󰐥", hint: "", description: "Shut down",
          destructive: true, run: function () { SessionService.run("poweroff") } },
        { name: "sleep", aliases: ["suspend"], icon: "󰤄", hint: "", description: "Suspend to RAM",
          run: function () { SessionService.run("suspend") } },
        { name: "calc", aliases: ["calculator", "c"], icon: "󰪚", hint: "<expression>", description: "Calculator",
          custom: true },
        { name: "wifi", aliases: ["wi-fi"], icon: "󰤨", hint: "[on|off]", description: "Turn Wi-Fi on or off",
          run: function (args) { var want = svc._onOff(args, NetworkService.wifiEnabled); if (want !== NetworkService.wifiEnabled) NetworkService.toggleWifi() } },
        { name: "bt", aliases: ["bluetooth"], icon: "󰂯", hint: "[on|off]", description: "Turn Bluetooth on or off",
          run: function (args) { var want = svc._onOff(args, BluetoothService.powered); if (want !== BluetoothService.powered) BluetoothService.toggle() } },
        { name: "vol", aliases: ["volume"], icon: "󰕾", hint: "<0-150>", description: "Set the volume",
          run: function (args) { var n = parseFloat(args); if (!isNaN(n)) AudioService.setVolume(n / 100) } },
        { name: "mute", aliases: ["unmute"], icon: "󰝟", hint: "", description: "Toggle mute",
          run: function () { AudioService.toggleMute() } },
        { name: "bright", aliases: ["brightness"], icon: "󰃠", hint: "<0-100>", description: "Set screen brightness",
          run: function (args) { var n = parseFloat(args); if (!isNaN(n)) BrightnessService.setPercent(Math.max(0.02, Math.min(1, n / 100))) } },
        { name: "remind", aliases: ["todo", "reminder"], icon: "󰥔", hint: "<text>", description: "Add a reminder",
          run: function (args) { if ((args || "").trim() !== "") TodoService.add(args, 0) } },
        { name: "g", aliases: ["web", "search"], icon: "󰖟", hint: "<query>", description: "Search the web",
          run: function (args) {
              if ((args || "").trim() !== "")
                  Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(args.trim())])
          } },
        { name: "shot", aliases: ["screenshot"], icon: "󰹑", hint: "", description: "Open the screenshot picker",
          run: function () { Quickshell.execDetached(["qs", "-c", "island", "ipc", "call", "picker", "open"]) } },
        { name: "record", aliases: ["rec", "screenrec", "recording"], icon: "󰑊", hint: "[screen] [sound] [mic]",
          description: "Record the screen (pick an area, or: screen)",
          run: function (args) {
              if (RecorderService.running) { RecorderService.stop(); return }
              var a = (args || "").toLowerCase()
              var flags = (/screen|full|all/.test(a) ? "" : "region") + (/sound|audio/.test(a) ? " sound" : "") + (/mic/.test(a) ? " mic" : "")
              Quickshell.execDetached(["qs", "-c", "island", "ipc", "call", "recordercustom", "start", flags.trim()])
          } },
        { name: "wall", aliases: ["wallpaper"], icon: "󰸉", hint: "", description: "Change wallpaper",
          run: function (args, ctx) { if (ctx && ctx.controller) ctx.controller.goTo("wallpaper"); return false } }
    ]

    function _find(word) {
        word = word.toLowerCase()
        for (var i = 0; i < table.length; i++)
            if (table[i].name === word || table[i].aliases.indexOf(word) !== -1) return table[i]
        return null
    }

    // query: the raw text including the leading ">"
    function match(query) {
        var q = (query || "").replace(/^\s*>\s*/, "")
        var sp = q.search(/\s/)
        var word = sp === -1 ? q : q.slice(0, sp)
        var args = sp === -1 ? "" : q.slice(sp + 1)
        var rows = []

        // a complete command word followed by arguments (or a space)
        var exact = word !== "" ? _find(word) : null
        if (exact && (sp !== -1 || word === exact.name)) {
            if (exact.custom) {
                var r = calc(args)
                rows.push({
                    id: "cmd:calc", name: "calc",
                    label: r.ok ? "= " + r.text : "Calculator",
                    icon: exact.icon,
                    description: r.ok ? args.trim() + "   ·   Enter copies the result" : "Type an expression, e.g. >calc 4+5*2, sqrt(2), 2^10",
                    destructive: false,
                    run: function () { if (r.ok) svc._copy(r.text); else return false }
                })
                return rows
            }
            rows.push({
                id: "cmd:" + exact.name, name: exact.name,
                label: exact.name + (args.trim() !== "" ? " " + args.trim() : ""),
                icon: exact.icon,
                description: exact.description + (exact.hint !== "" && args.trim() === "" ? "   ·   " + exact.hint : ""),
                destructive: !!exact.destructive,
                run: function (ctx) { return exact.run(args, ctx) }
            })
            return rows
        }

        // otherwise: every command whose name/alias starts with what's typed
        var w = word.toLowerCase()
        table.forEach(function (c) {
            var hit = w === "" || c.name.indexOf(w) === 0 || c.aliases.some(function (a) { return a.indexOf(w) === 0 })
            if (!hit) return
            rows.push({
                id: "cmd:" + c.name, name: c.name,
                label: c.name + (c.hint !== "" ? "  " + c.hint : ""),
                icon: c.icon,
                description: c.description,
                destructive: !!c.destructive,
                run: function (ctx) { return c.custom ? false : c.run("", ctx) }
            })
        })
        return rows
    }
}
