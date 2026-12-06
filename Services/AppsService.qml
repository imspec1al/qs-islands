pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: appsService

    property var favorites: []
    property var hidden: []
    // [{ id, name, apps: [desktop ids] }] - an app lives in at most one folder
    property var folders: []
    // desktop id -> { n: launch count, t: last launch (ms) }, for ranking
    property var launches: ({})
    property var allApps: []

    readonly property var scanDirs: [
        "/usr/share/applications",
        "/usr/local/share/applications",
        Quickshell.env("HOME") + "/.local/share/applications",
        "/var/lib/flatpak/exports/share/applications",
        Quickshell.env("HOME") + "/.local/share/flatpak/exports/share/applications"
    ]

    property Process _scanProc: Process {
        // One awk over all the .desktop files (instead of ~7 greps per file),
        // with CRs stripped (some entries are CRLF).
        command: [
            "sh", "-c",
            "for dir in " + appsService.scanDirs.map(function (d) { return "\"" + d + "\"" }).join(" ") + "; do " +
            "  [ -d \"$dir\" ] && find \"$dir\" -maxdepth 1 -name '*.desktop' -print0 2>/dev/null; " +
            "done | xargs -0 -r awk '" +
            "function emit() { if (f != \"\" && !hide && n != \"\") print id \"|\" n \"|\" ic \"|\" d \"|\" f \"|\" term \"|\" ex } " +
            "FNR == 1 { emit(); f = FILENAME; id = f; sub(/.*\\//, \"\", id); n = \"\"; ic = \"\"; d = \"\"; ex = \"\"; hide = 0; term = 0 } " +
            "{ sub(/\\r$/, \"\") } " +
            "n == \"\" && /^Name=/ { n = substr($0, 6) } " +
            "ic == \"\" && /^Icon=/ { ic = substr($0, 6) } " +
            "d == \"\" && /^(Comment|GenericName)=/ { d = substr($0, index($0, \"=\") + 1) } " +
            "/^(NoDisplay|Hidden)=true/ { hide = 1 } " +
            "tolower($0) ~ /^terminal=true/ { term = 1 } " +
            "ex == \"\" && /^Exec=/ { ex = substr($0, 6) } " +
            "END { emit() }'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().split("\n")
                var apps = []
                var seenIds = {}
                for (var i = 0; i < lines.length; i++) {
                    var parts = lines[i].split("|")
                    if (parts.length >= 2) {
                        var id = parts[0]
                        
                        if (seenIds[id]) continue
                        seenIds[id] = true
                        apps.push({
                            id: id,
                            name: parts[1],
                            icon: parts[2] || "",
                            description: parts[3] || "",
                            path: parts[4] || "",
                            terminal: parts[5] === "1",
                            // Exec itself may contain "|", so re-join the tail.
                            exec: parts.slice(6).join("|")
                        })
                    }
                }
                // Sort alphabetically
                apps.sort(function(a, b) { return a.name.localeCompare(b.name) })
                appsService.allApps = apps
            }
        }
        Component.onCompleted: running = true
    }

    // ---- live refresh: .desktop files added / changed / removed (package
    // installs, hand-written entries) re-scan the app list after a short
    // quiet period. ----
    property Timer _rescanSoon: Timer {
        interval: 700
        onTriggered: {
            if (appsService._scanProc.running) appsService._rescanSoon.restart()
            else appsService._scanProc.running = true
        }
    }
    property Timer _rewatch: Timer { interval: 3000; onTriggered: appsService._watchProc.running = true }
    property Process _watchProc: Process {
        running: true
        command: ["sh", "-c",
            "dirs=''; for d in " + appsService.scanDirs.map(function (d) { return "\"" + d + "\"" }).join(" ") +
            "; do [ -d \"$d\" ] && dirs=\"$dirs $d\"; done; " +
            "exec inotifywait -m -q -e create,delete,close_write,moved_to,moved_from --format '%f' $dirs"]
        stdout: SplitParser {
            onRead: function (name) { if (/\.desktop$/.test(name)) appsService._rescanSoon.restart() }
        }
        onExited: appsService._rewatch.restart()
    }

    // Terminal apps (Terminal=true in the .desktop file, e.g. Yazi, btop,
    // htop) have no window of their own, so `gio launch` starts them
    // headless and nothing appears. Run those inside the terminal instead.
    readonly property string terminalCommand: "foot"

    // Strip desktop-entry field codes (%f %u %U %i %c %k ...) from Exec=.
    function _cleanExec(exec) {
        return exec.replace(/%[fFuUdDnNickvm]/g, "").replace(/%%/g, "%").trim()
    }

    function launchApp(filename) {
        recordLaunch(filename)
        var app = null
        for (var i = 0; i < allApps.length; i++) {
            if (allApps[i].id === filename) { app = allApps[i]; break }
        }
        if (app && app.terminal && app.exec) {
            Quickshell.execDetached([terminalCommand, "-e", "sh", "-c", _cleanExec(app.exec)])
        } else if (app && app.path) {
            Quickshell.execDetached(["gio", "launch", app.path])
        } else {
            Quickshell.execDetached(["gtk-launch", filename])
        }
    }

    // Resolving an icon name through the icon theme walks directories on the
    // main thread; doing it for every row as it scrolls into view is what
    // made scrolling the launcher hitch. Resolve each name once.
    property var _iconCache: ({})
    function iconSource(name) {
        if (!name) return ""
        var hit = _iconCache[name]
        if (hit !== undefined) return hit
        var path = Quickshell.iconPath(name, "")
        _iconCache[name] = path
        return path
    }

    function isFavorite(id) { return favorites.indexOf(id) !== -1 }
    function isHidden(id) { return hidden.indexOf(id) !== -1 }

    function toggleFavorite(id) {
        var f = favorites.slice()
        var idx = f.indexOf(id)
        if (idx !== -1) f.splice(idx, 1)
        else f.push(id)
        favorites = f
        saveConfig()
    }

    function toggleHide(id) {
        var h = hidden.slice()
        var idx = h.indexOf(id)
        if (idx !== -1) h.splice(idx, 1)
        else h.push(id)
        hidden = h
        saveConfig()
    }

    property Process _loadProc: Process {
        command: ["cat", Quickshell.env("HOME") + "/.config/quickshell-apps.json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(text)
                    if (data.favorites) appsService.favorites = data.favorites
                    if (data.hidden) appsService.hidden = data.hidden
                    if (data.folders) appsService.folders = data.folders
                    if (data.launches) appsService.launches = data.launches
                } catch(e) {}
            }
        }
        Component.onCompleted: running = true
    }

    // Passed to the shell as an argument (not interpolated into the script),
    // so names with quotes/apostrophes can't break the file.
    function saveConfig() {
        var json = JSON.stringify({ favorites: favorites, hidden: hidden, folders: folders, launches: launches })
        _saveProc.command = ["sh", "-c", "printf '%s' \"$1\" > \"$2\"", "sh", json,
                             Quickshell.env("HOME") + "/.config/quickshell-apps.json"]
        _saveProc.running = true
    }

    // ---- usage / ranking -------------------------------------------------
    function recordLaunch(id) {
        var l = Object.assign({}, launches)
        var cur = l[id] || { n: 0, t: 0 }
        l[id] = { n: cur.n + 1, t: Date.now() }
        launches = l
        saveConfig()
    }
    function launchCount(id) { return launches[id] ? launches[id].n : 0 }

    // 0 = no match. Higher is better: exact > prefix > word-prefix >
    // substring > letters-in-order ("ffx" finds Firefox); plus a small bonus
    // for apps you actually use.
    function score(app, query) {
        var n = app.name.toLowerCase(), q = query.toLowerCase()
        if (q === "") return 1
        var s = 0
        if (n === q) s = 100
        else if (n.indexOf(q) === 0) s = 90
        else if (n.split(/[\s\-_.]+/).some(function (w) { return w.indexOf(q) === 0 })) s = 75
        else if (n.indexOf(q) !== -1) s = 60
        else {
            // letters in order ("ffx" -> Firefox), but only when the first
            // letter starts a word, so short queries don't match scattered letters
            var starts = n.split(/[\s\-_.]+/).some(function (w) { return w[0] === q[0] })
            var i = 0
            for (var k = 0; k < n.length && i < q.length; k++) if (n[k] === q[i]) i++
            if (starts && i === q.length && q.length >= 3) s = 35
        }
        return s === 0 ? 0 : s + Math.min(9, launchCount(app.id))
    }
    // ---- folders ---------------------------------------------------------
    function folderOf(appId) {
        for (var i = 0; i < folders.length; i++)
            if (folders[i].apps.indexOf(appId) !== -1) return folders[i].id
        return ""
    }
    function folderName(fid) {
        for (var i = 0; i < folders.length; i++) if (folders[i].id === fid) return folders[i].name
        return ""
    }
    function createFolder(name) {
        name = (name || "").trim()
        if (name === "") return ""
        var id = "f" + Date.now().toString(36)
        folders = folders.concat([{ id: id, name: name, apps: [] }])
        saveConfig()
        return id
    }
    function deleteFolder(fid) {
        folders = folders.filter(function (f) { return f.id !== fid })
        saveConfig()
    }
    function renameFolder(fid, name) {
        folders = folders.map(function (f) { return f.id === fid ? Object.assign({}, f, { name: name }) : f })
        saveConfig()
    }
    // fid "" removes the app from whatever folder it is in
    function setFolder(appId, fid) {
        folders = folders.map(function (f) {
            var apps = f.apps.filter(function (a) { return a !== appId })
            if (f.id === fid) apps.push(appId)
            return Object.assign({}, f, { apps: apps })
        })
        saveConfig()
    }

    property Process _saveProc: Process {}
}


