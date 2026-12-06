import QtQuick
import "../../" as Root
import "../../Services" as Services
import "../../components"

Item {
    id: root

    property int compactWidth: Math.max(240, compactView.implicitWidth + 40)
    
    Behavior on compactWidth { Anim { kind: "spatial" } }

    property int compactHeight: Root.Theme.barHeight

    property int eventWidth: 300
    property int eventHeight: Root.Theme.barHeight + 56

    property int expandedMinWidth: 600
    property int expandedMinHeight: Root.Theme.barHeight + 300
    property int expandedMaxWidth: 800
    property int expandedMaxHeight: Root.Theme.barHeight + 700

    // Final size of each mode. The surface animates toward these; they also
    // drive the window's input mask (so it isn't re-sent every frame).
    readonly property real expandedW: Math.max(expandedView.pageAllowsNarrow ? 380 : expandedMinWidth, Math.min(expandedMaxWidth, expandedView.pagePreferredWidth))
    readonly property real expandedH: Math.max(expandedMinHeight, Math.min(expandedMaxHeight, Root.Theme.barHeight + expandedView.pagePreferredHeight))
    readonly property real targetW: mode === "expanded" ? expandedW : (mode === "event" ? eventWidth : compactWidth)
    readonly property real targetH: mode === "expanded" ? expandedH : (mode === "event" ? eventHeight : compactHeight)

    signal requestPage(string name)

    // A satellite island (music / notifications) was hovered: the hub opens on
    // that page and the satellite merges into it. If the pointer never makes
    // it onto the hub, close again after a short grace period.
    function openFromSatellite(name) {
        pageController.goTo(name)
        if (mode !== "expanded") {
            mode = "expanded"
            satelliteGrace.restart()
        }
    }
    Timer {
        id: satelliteGrace
        interval: 1800
        onTriggered: if (!hoverHandler.hovered && root.mode === "expanded") root.closeExpanded()
    }

    // Shortcut behaviour: the same page again while it's showing closes it.
    function togglePage(name) {
        if (mode === "expanded" && pageController.current === name) closeExpanded()
        else openPage(name)
    }

    function openPage(name) {
        pageController.goTo(name)
        mode = "expanded"
    }

    property string mode: "compact"

    width: surface.width
    height: surface.height
    implicitWidth: width
    implicitHeight: height

    PageController {
        id: pageController
    }

    Binding {
        target: Services.EventBus
        property: "hubBusy"
        value: root.mode === "expanded"
    }

    Connections {
        target: Services.EventBus
        function onCurrentEventChanged() {
            if (Services.EventBus.currentEvent !== null) {
                if (root.mode === "compact")
                    root.mode = "event"
            } else if (root.mode === "event") {
                // In fullscreen the island is about to slide off the top;
                // keep showing the event until it's gone instead of
                // flashing the window title mid-slide.
                if (Services.EventBus.fullscreenActive) slideOutHold.restart()
                else root.mode = "compact"
            }
        }
    }

    Timer {
        id: slideOutHold
        interval: 620
        onTriggered: if (root.mode === "event" && Services.EventBus.currentEvent === null) root.mode = "compact"
    }

    HoverHandler {
        id: hoverHandler
        target: surface
    }

    Timer {
        id: hoverInTimer
        interval: 120
        onTriggered: {
            if (hoverHandler.hovered) {
                // The music icon opens Media and the bell opens Notifications;
                // hovering anywhere else opens the dashboard.
                pageController.goTo("dashboard")
                root.mode = "expanded"
            }
        }
    }

    Timer {
        id: hoverOutTimer
        interval: 350
        onTriggered: {
            if (!hoverHandler.hovered && root.mode === "expanded")
                root.closeExpanded()
        }
    }

    function closeExpanded() {
        root.mode = Services.EventBus.currentEvent !== null ? "event" : "compact"
        // Back to the dashboard only once the hub has folded away, so the
        // page doesn't visibly change while it is closing.
        resetTimer.restart()
    }
    Timer {
        id: resetTimer
        interval: 480
        onTriggered: if (root.mode !== "expanded") pageController.reset()
    }

    onModeChanged: if (mode !== "expanded") hoverOutTimer.stop()

    Connections {
        target: hoverHandler
        function onHoveredChanged() {
            if (hoverHandler.hovered) {
                hoverOutTimer.stop()
                if (root.mode !== "expanded")
                    hoverInTimer.restart()
            } else {
                hoverInTimer.stop()
                if (root.mode === "expanded")
                    hoverOutTimer.restart()
            }
        }
    }

    function requestSearch() { root.openPage("search") }
    function requestCalendar() { root.openPage("calendar") }

    // Page switching by scroll used to live on a single always-on-top
    // overlay covering the whole hub, which is what made it impossible to
    // scroll a page's own content (search results, todo checklist,
    // notification list, calendar) with the mouse wheel at all - the
    // overlay ate every wheel event before the list underneath ever saw
    // it. Page switching now happens only via the nav dots, the prev/next
    // arrows, and the left/right arrow keys (see ExpandedView's
    // Keys.onLeftPressed/onRightPressed) - all still one hover/click away -
    // while the wheel is left free for whatever's actually scrollable
    // underneath the pointer.

    PillSurface {
        id: surface
        open: root.mode === "expanded"

        // Behaviors applied directly to dimensions so the surface springs
        // between compact / event / expanded and between differently sized
        // pages.
        // Width leads with a hint of overshoot, height trails on a softer
        // curve: the pill unfolds instead of scaling uniformly.
        Behavior on width {
            Anim { kind: "spatialSlow"; duration: 520; easing.bezierCurve: [0.22, 1.08, 0.30, 1.0, 1, 1] }
        }
        Behavior on height {
            Anim { kind: "spatialSlow"; duration: 600; easing.bezierCurve: [0.16, 0.92, 0.26, 1.0, 1, 1] }
        }
        Behavior on radius { Anim { kind: "spatial" } }

        state: root.mode
        states: [
            State {
                name: "compact"
                PropertyChanges { target: surface; width: root.compactWidth; height: root.compactHeight; radius: Root.Theme.compactRadius }
            },
            State {
                name: "event"
                PropertyChanges { target: surface; width: root.eventWidth; height: root.eventHeight; radius: Root.Theme.cornerRadius }
            },
            State {
                name: "expanded"
                PropertyChanges {
                    target: surface
                    width: root.expandedW
                    height: root.expandedH
                    radius: Root.Theme.cornerRadius
                }
            }
        ]

        Item {
            id: contentStack
            anchors.fill: parent

            CompactView {
                id: compactView
                anchors.fill: parent
                visible: opacity > 0
                opacity: root.mode === "compact" ? 1 : 0
                Behavior on opacity { Anim { kind: "effects" } }
            }

            EventView {
                anchors.fill: parent
                visible: opacity > 0
                opacity: root.mode === "event" ? 1 : 0
                Behavior on opacity { Anim { kind: "effects" } }
                onRequestOpenPage: function (name) {
                    Services.EventBus.dismiss()
                    root.openPage(name)
                }
            }

            // Laid out once at the page's final size and revealed by the
            // surface's clip as it springs open. (Anchoring this to the
            // animating surface re-laid-out the whole page on every frame -
            // over 100% of a CPU core for Dashboard / Calendar, which is
            // exactly where expansion stuttered.)
            ExpandedView {
                id: expandedView
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: root.expandedW
                height: root.expandedH
                visible: opacity > 0
                opacity: root.mode === "expanded" ? 1 : 0
                // Opens a beat after the surface starts moving; closes first.
                Behavior on opacity {
                    SequentialAnimation {
                        PauseAnimation { duration: root.mode === "expanded" ? 90 : 0 }
                        Anim { kind: "effects"; duration: root.mode === "expanded" ? 240 : 130 }
                    }
                }
                controller: pageController
                onCloseRequested: root.closeExpanded()
            }
        }

        Rectangle {
            visible: root.mode === "expanded" && Services.EventBus.pendingCount() > 0
            width: 8; height: 8; radius: 4
            color: Root.Theme.accent
            SequentialAnimation on scale {
                running: parent.visible
                loops: Animation.Infinite
                NumberAnimation { to: 1.35; duration: 700; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
            }
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 8
        }
    }
}


