import QtQuick
import QtQuick.Layouts
import "../../" as Root
import "../../Services" as Services

RowLayout {
    id: root
    anchors.fill: parent
    anchors.margins: Root.Theme.spacingMd
    spacing: Root.Theme.spacingSm

    // Lets CenterHub jump straight to the relevant page (e.g. the
    // Notifications page for a notification/reminder peek) when this toast
    // is clicked - the same "tap the alert to see more" pattern notification
    // peeks are known for, without needing a separate right-pill surface.
    signal requestOpenPage(string name)

    // The event actually on display. When several events arrive back to
    // back (Wi-Fi, then Bluetooth, then a notification) the content fades
    // out, swaps, and fades in - instead of the text just snapping over.
    readonly property var live: Services.EventBus.currentEvent
    property var shownEvent: null
    property real swapOpacity: 1
    readonly property var event: shownEvent

    onLiveChanged: {
        if (live === null) { clearTimer.restart(); return }
        clearTimer.stop()
        if (shownEvent === null) { shownEvent = live; swapOpacity = 1 }
        else if (shownEvent !== live) swapAnim.restart()
    }
    // forget the old event only after the island has finished collapsing
    Timer { id: clearTimer; interval: 900; onTriggered: root.shownEvent = null }
    SequentialAnimation {
        id: swapAnim
        NumberAnimation { target: root; property: "swapOpacity"; to: 0; duration: 150; easing.type: Easing.OutCubic }
        ScriptAction { script: root.shownEvent = root.live }
        NumberAnimation { target: root; property: "swapOpacity"; to: 1; duration: 230; easing.type: Easing.OutCubic }
    }
    opacity: swapOpacity

    readonly property string targetPage: {
        if (!event) return ""
        if (event.type === "notification") return "notifications"
        if (event.type === "reminder") return "calendar"
        return ""
    }

    HoverHandler { enabled: root.targetPage !== ""; cursorShape: Qt.PointingHandCursor }
    TapHandler {
        enabled: root.targetPage !== ""
        onTapped: root.requestOpenPage(root.targetPage)
    }

    Rectangle {
        Layout.preferredWidth: 34
        Layout.preferredHeight: 34
        Layout.alignment: Qt.AlignVCenter
        radius: 10
        color: Root.Theme.overlay

        Text {
            anchors.centerIn: parent
            font.family: Root.Theme.iconFontFamily
            font.pixelSize: 17
            color: Root.Theme.accent
            text: {
                if (!root.event) return ""
                switch (root.event.icon) {
                case "notification": return "󰵙"
                case "media": return "󰝚"
                case "charging": return "󰚥"
                case "battery": return "󰁹"
                case "battery-warn": return "󰂃"
                case "wifi": return "󰤨"
                case "wifi-off": return "󰤮"
                case "bluetooth": return "󰂱"
                case "bluetooth-off": return "󰂲"
                default: return "󰎟"
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 1

        Text {
            Layout.fillWidth: true
            text: root.event ? root.event.title : ""
            color: Root.Theme.text
            font.family: Root.Theme.displayFamily
            font.pixelSize: Root.Theme.fontSizeMd
            font.weight: Font.Normal
            elide: Text.ElideRight
        }
        Text {
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.event ? root.event.subtitle : ""
            color: Root.Theme.subtext
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeSm
            elide: Text.ElideRight
        }
    }
}


