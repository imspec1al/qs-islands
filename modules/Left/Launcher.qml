import QtQuick
import "../../" as Root
import "../../components"

// Launcher button: a BarIcon with a soft accent underbar that grows on hover.
BarIcon {
    id: root
    signal requestSearch()
    glyph: "󱗼"
    pixelSize: 18
    onTapped: root.requestSearch()

    Rectangle {
        width: root.hovered ? 14 : 0; height: 2; radius: 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        color: Root.Theme.accent
        Behavior on width { Anim { kind: "spatialFast" } }
    }
}
