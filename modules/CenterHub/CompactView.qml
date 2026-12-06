import QtQuick
import QtQuick.Layouts
import Quickshell.Wayland
import "../../" as Root
import "../../Services" as Services
import "../../components"

Item {
    id: root
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    readonly property var activeToplevel: ToplevelManager.activeToplevel
    readonly property string appTitle: activeToplevel ? (activeToplevel.title || activeToplevel.appId || "Desktop") : "Desktop"

    property string currentTitle: "Desktop"
    property string nextTitle: ""

    onAppTitleChanged: {
        if (appTitle !== currentTitle) {
            nextTitle = appTitle
            fadeAnim.restart()
        }
    }

    SequentialAnimation {
        id: fadeAnim
        NumberAnimation { target: titleText; property: "opacity"; to: 0; duration: 150; easing.type: Easing.InOutQuad }
        PropertyAction { target: root; property: "currentTitle"; value: root.nextTitle }
        NumberAnimation { target: titleText; property: "opacity"; to: 1; duration: 150; easing.type: Easing.InOutQuad }
    }

    readonly property var peek: Services.EventBus.valuePeekShown
    readonly property bool showingPeek: peek !== null

    // Title row and value-peek row occupy the exact same slot and the
    // compact pill's own size (compactWidth/compactHeight in CenterHub.qml)
    // never changes between them - this is the "island never changes
    // shape, it just swaps its content for a second" behaviour, as opposed
    // to the bluetooth/wifi connect toasts which use the separate, larger
    // "event" mode/shape.
    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 10
        opacity: root.showingPeek ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { Anim { kind: "effects" } }

        Text {
            id: titleText
            Layout.maximumWidth: 600
            text: root.currentTitle
            color: Root.Theme.text
            font.family: Root.Theme.displayFamily

            font.pixelSize: Root.Theme.fontSizeMd
            font.weight: Font.Normal
            elide: Text.ElideRight
        }
    }

    RowLayout {
        anchors.centerIn: parent
        spacing: 8
        opacity: root.showingPeek ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { Anim { kind: "effects" } }

        Text {
            text: {
                if (!root.peek) return ""
                switch (root.peek.type) {
                case "volume": return root.peek.muted ? "󰝟" : (root.peek.level >= 0.6 ? "󰕾" : (root.peek.level >= 0.25 ? "󰖀" : "󰕿"))
                case "brightness": return "󰃟"
                case "warmth": return "󰌵"
                default: return "󰎟"
                }
            }
            font.family: Root.Theme.iconFontFamily
            font.pixelSize: 16
            color: Root.Theme.text
        }

        Rectangle {
            Layout.preferredWidth: 90
            Layout.preferredHeight: 4
            radius: 2
            color: Root.Theme.overlay

            Rectangle {
                width: parent.width * (root.peek ? Math.max(0, Math.min(1, root.peek.level)) : 0)
                height: parent.height
                radius: 2
                color: root.peek && root.peek.muted ? Root.Theme.muted : Root.Theme.accent
                Behavior on width { Anim { kind: "effects"; duration: 260 } }
            }
        }
    }
}


