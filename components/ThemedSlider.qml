import QtQuick
import QtQuick.Controls.Basic
import "../" as Root

// Slider with a thick rounded track, spring-grown handle and a fill that
// follows the handle. Use exactly like QtQuick.Controls Slider.
Slider {
    id: root
    property color fillColor: Root.Theme.accent
    implicitHeight: 26
    HoverHandler { cursorShape: Qt.PointingHandCursor }

    background: Rectangle {
        x: root.leftPadding
        y: root.topPadding + root.availableHeight / 2 - height / 2
        width: root.availableWidth
        height: root.pressed ? 10 : 8
        radius: height / 2
        color: Root.Theme.track
        Behavior on height { Anim { kind: "spatialFast" } }

        Rectangle {
            width: Math.max(parent.height, root.visualPosition * parent.width)
            height: parent.height
            radius: height / 2
            color: root.fillColor
        }
    }
    handle: Rectangle {
        x: root.leftPadding + root.visualPosition * (root.availableWidth - width)
        y: root.topPadding + root.availableHeight / 2 - height / 2
        width: root.pressed ? 6 : 4
        height: root.pressed ? 24 : 18
        radius: width / 2
        color: Root.Theme.text
        Behavior on width { Anim { kind: "spatialFast" } }
        Behavior on height { Anim { kind: "spatialFast" } }
    }
}
