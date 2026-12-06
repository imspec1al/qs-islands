import QtQuick
import ".." // for PageController
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import "../../../" as Root
import "../../../Services" as Services
import "../../../components"

Item {
    id: page
    readonly property int preferredWidth: 620
    readonly property int preferredHeight: 520

    // Passed down from ExpandedView so the list can hand page switching to
    // the controller (see SmartWheel) and Escape can close the hub.
    property PageController controller
    property Item focusScope

    property string searchQuery: ""
    property bool hiddenExpanded: false
    property int highlightIndex: 0

    // Emitted after anything is launched so the hub can fold itself away.
    signal requestClose()

    function focusInput() { searchInput.forceActiveFocus() }

    function finish() {
        searchInput.text = ""
        pendingPower = ""
        pickerFor = ""
        requestClose()
    }
    function launchApp(id) {
        Services.AppsService.launchApp(id)
        finish()
    }

    // ------------------------------------------------------------------
    // session actions + command palette (unchanged behaviour)
    // ------------------------------------------------------------------
    property string pendingPower: ""
    Timer { id: confirmTimer; interval: 3500; onTriggered: page.pendingPower = "" }
    function requestPower(id) {
        var act = null
        for (var i = 0; i < Services.SessionService.actions.length; i++)
            if (Services.SessionService.actions[i].id === id) act = Services.SessionService.actions[i]
        if (!act) return
        if (act.destructive && pendingPower !== id) {
            pendingPower = id
            confirmTimer.restart()
            return
        }
        Services.SessionService.run(id)
        finish()
    }

    readonly property bool commandMode: page.searchQuery.trim().indexOf(">") === 0
    readonly property var cmdRows: commandMode ? Services.CommandService.match(page.searchQuery) : []

    function runRow(row) {
        if (!row) return
        if (row.destructive && pendingPower !== row.id) {
            pendingPower = row.id
            confirmTimer.restart()
            return
        }
        var close = row.run({ controller: page.controller })
        if (close === false) { pendingPower = ""; searchInput.text = ""; return }
        finish()
    }

    // ------------------------------------------------------------------
    // the list model
    //
    // A real ListModel that is edited in place (rows removed / inserted /
    // moved) rather than replaced. That is what makes the list animate -
    // rows that stop matching fade out while the rest slide up, hiding an
    // app collapses its row - and what stops it jumping back to the top.
    // ------------------------------------------------------------------
    ListModel { id: results }

    property var expandedFolders: ({})
    property string pickerFor: ""            // key of the app row whose folder picker is open

    readonly property var _roleDefaults: ({
        key: "", kind: "app", appId: "", name: "", description: "", icon: "", glyph: "",
        isFav: false, folderId: "", folderName: "", depth: 0, expanded: false, count: 0, cmdIndex: -1,
        leaving: false, instant: false
    })

    function _full(item) {
        var o = {}
        for (var k in _roleDefaults) o[k] = item[k] !== undefined ? item[k] : _roleDefaults[k]
        return o
    }

    // Rows that stop matching are not deleted straight away: they are marked
    // `leaving`, collapse and fade out, and are purged shortly after. Live rows
    // are matched/moved/inserted while ignoring the leaving ones.
    // `instant` (used while typing) still animates, just quicker and softer:
    // rows that stop matching fold away, new ones ease in.
    function _syncModel(items, instant) {
        var wanted = {}
        items.forEach(function (i) { wanted[i.key] = true })
        for (var i = results.count - 1; i >= 0; i--) {
            var r = results.get(i)
            if (r.leaving) continue
            if (!wanted[r.key]) {
                results.setProperty(i, "instant", instant)
                results.setProperty(i, "leaving", true)
            }
        }
        var pos = 0
        for (var t = 0; t < items.length; t++) {
            var it = _full(items[t])
            it.instant = instant
            while (pos < results.count && results.get(pos).leaving) pos++
            if (pos < results.count && results.get(pos).key === it.key) { _updateRow(pos, it); pos++; continue }
            var found = -1
            for (var j = pos + 1; j < results.count; j++) {
                var rj = results.get(j)
                if (!rj.leaving && rj.key === it.key) { found = j; break }
            }
            if (found >= 0) { results.move(found, pos, 1); _updateRow(pos, it) }
            else results.insert(pos, it)
            pos++
        }
        purgeTimer.interval = instant ? 220 : 380
        purgeTimer.restart()
    }
    Timer {
        id: purgeTimer
        interval: 380
        onTriggered: {
            // Removing rows above the highlighted one shifts its index; follow
            // it by key so the highlight doesn't slide onto another row.
            var cur = highlightIndex >= 0 && highlightIndex < results.count ? results.get(highlightIndex).key : ""
            for (var i = results.count - 1; i >= 0; i--)
                if (results.get(i).leaving) results.remove(i)
            if (cur !== "") {
                for (var j = 0; j < results.count; j++)
                    if (results.get(j).key === cur) { highlightIndex = j; return }
                highlightIndex = _nextSelectable(-1, 1)
            }
        }
    }
    // no entry animation while the list is first being filled
    property bool populating: true
    Timer { id: populateDone; interval: 700; running: true; onTriggered: page.populating = false }
    function _updateRow(idx, it) {
        var cur = results.get(idx)
        for (var k in it) if (k !== "leaving" && cur[k] !== it[k]) results.setProperty(idx, k, it[k])
    }

    function _build() {
        var A = Services.AppsService
        var q = page.searchQuery.trim()
        var items = []

        function appRow(a, ctx, depth) {
            var key = "app:" + a.id + "@" + ctx
            items.push({ key: key, kind: "app", appId: a.id, name: a.name,
                         description: a.description !== "" ? a.description : "Application",
                         icon: a.icon, isFav: A.isFavorite(a.id), folderId: A.folderOf(a.id),
                         folderName: A.folderName(A.folderOf(a.id)), depth: depth })
            if (page.pickerFor === key)
                items.push({ key: "picker:" + key, kind: "picker", appId: a.id, name: a.name,
                             folderId: A.folderOf(a.id), depth: depth })
        }
        function header(text) { items.push({ key: "hdr:" + text, kind: "header", name: text }) }

        if (page.commandMode) {
            page.cmdRows.forEach(function (r, i) {
                items.push({ key: "cmd:" + r.id, kind: "cmd", name: r.label, glyph: r.icon, cmdIndex: i,
                             description: page.pendingPower === r.id ? "Press Enter again to confirm" : r.description })
            })
            return items
        }

        var byId = {}
        A.allApps.forEach(function (a) { byId[a.id] = a })
        var visible = A.allApps.filter(function (a) { return !A.isHidden(a.id) })

        if (q === "") {
            var favs = visible.filter(function (a) { return A.isFavorite(a.id) })
            if (favs.length > 0) { header("Favorites"); favs.forEach(function (a) { appRow(a, "fav", 0) }) }

            if (A.folders.length > 0) {
                header("Folders")
                A.folders.forEach(function (f) {
                    var apps = f.apps.map(function (id) { return byId[id] })
                        .filter(function (a) { return a && !A.isHidden(a.id) })
                    var open = !!page.expandedFolders[f.id]
                    items.push({ key: "folder:" + f.id, kind: "folder", appId: f.id, name: f.name,
                                 expanded: open, count: apps.length })
                    if (open) apps.forEach(function (a) { appRow(a, "f" + f.id, 1) })
                })
            }
            var rest = visible.filter(function (a) { return !A.isFavorite(a.id) && A.folderOf(a.id) === "" })
            if (favs.length > 0 || A.folders.length > 0) header("All apps")
            rest.forEach(function (a) { appRow(a, "all", 0) })
        } else {
            var ql = q.toLowerCase()
            A.folders.forEach(function (f) {
                if (f.name.toLowerCase().indexOf(ql) === -1) return
                var apps = f.apps.map(function (id) { return byId[id] }).filter(function (a) { return a && !A.isHidden(a.id) })
                items.push({ key: "folder:" + f.id, kind: "folder", appId: f.id, name: f.name,
                             expanded: !!page.expandedFolders[f.id], count: apps.length })
                if (page.expandedFolders[f.id]) apps.forEach(function (a) { appRow(a, "f" + f.id, 1) })
            })
            var scored = []
            visible.forEach(function (a) {
                var s = A.score(a, q)
                if (s > 0) scored.push({ a: a, s: s })
            })
            scored.sort(function (x, y) { return y.s - x.s || x.a.name.localeCompare(y.a.name) })
            // plenty to scroll through; keeps each keystroke's rebuild cheap
            if (scored.length > 60) scored.length = 60
            scored.forEach(function (e) { appRow(e.a, "s", 0) })
        }
        return items
    }

    property bool _resetScroll: false
    property bool _instantNext: false
    function scheduleRebuild(resetScroll, instant) {
        if (resetScroll) _resetScroll = true
        if (instant) _instantNext = true
        Qt.callLater(rebuild)
    }
    function rebuild() {
        var instant = _instantNext
        _instantNext = false
        _syncModel(_build(), instant)
        if (_resetScroll) {
            _resetScroll = false
            resultsList.contentY = 0
            highlightIndex = _nextSelectable(-1, 1)
        } else if (highlightIndex >= results.count || !_selectable(highlightIndex)) {
            highlightIndex = Math.max(0, Math.min(results.count - 1, highlightIndex))
            if (!_selectable(highlightIndex)) highlightIndex = _nextSelectable(highlightIndex, 1)
        }
        updateSuggestion()
    }

    onSearchQueryChanged: scheduleRebuild(true, true)
    onExpandedFoldersChanged: scheduleRebuild(false)
    onPickerForChanged: scheduleRebuild(false)
    onPendingPowerChanged: scheduleRebuild(false)
    onCmdRowsChanged: scheduleRebuild(false)
    Component.onCompleted: scheduleRebuild(true)
    Connections {
        target: Services.AppsService
        function onAllAppsChanged() { page.scheduleRebuild(false) }
        function onFavoritesChanged() { page.scheduleRebuild(false) }
        function onHiddenChanged() { page.scheduleRebuild(false) }
        function onFoldersChanged() { page.scheduleRebuild(false) }
    }

    // hidden apps (shown in the collapsible footer)
    readonly property var hiddenApps: {
        if (commandMode) return []
        var q = page.searchQuery.trim()
        return Services.AppsService.allApps.filter(function (a) {
            return Services.AppsService.isHidden(a.id) && (q === "" || Services.AppsService.score(a, q) > 0)
        })
    }

    // ------------------------------------------------------------------
    // selection / keyboard
    // ------------------------------------------------------------------
    function _selectable(i) {
        if (i < 0 || i >= results.count) return false
        var rr = results.get(i)
        if (rr.leaving) return false
        return rr.kind === "app" || rr.kind === "folder" || rr.kind === "cmd"
    }
    function _nextSelectable(from, dir) {
        for (var i = from + dir; i >= 0 && i < results.count; i += dir)
            if (_selectable(i)) return i
        return from < 0 ? 0 : from
    }
    function moveHighlight(dir) {
        var n = _nextSelectable(highlightIndex, dir)
        highlightIndex = n
        scrollToIndex(n)
    }

    // smooth scroll so the highlighted row is always in view
    function scrollToIndex(i) {
        var it = resultsList.itemAtIndex(i)
        if (!it) { resultsList.positionViewAtIndex(i, ListView.Contain); return }
        var top = it.y, bottom = it.y + it.height
        var viewTop = resultsList.contentY, viewBottom = viewTop + resultsList.height
        var target = viewTop
        if (top < viewTop) target = top - 6
        else if (bottom > viewBottom) target = bottom - resultsList.height + 6
        if (target !== viewTop) {
            ensureAnim.stop(); ensureAnim.to = Math.max(0, target); ensureAnim.from = viewTop; ensureAnim.restart()
        }
    }
    NumberAnimation { id: ensureAnim; target: resultsList; property: "contentY"; duration: 180; easing.type: Easing.OutCubic }

    onHighlightIndexChanged: updateSuggestion()

    function activate(i) {
        if (!_selectable(i)) return
        var r = results.get(i)
        if (r.kind === "app") launchApp(r.appId)
        else if (r.kind === "folder") toggleFolder(r.appId)
        else if (r.kind === "cmd") runRow(cmdRows[r.cmdIndex])
    }
    function launchHighlighted() { activate(highlightIndex) }

    function toggleFolder(fid) {
        var o = Object.assign({}, expandedFolders)
        if (o[fid]) delete o[fid]; else o[fid] = true
        expandedFolders = o
    }

    // ------------------------------------------------------------------
    // Tab autocomplete: a ghost of the rest of the best match; Tab accepts
    // it with a short settle animation.
    // ------------------------------------------------------------------
    property string suggestionText: ""
    property bool accepting: false
    function updateSuggestion() {
        var typed = searchInput.text
        var s = ""
        if (typed.trim() !== "" && results.count > 0 && _selectable(highlightIndex)) {
            var r = results.get(highlightIndex)
            var full = r.kind === "cmd" ? ">" + cmdRows[r.cmdIndex].name + " " : r.name
            var t = r.kind === "cmd" ? typed.replace(/^\s+/, "") : typed
            if (full.length > t.length && full.toLowerCase().indexOf(t.toLowerCase()) === 0) s = full
        }
        suggestionText = s
    }
    function acceptSuggestion() {
        if (suggestionText === "" || accepting) return false
        accepting = true
        acceptTimer.restart()
        return true
    }
    Timer {
        id: acceptTimer
        interval: 170
        onTriggered: {
            searchInput.text = page.suggestionText
            searchInput.cursorPosition = searchInput.text.length
            page.accepting = false
        }
    }

    // ------------------------------------------------------------------
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Root.Theme.spacingLg
        spacing: Root.Theme.spacingMd

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            spacing: Root.Theme.spacingSm

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                radius: Root.Theme.compactRadius
                color: Root.Theme.surfaceRaised
                border.width: 1
                border.color: searchInput.activeFocus ? Root.Theme.accent : Root.Theme.border
                Behavior on border.color { CAnim {} }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 10

                    Text { text: "󰍉"; font.family: Root.Theme.iconFontFamily; font.pixelSize: 19; color: Root.Theme.accent }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        font.pixelSize: 17
                        font.family: Root.Theme.displayFamily
                        color: Root.Theme.text
                        verticalAlignment: TextInput.AlignVCenter
                        onTextChanged: { page.searchQuery = text; page.updateSuggestion() }

                        Keys.onDownPressed: page.moveHighlight(1)
                        Keys.onUpPressed: page.moveHighlight(-1)
                        Keys.onTabPressed: { if (!page.acceptSuggestion()) page.moveHighlight(1) }
                        Keys.onBacktabPressed: page.moveHighlight(-1)
                        Keys.onReturnPressed: page.launchHighlighted()
                        Keys.onEnterPressed: page.launchHighlighted()

                        // Escape: clear the query first; on an empty field it bubbles
                        // up and closes the hub.
                        Keys.onEscapePressed: (event) => {
                            if (page.pickerFor !== "") { page.pickerFor = ""; return }
                            if (searchInput.text.length > 0) searchInput.text = ""
                            else event.accepted = false
                        }

                        // ghost completion
                        Text {
                            id: ghost
                            readonly property string rest: page.suggestionText.length > searchInput.text.length
                                ? page.suggestionText.slice(searchInput.text.trim() === "" ? 0 : searchInput.text.replace(/^\s+/, "").length) : ""
                            x: searchInput.contentWidth
                            anchors.verticalCenter: parent.verticalCenter
                            text: rest
                            font: searchInput.font
                            color: page.accepting ? Root.Theme.text : Root.Theme.muted
                            opacity: rest !== "" ? (page.accepting ? 1 : 0.7) : 0
                            Behavior on opacity { Anim { kind: "effects"; duration: 160 } }
                            Behavior on color { CAnim {} }
                            // nudge toward the caret as it is accepted
                            transform: Translate { x: page.accepting ? -3 : 0; Behavior on x { Anim { kind: "spatialFast" } } }
                        }

                        Text {
                            font.family: Root.Theme.fontFamily
                            text: "Search apps…  or type > for commands"
                            color: Root.Theme.muted
                            font.pixelSize: 17
                            visible: searchInput.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // hint that Tab will complete
                    Rectangle {
                        visible: ghost.rest !== ""
                        implicitWidth: tabLabel.implicitWidth + 12; implicitHeight: 20
                        radius: 6
                        color: Root.Theme.surfaceHigh
                        opacity: ghost.rest !== "" ? 1 : 0
                        Text {
                            id: tabLabel
                            anchors.centerIn: parent
                            text: "Tab"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 11
                            color: Root.Theme.subtext
                        }
                    }
                }
            }

            Repeater {
                model: Services.SessionService.actions
                delegate: Rectangle {
                    id: pbtn
                    required property var modelData
                    readonly property bool confirming: page.pendingPower === modelData.id
                    Layout.preferredHeight: 46
                    Layout.preferredWidth: confirming ? 112 : 46
                    radius: confirming ? Root.Theme.compactRadius : 23
                    color: confirming ? Root.Theme.bad : Root.Theme.surfaceRaised
                    border.width: 1
                    border.color: confirming ? Root.Theme.bad : Root.Theme.border
                    Behavior on Layout.preferredWidth { Anim { kind: "spatial" } }
                    Behavior on color { CAnim {} }
                    Behavior on border.color { CAnim {} }
                    clip: true

                    StateLayer {
                        tint: pbtn.confirming ? Root.Theme.textOnAccent : Root.Theme.text
                        onClicked: page.requestPower(pbtn.modelData.id)
                    }
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: pbtn.modelData.icon
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 19
                            color: pbtn.confirming ? Root.Theme.textOnAccent
                                : (pbtn.modelData.id === "poweroff" ? Root.Theme.bad : Root.Theme.subtext)
                        }
                        Text {
                            visible: pbtn.confirming
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Confirm?"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: Root.Theme.fontSizeSm
                            font.bold: true
                            color: Root.Theme.textOnAccent
                        }
                    }
                    ToolTip.visible: hoverTip.hovered && !confirming
                    ToolTip.text: modelData.label
                    ToolTip.delay: 450
                    HoverHandler { id: hoverTip }
                }
            }
        }

        ListView {
            id: resultsList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: results
            // Only the rows near the viewport exist, so clearing the query
            // (all apps again) no longer builds a few hundred delegates.
            cacheBuffer: 480
            boundsBehavior: Flickable.StopAtBounds

            // Scrolls the list first; only at the very top/bottom does a
            // fresh scroll gesture switch hub pages (see SmartWheel).
            SmartWheel { flick: resultsList; controller: page.controller }

            // Each row animates its own *height* (see `shown`), so everything
            // below simply glides up or down.
            delegate: Item {
                id: cell
                readonly property bool gone: model.leaving
                // 0 = collapsed/invisible, 1 = fully shown
                readonly property bool fast: model.instant
                property real shown: page.populating ? (gone ? 0 : 1) : 0
                Component.onCompleted: shown = gone ? 0 : 1
                onGoneChanged: shown = gone ? 0 : 1
                Behavior on shown {
                    enabled: !page.populating
                    NumberAnimation {
                        duration: cell.fast ? 190 : 380
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: cell.fast ? [0.2, 0, 0, 1, 1, 1] : Root.Theme.curveSpatial
                    }
                }

                width: ListView.view.width
                height: (lrow.implicitHeight + 4) * Math.max(0, shown)
                visible: shown > 0.002
                clip: true

                LauncherRow {
                    id: lrow
                    y: 0
                    x: (1 - Math.min(1, cell.shown)) * 28
                    width: cell.width
                    opacity: Math.max(0, Math.min(1, cell.shown * 1.4))

                    rowKey: model.key
                    kind: model.kind
                    appId: model.appId
                    name: model.name
                    description: model.description
                    iconName: model.icon
                    glyph: model.glyph
                    isFav: model.isFav
                    folderId: model.folderId
                    folderName: model.folderName
                    depth: model.depth
                    expanded: model.expanded
                    count: model.count
                    highlighted: index === page.highlightIndex

                    onLaunch: {
                        if (model.kind === "cmd") page.runRow(page.cmdRows[model.cmdIndex])
                        else page.launchApp(model.appId)
                    }
                    onHide: Services.AppsService.toggleHide(model.appId)
                    onToggleFav: Services.AppsService.toggleFavorite(model.appId)
                    onFolderClicked: page.pickerFor = (page.pickerFor === model.key ? "" : model.key)
                    onToggleExpand: page.toggleFolder(model.appId)
                    onDeleteFolder: Services.AppsService.deleteFolder(model.appId)
                    onPickFolder: function (fid) {
                        Services.AppsService.setFolder(model.appId, fid)
                        page.pickerFor = ""
                    }
                    onCreateFolder: function (folderName) {
                        var fid = Services.AppsService.createFolder(folderName)
                        if (fid !== "") {
                            Services.AppsService.setFolder(model.appId, fid)
                            var o = Object.assign({}, page.expandedFolders); o[fid] = true; page.expandedFolders = o
                        }
                        page.pickerFor = ""
                    }
                }
            }

            footer: Item {
                width: resultsList.width
                height: page.hiddenApps.length > 0 ? hiddenSection.height : 0
                visible: height > 0

                Column {
                    id: hiddenSection
                    width: resultsList.width
                    visible: page.hiddenApps.length > 0
                    spacing: 6

                    Item { width: 1; height: 6 }

                    Rectangle {
                        width: parent.width
                        height: 36
                        radius: Root.Theme.compactRadius
                        color: "transparent"
                        StateLayer { onClicked: page.hiddenExpanded = !page.hiddenExpanded }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 8
                            Text {
                                text: "󰅂"
                                font.family: Root.Theme.iconFontFamily
                                font.pixelSize: 16
                                color: Root.Theme.subtext
                                rotation: page.hiddenExpanded ? 90 : 0
                                Behavior on rotation { Anim { kind: "spatialFast" } }
                            }
                            Text {
                                font.family: Root.Theme.fontFamily
                                text: "Hidden (" + page.hiddenApps.length + ")"
                                font.pixelSize: 15
                                font.bold: true
                                color: Root.Theme.subtext
                                Layout.fillWidth: true
                            }
                        }
                    }

                    Item {
                        width: parent.width
                        height: page.hiddenExpanded ? hiddenList.height : 0
                        opacity: page.hiddenExpanded ? 1 : 0
                        clip: true
                        Behavior on height { Anim { kind: "spatial" } }
                        Behavior on opacity { Anim { kind: "effects" } }

                        Column {
                            id: hiddenList
                            width: parent.width
                            spacing: 4
                            Repeater {
                                model: page.hiddenApps
                                delegate: LauncherRow {
                                    required property var modelData
                                    width: hiddenList.width
                                    kind: "app"
                                    appId: modelData.id
                                    name: modelData.name
                                    description: modelData.description !== "" ? modelData.description : "Application"
                                    iconName: modelData.icon
                                    dim: true
                                    isFav: Services.AppsService.isFavorite(modelData.id)
                                    onLaunch: page.launchApp(modelData.id)
                                    onHide: Services.AppsService.toggleHide(modelData.id)
                                    onToggleFav: Services.AppsService.toggleFavorite(modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
