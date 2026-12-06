import QtQuick
import Quickshell
import Quickshell.Wayland
import "./modules/Left"
import "./modules/Right"
import "./modules/CenterHub"
import "./components"
import "." as Root
import "./Services" as Services

PanelWindow {
    id: bar
    required property ShellScreen modelScreen
    screen: modelScreen

    // The window itself is taller than the visible bar so the hub has room
    // to grow into - only the top `barHeight + barMargin*2` is reserved
    // screen real estate (exclusiveZone); the rest overlays other windows
    // and stays fully transparent except where the hub is actually drawn.
    readonly property int reservedHeight: Root.Theme.barHeight + Root.Theme.barMargin * 2

    anchors {
        top: true
        left: true
        right: true
    }
    // Biggest a dropdown may grow, derived from this screen instead of a
    // fixed guess: 80% of the screen below the bar. Lists inside scroll once
    // they reach it.
    readonly property int screenH: modelScreen && modelScreen.height > 0 ? modelScreen.height : 1080
    readonly property int maxDropdown: Math.max(260, Math.floor(screenH * 0.8) - reservedHeight)

    // User-chosen dropdown heights (drag the grip at a pill's bottom edge).
    // Keyed by panel/section name; missing = automatic. Kept until the
    // shell restarts.
    property var userLimits: ({})
    function setLimit(key, h) { var o = Object.assign({}, userLimits); o[key] = h; userLimits = o }
    function clearLimit(key) { var o = Object.assign({}, userLimits); delete o[key]; userLimits = o }
    readonly property string rightKey: rightContent.activeSection !== "" ? rightContent.activeSection : rightContent.dropdown.lastSection
    readonly property bool resizing: rightGrip.dragging || leftGrip.dragging

    // Entrance: pills drift down and fade in once at startup.
    property real intro: 0
    Component.onCompleted: introAnim.start()
    Anim { id: introAnim; target: bar; property: "intro"; from: 0; to: 1; kind: "spatialSlow" }

    implicitHeight: Math.min(screenH, reservedHeight + Math.max(hub.expandedMaxHeight, rightPill.expandedMaxHeight, leftPill.expandedMaxHeight))
    exclusiveZone: reservedHeight
    color: "transparent"

   
    // (Setting keyboardFocus also drives `focusable`; binding both made a loop.)
    readonly property bool wantsKeyboard: hub.mode === "expanded" || Services.EventBus.needsKeyboardFocus
    WlrLayershell.keyboardFocus: wantsKeyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

   
    WlrLayershell.layer: overlayNow ? WlrLayer.Overlay : WlrLayer.Top

    // ---- fullscreen override ----
    // While a window is fullscreen the side pills are hidden and the center
    // island is parked above the top edge. The moment something wants to
    // be shown (an event/notification/reminder, a volume/brightness peek,
    // an expanded hub) the window jumps to the overlay layer *immediately*
    // and just the island slides down over the fullscreen content.
    readonly property bool fs: Services.EventBus.fullscreenActive
    readonly property bool hubWanted: Services.EventBus.currentEvent !== null
        || Services.EventBus.valuePeek !== null || hub.mode === "expanded"
    readonly property bool hubHidden: fs && !hubWanted
    property real hubOffset: hubHidden ? -(hub.height + Root.Theme.barMargin + 12) : 0
    Behavior on hubOffset { Anim { kind: bar.hubHidden ? "emphasized" : "spatial" } }
    readonly property bool hubOnScreen: hubOffset > -(hub.height + Root.Theme.barMargin + 6)
    readonly property bool rightOpen: rightContent.activeSection !== ""
    // Stay on the overlay layer through the slide-out too, so the island
    // doesn't just blink away when it finishes.
    readonly property bool overlayNow: hubWanted || (fs && hubOnScreen) || (fs && rightOpen) || recSat.out
    readonly property bool hideLeft: fs
    readonly property bool hideRight: fs && !rightOpen


    // The input mask follows each surface's *target* size, not its animated
    // size: otherwise the compositor is sent a new input region on every
    // frame of every expand/collapse. (Mid-animation the clickable area is
    // briefly a little larger/smaller than what's drawn; that's invisible.)
    mask: Region {
        x: leftPill.x; y: leftPill.y
        width: bar.hideLeft ? 0 : leftPill.targetW
        height: bar.hideLeft ? 0 : leftPill.targetH
        Region {
            x: (bar.width - hub.targetW) / 2; y: hub.y + bar.hubOffset
            width: hub.targetW; height: bar.hubHidden ? 0 : hub.targetH
        }
        Region {
            x: musicSat.targetX; y: Root.Theme.barMargin
            width: musicSat.out ? musicSat.fullWidth : 0; height: musicSat.out ? musicSat.fullHeight : 0
        }
        Region {
            x: recSat.targetX; y: Root.Theme.barMargin
            width: recSat.out ? recSat.maskW : 0; height: recSat.out ? recSat.fullHeight : 0
        }
        Region {
            x: notifSat.targetX; y: Root.Theme.barMargin
            width: notifSat.out ? notifSat.fullWidth : 0; height: notifSat.out ? notifSat.fullHeight : 0
        }
        Region {
            x: bar.width - rightPill.targetW - Root.Theme.barMargin; y: rightPill.y
            width: bar.hideRight ? 0 : rightPill.targetW
            height: bar.hideRight ? 0 : rightPill.targetH
        }
    }

    // ---- left pill ----
    PillSurface {
        id: leftPill
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: Root.Theme.barMargin
        open: leftContent.activeApp !== null
        opacity: bar.hideLeft ? 0 : bar.intro
        visible: opacity > 0.01
        Behavior on opacity { Anim { kind: "effects" } }
        transform: Translate { y: (1 - bar.intro) * -22 }

        // Wide enough for the icon row, or for the open tray menu's longest
        // entry - whichever is bigger - so menu text is never cut off.
        readonly property real targetW: leftContent.contentWidth + Root.Theme.spacingLg * 2
        width: targetW
        Behavior on width { Anim { kind: "spatialSlow" } }

        readonly property int expandedMaxHeight: bar.maxDropdown
        readonly property real targetH: Math.min(expandedMaxHeight, leftContent.implicitHeight + (leftContent.activeApp !== null ? Root.Theme.spacingMd : 0))
        height: targetH
        Behavior on height { enabled: !leftGrip.dragging; Anim { kind: "spatialSlow" } }

        HoverHandler { id: leftPillHover }

        ResizeGrip {
            id: leftGrip
            z: 5
            shown: leftContent.activeApp !== null
            currentHeight: leftContent.dropdown.implicitHeight
            maxHeight: leftPill.expandedMaxHeight - Root.Theme.barHeight - Root.Theme.spacingLg
            onResized: function (h) { bar.setLimit("tray", h) }
            onReset: bar.clearLimit("tray")
        }

        LeftSection {
            id: leftContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: Root.Theme.spacingLg
            anchors.rightMargin: Root.Theme.spacingLg
            keepOpen: bar.resizing || leftPillHover.hovered
            maxDropdownHeight: Math.min(leftPill.expandedMaxHeight - Root.Theme.barHeight - Root.Theme.spacingLg,
                bar.userLimits["tray"] !== undefined ? bar.userLimits["tray"] : 100000)
            onRequestSearch: hub.requestSearch()
        }
    }

    // ---- satellite islands ----
    // Music on the left, notifications on the right. They slide out from
    // behind the hub while there is something to show, and merge back into
    // it (the hub opens on their page) when hovered.
    Satellite {
        id: musicSat
        side: -1
        centerX: bar.width / 2
        hubWidth: hub.width
        targetHubWidth: hub.targetW
        shown: Services.MediaService.hasMedia && !bar.fs
        merged: hub.mode === "expanded"
        onActivated: hub.openFromSatellite("media")

        Text {
            text: "󰝚"
            font.family: Root.Theme.iconFontFamily
            font.pixelSize: 18
            color: Root.Theme.accent
            scale: musicSat.hoverHandler.hovered ? 1.15 : 1
            Behavior on scale { Anim { kind: "spatialFast" } }
        }
    }

    Satellite {
        id: notifSat
        side: 1
        centerX: bar.width / 2
        hubWidth: hub.width
        targetHubWidth: hub.targetW
        shown: Services.NotificationHistory.activeCount > 0 && !bar.fs && !Services.EventBus.notificationPending
        merged: hub.mode === "expanded"
        onActivated: hub.openFromSatellite("notifications")

        Row {
            spacing: 7
            Text {
                id: bellGlyph
                anchors.verticalCenter: parent.verticalCenter
                text: "󰂚"
                font.family: Root.Theme.iconFontFamily
                font.pixelSize: 17
                color: Root.Theme.accent
                transformOrigin: Item.Top
                scale: notifSat.hoverHandler.hovered ? 1.15 : 1
                Behavior on scale { Anim { kind: "spatialFast" } }
                SequentialAnimation on rotation {
                    id: swing
                    running: false
                    NumberAnimation { to: 16; duration: 110; easing.type: Easing.OutQuad }
                    NumberAnimation { to: -14; duration: 160; easing.type: Easing.InOutQuad }
                    NumberAnimation { to: 8; duration: 140; easing.type: Easing.InOutQuad }
                    NumberAnimation { to: 0; duration: 160; easing.type: Easing.OutQuad }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Services.NotificationHistory.activeCount
                color: Root.Theme.text
                font.family: Root.Theme.displayFamily
                font.pixelSize: Root.Theme.fontSizeSm
            }
            Connections {
                target: Services.NotificationHistory
                function onActiveCountChanged() { if (Services.NotificationHistory.activeCount > 0) swing.restart() }
            }
        }
    }

    // ---- center hub ----
    CenterHub {
        id: hub
        z: 1
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: Root.Theme.barMargin
        opacity: bar.intro
        transform: Translate { y: (1 - bar.intro) * -22 + bar.hubOffset }
    }

    // IPC-triggered page opens (see the IpcHandler in shell.qml) broadcast
    // through EventBus rather than being wired to one specific Bar
    // instance, since Bar.qml is instantiated once per monitor.
    Connections {
        target: Services.EventBus
        function onIpcOpenHubPage(name) { hub.togglePage(name) }
        function onIpcToggleSection(name) { rightContent.toggleSection(name) }
    }

    // ---- recording pill ----
    // Melts out of the right pill's left edge while a recording is running.
    // Click pauses / resumes; hover reveals Stop. In fullscreen it is the one
    // thing that overrides the fullscreen window: just this pill, tucked into
    // the top-right corner, still fully working.
    Satellite {
        id: recSat
        side: -1
        // where the droplet's inner edge sits: the right pill's left edge, or
        // the screen corner when the right pill is hidden by a fullscreen window
        property real anchorX: bar.fs ? bar.width - Root.Theme.barMargin + gap : rightPill.x
        Behavior on anchorX { enabled: bar.fs !== undefined; Anim { kind: "spatialSlow" } }
        centerX: anchorX
        hubWidth: 0
        targetHubWidth: 0
        interactive: false
        maskWidth: 150
        shown: Services.RecorderService.running
        merged: false

        readonly property bool hot: hoverHandler.hovered

        Row {
            id: recRow
            spacing: 9

            // pause / resume target: status glyph + time
            Item {
                id: pauseArea
                width: statusRow.implicitWidth
                height: Root.Theme.barHeight - 12
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    id: statusRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Item {
                        width: 14; height: 14
                        anchors.verticalCenter: parent.verticalCenter
                        Rectangle {
                            anchors.centerIn: parent
                            width: 10; height: 10; radius: 5
                            color: Root.Theme.bad
                            opacity: Services.RecorderService.paused ? 0 : (recBeat.on ? 1 : 0.35)
                            Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.InOutSine } }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: "󰏤"
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 15
                            color: Root.Theme.warn
                            opacity: Services.RecorderService.paused ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Services.RecorderService.elapsedText
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        font.features: { "tnum": 1 }
                        color: Services.RecorderService.paused ? Root.Theme.subtext : Root.Theme.text
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Services.RecorderService.togglePause()
                }
            }

            // Stop: only while hovered
            Item {
                width: recSat.hot ? 26 : 0
                height: 26
                opacity: recSat.hot ? 1 : 0
                clip: true
                anchors.verticalCenter: parent.verticalCenter
                Behavior on width { Anim { kind: "spatialFast" } }
                Behavior on opacity { Anim { kind: "effects" } }
                Rectangle {
                    width: 26; height: 26; radius: 13
                    color: Qt.alpha(Root.Theme.bad, 0.18)
                    StateLayer { tint: Root.Theme.bad; onClicked: Services.RecorderService.stop() }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 9; height: 9; radius: 2
                        color: Root.Theme.bad
                    }
                }
            }
        }

        // 1 Hz heartbeat for the red dot (frames only while it fades)
        QtObject {
            id: recBeat
            property bool on: true
        }
        Timer {
            interval: 900
            repeat: true
            running: recSat.out && !Services.RecorderService.paused
            onTriggered: recBeat.on = !recBeat.on
        }
    }

    // ---- right pill ----
    // Grows straight down in place, the same way the center hub does
    // (fixed backing window, animated inner Rectangle) - it used to open a
    // separate floating popup window below itself instead, which is what
    // was actually behind sliders/checkboxes not responding: dragging and
    // precise clicking across a floating popup surface anchored to
    // another window is exactly the kind of interaction Wayland popups
    // are flakiest about. This way it's just more of the same window
    // everything else in the bar already lives in and already works in.
    PillSurface {
        id: rightPill
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Root.Theme.barMargin
        open: rightContent.activeSection !== ""
        opacity: bar.hideRight ? 0 : bar.intro
        visible: opacity > 0.01
        Behavior on opacity { Anim { kind: "effects" } }
        transform: Translate { y: (1 - bar.intro) * -22 }

        // The icon row, or the open panel when it needs more room.
        readonly property real targetW: rightContent.contentWidth + Root.Theme.spacingMd * 2
        width: targetW
        Behavior on width { Anim { kind: "spatialSlow" } }

        readonly property int expandedMaxHeight: bar.maxDropdown
        // Natural height of whatever panel is open plus a little breathing
        // room under it. One animated source (this Behavior) drives the
        // motion; the panels themselves don't animate their own size.
        readonly property real targetH: Math.min(expandedMaxHeight, rightContent.implicitHeight + (rightContent.activeSection !== "" ? Root.Theme.spacingMd : 0))
        height: targetH
        Behavior on height { enabled: !rightGrip.dragging; Anim { kind: "spatialSlow" } }

        HoverHandler { id: rightPillHover }

        ResizeGrip {
            id: rightGrip
            z: 5
            shown: rightContent.activeSection !== ""
            currentHeight: rightContent.dropdown.sectionHeight
            maxHeight: rightPill.expandedMaxHeight - Root.Theme.barHeight - Root.Theme.spacingLg
            onResized: function (h) { bar.setLimit(bar.rightKey, h) }
            onReset: bar.clearLimit(bar.rightKey)
        }

        Binding {
            target: Services.EventBus
            property: "keyboardRequests"
            value: rightContent.wantsKeyboard ? 1 : 0
        }

        RightSection {
            id: rightContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: Root.Theme.spacingMd
            anchors.rightMargin: Root.Theme.spacingMd
            maxDropdownHeight: Math.min(rightPill.expandedMaxHeight - Root.Theme.barHeight - Root.Theme.spacingLg,
                bar.userLimits[bar.rightKey] !== undefined ? bar.userLimits[bar.rightKey] : 100000)
            keepOpen: bar.resizing || rightPillHover.hovered
            onRequestCalendar: hub.requestCalendar()
        }
    }
}


