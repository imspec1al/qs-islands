import QtQuick
import "../../" as Root
import "../../Services" as Services
import "panels"
import "../../components"

// Content that appears below the right pill's icon row when a section is
// active. This used to be a separate Quickshell PopupWindow (a real,
// independent Wayland surface) - that's what was actually behind the
// sliders/checkboxes not responding: continuous pointer drags and precise
// clicks across a floating popup surface anchored to another window are
// exactly the kind of interaction Wayland popups are flakiest about, and
// it also meant duplicating the keyboard-focus dance the hub already had
// working. This is now a plain Item living inside the *same* PanelWindow
// as everything else in the bar (mirroring how the center hub itself
// works, which is why hub controls never had this problem) - clicks,
// drags and keyboard focus all just work the normal way.
Item {
    id: root
    property string section: ""   // "" | "network" | "bluetooth" | "audio" | "brightness" | "battery" | "clock"
    // Space available below the icon row; panels cap their scrolling lists
    // to this so the pill never outgrows the screen.
    property int maxHeight: 520

    readonly property bool wantsKeyboard: (section === "network" && networkPanel.wantsKeyboard)
        || (section === "bluetooth" && bluetoothPanel.wantsKeyboard)
        || (section === "clock" && todoPanel.wantsKeyboard)

    // Each panel reports its own content-driven size; nothing here is a
    // hardcoded guess about how many entries there are.
    // Remember the last open section so panel content keeps its real size
    // while the pill is still animating shut (the pill's own clip then acts
    // like a curtain) instead of collapsing to nothing the instant
    // `section` clears.
    property string lastSection: ""
    onSectionChanged: if (section !== "") lastSection = section

    function panelFor(name) {
        switch (name) {
        case "network": return networkPanel
        case "bluetooth": return bluetoothPanel
        case "audio": return audioPanel
        case "brightness": return brightnessPanel
        case "battery": return batteryPanel
        case "clock": return todoPanel
        default: return null
        }
    }
    readonly property Item layoutPanel: panelFor(section !== "" ? section : lastSection)
    // Full height the open panel wants vs. the part of it we have room to
    // show. When the panel is shorter than it wants to be (screen cap, or
    // the user dragged the resize grip up) it scrolls inside a Flickable.
    readonly property int naturalHeight: layoutPanel ? layoutPanel.preferredHeight : 0
    readonly property int panelHeight: Math.min(naturalHeight, maxHeight)
    readonly property int sectionHeight: section !== "" ? panelHeight : 0
    readonly property int sectionWidth: section !== "" && layoutPanel ? layoutPanel.preferredWidth : 0
    // Content is laid out at this width and stays put while the pill's width
    // animates (the pill clips it), so text is not re-laid-out every frame.
    readonly property int fixedWidth: layoutPanel ? layoutPanel.preferredWidth : 0

    implicitHeight: sectionHeight
    implicitWidth: sectionWidth
    clip: false

    // The panels' own bottom edge is padded by the pill (Bar.qml), so they
    // lay out from the top and let their natural height drive the pill.
    SmartWheel { flick: flick }

    Flickable {
        id: flick
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.panelHeight
        contentWidth: width
        contentHeight: root.naturalHeight
        clip: true
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        // Back to the top whenever a different panel opens.
        Connections { target: root; function onSectionChanged() { flick.contentY = 0 } }

        NetworkPanel {
            id: networkPanel
            maxHeight: root.maxHeight
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: root.naturalHeight
            opacity: root.section === "network" ? 1 : 0
            scale: root.section === "network" ? 1 : 0.97
            transformOrigin: Item.Top
            y: root.section === "network" ? 0 : -6
            visible: opacity > 0.01
            Behavior on opacity { Anim { kind: "effects" } }
            Behavior on scale { Anim { kind: "spatialFast" } }
            Behavior on y { Anim { kind: "spatialFast" } }
        }
        BluetoothPanel {
            id: bluetoothPanel
            maxHeight: root.maxHeight
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: root.naturalHeight
            opacity: root.section === "bluetooth" ? 1 : 0
            scale: root.section === "bluetooth" ? 1 : 0.97
            transformOrigin: Item.Top
            y: root.section === "bluetooth" ? 0 : -6
            visible: opacity > 0.01
            Behavior on opacity { Anim { kind: "effects" } }
            Behavior on scale { Anim { kind: "spatialFast" } }
            Behavior on y { Anim { kind: "spatialFast" } }
        }
        AudioPanel {
            id: audioPanel
            maxHeight: root.maxHeight
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: root.naturalHeight
            opacity: root.section === "audio" ? 1 : 0
            scale: root.section === "audio" ? 1 : 0.97
            transformOrigin: Item.Top
            y: root.section === "audio" ? 0 : -6
            visible: opacity > 0.01
            Behavior on opacity { Anim { kind: "effects" } }
            Behavior on scale { Anim { kind: "spatialFast" } }
            Behavior on y { Anim { kind: "spatialFast" } }
        }
        BrightnessPanel {
            id: brightnessPanel
            maxHeight: root.maxHeight
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: root.naturalHeight
            opacity: root.section === "brightness" ? 1 : 0
            scale: root.section === "brightness" ? 1 : 0.97
            transformOrigin: Item.Top
            y: root.section === "brightness" ? 0 : -6
            visible: opacity > 0.01
            Behavior on opacity { Anim { kind: "effects" } }
            Behavior on scale { Anim { kind: "spatialFast" } }
            Behavior on y { Anim { kind: "spatialFast" } }
        }
        BatteryPanel {
            id: batteryPanel
            maxHeight: root.maxHeight
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: root.naturalHeight
            opacity: root.section === "battery" ? 1 : 0
            scale: root.section === "battery" ? 1 : 0.97
            transformOrigin: Item.Top
            y: root.section === "battery" ? 0 : -6
            visible: opacity > 0.01
            Behavior on opacity { Anim { kind: "effects" } }
            Behavior on scale { Anim { kind: "spatialFast" } }
            Behavior on y { Anim { kind: "spatialFast" } }
        }
        TodoPanel {
            id: todoPanel
            maxHeight: root.maxHeight
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: root.naturalHeight
            opacity: root.section === "clock" ? 1 : 0
            scale: root.section === "clock" ? 1 : 0.97
            transformOrigin: Item.Top
            y: root.section === "clock" ? 0 : -6
            visible: opacity > 0.01
            Behavior on opacity { Anim { kind: "effects" } }
            Behavior on scale { Anim { kind: "spatialFast" } }
            Behavior on y { Anim { kind: "spatialFast" } }
        }
    }
}
