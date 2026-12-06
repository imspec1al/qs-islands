import QtQuick
import Quickshell
import Quickshell.Wayland
import "./modules/Left"
import "./modules/Right"
import "./modules/CenterHub"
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
    implicitHeight: reservedHeight + Math.max(hub.expandedMaxHeight, rightPill.expandedMaxHeight, leftPill.expandedMaxHeight)
    exclusiveZone: reservedHeight
    color: "transparent"

    // PanelWindow defaults to focusable: false, meaning the compositor
    // never routes keyboard events to it at all - not a QML focus problem,
    // the surface itself was refusing input. That's why nothing could be
    // typed into the launcher regardless of TextInput/focus wiring below.
    // This used to only cover `hub.mode === "expanded"`, which is why the
    // wifi password field, bluetooth PIN field, and reminders text field
    // couldn't be typed into either. EventBus.needsKeyboardFocus (set by
    // the right pill's dropdown while one of those fields is open) covers
    // those cases too now. Keeping this scoped instead of just always-on
    // means the bar still doesn't fight other windows for keyboard focus
    // the rest of the time.
    focusable: hub.mode === "expanded" || Services.EventBus.needsKeyboardFocus

    // `focusable` alone controls *whether* the surface can take keyboard
    // focus, but under "on demand" keyboard focus (the layer-shell
    // default) the compositor only actually hands it focus once the
    // pointer has entered the surface first - which is why typing in the
    // launcher/search box required the mouse to be sitting on top of it.
    // Exclusive focus grabs keyboard input the moment the surface becomes
    // focusable, regardless of where the pointer is, which is what lets
    // clicking the launcher button (mouse still over the button, not the
    // hub) immediately let you type.
    WlrLayershell.keyboardFocus: focusable ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Normally this bar sits on the "top" layer, which is exactly what you
    // want day-to-day: a fullscreen app's surface is still drawn above it.
    // But that also means a volume/brightness peek, a notification toast,
    // or a panel opened via an IPC keybind would be completely invisible
    // while e.g. a game is fullscreen - promoting to the "overlay" layer
    // only for the moment there's actually something to show (and dropping
    // straight back to "top" the instant there isn't) gets the "appears
    // over the fullscreen window for a second" behaviour without leaving
    // the bar permanently on top of fullscreen content the rest of the
    // time.
    WlrLayershell.layer: (Services.EventBus.currentEvent !== null || Services.EventBus.valuePeek !== null || hub.mode === "expanded")
        ? WlrLayer.Overlay
        : WlrLayer.Top

    // The window is padded well below the visible bar so the hub has room
    // to expand into, but a layer-shell surface captures pointer input
    // across its *entire* geometry by default - including all that empty
    // transparent padding. Without this mask, everything under the top
    // ~reservedHeight-to-expandedMaxHeight band of the screen is unusably
    // dead to clicks, even where nothing is drawn. Masking to just the
    // three visible surfaces lets clicks fall through everywhere else,
    // and since each Region tracks its `item` live, the hub's slice of
    // the mask grows/shrinks with it automatically as it changes state.
    mask: Region {
        item: leftPill
        Region { item: hub }
        Region { item: rightPill }
    }

    // ---- left pill ----
    Rectangle {
        id: leftPill
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: Root.Theme.barMargin
        width: leftContent.implicitWidth + Root.Theme.spacingLg * 2
        radius: Root.Theme.compactRadius
        color: Root.Theme.surface
        border.width: Root.Theme.borderWidth
        border.color: Root.Theme.border
        clip: true

        readonly property int expandedMaxHeight: Root.Theme.barHeight + 300
        height: Math.min(expandedMaxHeight, leftContent.implicitHeight + (leftContent.activeApp !== null ? Root.Theme.spacingMd : 0))

        LeftSection {
            id: leftContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: Root.Theme.spacingLg
            anchors.rightMargin: Root.Theme.spacingLg
            onRequestSearch: hub.requestSearch()
        }
    }

    // ---- center hub ----
    CenterHub {
        id: hub
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: Root.Theme.barMargin
    }

    // IPC-triggered page opens (see the IpcHandler in shell.qml) broadcast
    // through EventBus rather than being wired to one specific Bar
    // instance, since Bar.qml is instantiated once per monitor.
    Connections {
        target: Services.EventBus
        function onIpcOpenHubPage(name) { hub.openPage(name) }
        function onIpcToggleSection(name) { rightContent.toggleSection(name) }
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
    Rectangle {
        id: rightPill
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Root.Theme.barMargin
        // Matches rightContent's leftMargin/rightMargin below (spacingMd
        // each side) so the pill is never narrower than its content needs.
        width: rightContent.implicitWidth + Root.Theme.spacingMd * 2
        radius: Root.Theme.compactRadius
        color: Root.Theme.surface
        border.width: Root.Theme.borderWidth
        border.color: Root.Theme.border
        clip: true

        readonly property int expandedMaxHeight: Root.Theme.barHeight + 520
        // rightContent sits flush against the top of this Rectangle (see
        // its anchors below - only left/right get a margin now, not top),
        // exactly like leftContent sits flush inside leftPill. That's what
        // makes the compact-state height equal to rightContent.implicitHeight
        // (== barHeight, same as leftPill) with nothing added or clipped.
        // The only extra room this ever needs is a bit of breathing space
        // below the dropdown once a section is actually open.
        height: Math.min(expandedMaxHeight, rightContent.implicitHeight + (rightContent.activeSection !== "" ? Root.Theme.spacingMd : 0))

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
            onRequestCalendar: hub.requestCalendar()
        }
    }
}


